extends "res://game/world/officer_art.gd"
## 随通关档按需加载。原有武将沿用 FC2 定稿，周鲂另备束发与断发两套形象。
const Army = preload("res://game/state/army.gd")
const Stage = preload("res://game/wu/wu_stages.gd")
# 原表末尾没有追击、单挑、驻军或脚本伤害。只取它的普通固定战规则，不写主线敌将表。
const GROUP := 127
var opening: Array
var after_wu: Array
var epilogue: Array
var postwar: Dictionary
var households: Dictionary
var chapters := {}
var village: Dictionary
var officers: Dictionary
var companies: Dictionary
var waves: Dictionary
var names := {}
var book := {}
var _merchant := {}


func _init():
	super("res://assets/characters/wu")


func prepare():
	if not chapters.is_empty():
		return
	var data: Dictionary = Army.integers(
		(load("res://data/story/wu_campaign.json") as JSON).data.duplicate(true)
	)
	opening = data.opening
	after_wu = data.return_wu
	epilogue = data.luoyang
	postwar = data.postwar
	households = data.households
	for chapter in data.chapters:
		chapters[chapter.key] = chapter
	village = data.village
	officers = data.officers
	companies = data.companies
	waves = data.waves
	for key in officers:
		names[officers[key].name] = key
	# 按首次出场排序。五个于吉阵位只登记一人，计策合并各场实际使用的种类。
	for wave in waves.values():
		for row in wave.units + wave.get("reserves", []):
			var key: String = row.id
			if key in companies:
				continue
			names[row.name] = key
			if not book.has(key):
				var hero: Dictionary = officers[key]
				book[key] = hero.merged({"side": 1, "wu_id": key, "max_hp": hero.hp, "skills": []})
			var skills: Array = book[key].skills
			for skill in row.enemyMagic:
				if skill and not skill in skills:
					skills.append(skill)
			# 图鉴保留全部可能的招式，部将页只看当前回合的六格。
			for group in row.get("draws", []):
				for skill in group:
					if not skill in skills:
						skills.append(skill)


func image(key: String, pose: String) -> Image:
	# 请降前的周鲂只有头像和行走图不同，两种装束共用战斗帧。
	if key == "fang_bound":
		return super("fang", "bound_" + pose if pose in ["face", "walk"] else pose)
	return super(key, pose)


func portrait(key: String) -> Texture2D:
	var face := super(key)
	if key == "ji":
		face.set_meta("faces_right", true)
	return face


# 白衣渡江前用布衣居民第 19 行，只替换衣料的蓝色阶。
func merchant(people) -> Dictionary:
	if _merchant.is_empty():
		var cloth := {
			Color("05134a"): Color("48516b"),
			Color("1246c2"): Color("c0cbe0"),
			Color("2c7cf5"): Color("f7f7ed"),
			Color("376bae"): Color("94a2b9"),
			Color("4a8cd6"): Color("dbe3ec"),
			Color("89e3ff"): Color("ffffff"),
			Color("95ceff"): Color("fffbef")
		}
		var original: Image = people.atlas.get_region(Rect2i(0, 19 * 16, 96, 16))
		for y in original.get_height():
			for x in original.get_width():
				var ink := original.get_pixel(x, y)
				if ink in cloth:
					original.set_pixel(x, y, cloth[ink])
		_merchant = Outline.sheet(original)
	return _merchant


func officer(key: String, army) -> Dictionary:
	var hero: Dictionary = officers[key]
	var pose: String = hero.get("gearKey", hero.battleKey)
	return {
		"id": pose.hex_to_int(),
		"wu_id": key,
		"name": hero.name,
		"title": hero.name,
		"battle_label": hero.name,
		"strength": hero.strength,
		"iq": hero.iq,
		"speed": hero.speed,
		"weapon": army.item(hero.gear[0]).type,
		"gear": hero.gear.duplicate(),
		"terrain": hero.terrain,
		"loot": hero.loot,
		"hp": hero.hp,
		"max_hp": hero.hp
	}


func collected(key: String, army) -> Dictionary:
	var unit := officer(key, army)
	unit.merge(army.equipped_stats(unit, unit.gear), true)
	unit.side = 1
	unit.sp = officers[key].sp
	unit.enemyMagic = book[key].skills
	unit.skills = book[key].skills
	return unit


# 于吉本体每轮从四组各取一计，余下两格固定解策、招魂。独立抽选，不挪用命中和行动顺序的掷骰。
static func _draw_magic(fight, groups: Array, rng: RandomNumberGenerator):
	var master: Dictionary = fight.sides[1][0]
	if not fight.fielded(master):
		return
	# 生门只在开场布阵时选一次。换计不会挪动玩家已试出的生门。
	if fight.round_no == 1 and fight.buffs[1].form == 9:
		fight.buffs[1].gate = rng.randi_range(0, fight.sides[1].size() - 1)
	var spells: Array = master.enemyMagic.duplicate()
	for i in groups.size():
		var options: Array = groups[i]
		spells[i] = options[rng.randi_range(0, options.size() - 1)]
	if spells == master.enemyMagic:
		# 第一组有多种选择，保证相邻两轮不整套重复。
		var options: Array = groups.front()
		spells[0] = options[(options.find(spells[0]) + 1) % options.size()]
	master.enemyMagic = spells


func deploy(fight, party, key: String, absent := []):
	var wave: Dictionary = waves[key]
	var setup := {
		"units": [],
		"form": wave.form,
		"near_water": wave.near_water,
		"near_trees": wave.near_trees,
		"city_siege": wave.get("city_siege", false),
		"fortification_pct": wave.fortification_pct,
		"no_control": wave.get("no_control", false),
	}
	# 夷陵没有事先引水时，使用葫芦谷的逐人火攻档。破火后连火场都不装载。
	if key == "01" and party.state.flags.get("wu", {}).get("water", 0) != Stage.Water.FLOODED:
		setup.fire = 0x70
	# 宫殿有宿卫接防，城门与南郡的截援仍然减少守军。补位保持阵中的原席次。
	var reserves: Array = wave.get("reserves", [])
	var called := 0
	for original in wave.units:
		var row: Dictionary = original
		if row.id in absent:
			if called == reserves.size():
				continue
			row = reserves[called]
			called += 1
		var unit: Dictionary
		if companies.has(row.id):
			# 队长带原版骑兵、弓手或水军。兵种没有武将头像和个人图鉴。
			unit = companies[row.id].duplicate(true)
			unit.max_hp = unit.hp
		else:
			unit = officer(row.id, party)
			unit.wu_shadow = row.id == "ji" and not setup.units.is_empty()
		unit.battle_label = row.name
		unit.title = row.name
		unit.name = row.name
		unit.enemyTP = row.enemyTP
		unit.enemyMagic = row.enemyMagic.duplicate()
		if row.has("draws"):
			var rng := RandomNumberGenerator.new()
			rng.seed = party.rng.state ^ 0x5907
			setup.round_magic = _draw_magic.bind(row.draws, rng)
		setup.units.append(unit)
	# 守军不足五人时，与普通战斗一样不能维持原来的阵法。
	if setup.units.size() < 5:
		setup.form = 0
	fight.start(party, GROUP, 0, {}, setup)
