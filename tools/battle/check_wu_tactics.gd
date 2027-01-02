extends "res://tools/support/wu_journey.gd"
## 固定战的实际编组、谋略消耗及出手。剧情战只用战场上的状态，不读尚未执行的我方计划。
const Allowed := [5, 20, 25, 30, 31, 32, 33, 34, 35, 36, 37, 38, 48, 50]
const Guide = preload("res://game/battle/strategy_guide.gd")
const PALACE_BANS := [38, 39, 41, 42]
# 我方物攻在城防这一步保留的倍率，分母 256。两列分别为调整前、调整后。
const WALLS := {
	"01": [204, 192], "02": [179, 153], "03": [153, 128], "04": [179, 153],
	"05": [128, 102], "ST": [153, 128], "JS": [179, 153], "06": [102, 76],
	"07A": [179, 153], "07B": [102, 76], "CC": [204, 179], "WL": [179, 153]
}
var fight


func run():
	ready_game()
	start_east()
	fight = field.fight
	check_waves()
	check_palace()
	check_defenses()
	check_sorcery()
	check_wards()
	finish()


func deploy(key: String, difficulty: int):
	field.army.rng.seed = 20270102
	fight.difficulty = difficulty
	wu.wave = key
	wu.deploy()


func check_waves():
	var seen := {}
	for key in Stage.WAVES:
		deploy(key, 2)
		var dispellers := 0
		for u in fight.sides[1]:
			check(u.enemyMagic.size() == 6, "六格 " + key + u.title)
			var known := {}
			for k in u.enemyMagic:
				if k == 0:
					continue
				check(k in Allowed or (k == 52 and u.get("wu_id") == "ji" and not u.wu_shadow), "可用计策 " + u.title)
				check(k not in known and u.sp >= fight.rules.enemySP[k], "无重复且谋略足够 " + key + u.title)
				check(fight.eligible(k, 1), "地形能施放 " + key + u.title)
				known[k] = true
				seen[k] = true
			if 34 in known:
				dispellers += 1
		check(dispellers >= 2, "至少两名解策将 " + key)
	for k in Allowed:
		check(seen.has(k), "战役包含 " + field.army.spell(k).name)


func check_palace():
	var original: Dictionary = wu.progress.duplicate(true)
	for support in 4:
		var p: Dictionary = original.duplicate(true)
		p["05"] = true
		if support & 1:
			p.merge({"03": true, "banquet": true})
		if support & 2:
			p.merge({"oath": true, "ST": true, "JS": true})
		field.s.flags.wu = p
		deploy("06", 2)
		var names := {}
		for v in fight.sides[1]:
			check(v.wu_id not in names, "守殿不重名")
			names[v.wu_id] = true
			if v.wu_id == "ci":
				check(v.sp > 0 and 34 in v.enemyMagic, "太史慈能解策")
		check(names.size() == 5 and fight.buffs[1].form == wu.cast.waves["06"].form, "守殿五将成阵")
		check(names.has("su") == (not (support & 1)) and names.has("lu") == (not (support & 2)), "都督按承诺离场")
		check(names.has("ci") == (support != 0) and names.has("huang") == (support == 3), "宿卫依次补入")
		check(fight.sides[1].any(func(u): return 20 in u.enemyMagic), "换防后仍有人能用金仙计")
		check(fight.rules.siege[fight.fixed] == WALLS["06"][1], "四种守殿编组同等城防")
		for unit in fight.sides[1]:
			check(not PALACE_BANS.any(func(k): return k in unit.enemyMagic), "禁招不占计策格 " + unit.title)
		for k in PALACE_BANS:
			check(fight.battle_blocks_spell(k), "换防仍禁用 " + field.army.spell(k).name)
		check_dispellers("守殿换防 " + str(support))
		var speech := ""
		for part in wu.opening_lines():
			speech += part.speaker[0]
		check(("太史慈" in speech) == names.has("ci") and ("黄盖" in speech) == names.has("huang"), "援将开场")
	field.s.flags.wu = original


func check_defenses():
	var original: Array = field.army.db.rules.siege.duplicate()
	for key in Stage.WAVES:
		deploy(key, 2)
		var group: int = fight.fixed
		var striker: Dictionary = fight.sides[0][0]
		var guard: Dictionary = fight.sides[1][0]
		check(fight.city_siege == (key in ["03", "05"]), "保留原战场 " + key)
		check(fight.rules.siege[group] == WALLS[key][1], "城防倍率 " + key)
		var hit: int = fight.physical(striker, guard, 14, 0)
		var counter: int = fight.physical(guard, striker, 14, 0)
		var skill := 10 if fight.near_water else 5
		var magic: int = fight.spell_damage(striker, skill, 8, 1, guard.hp)
		fight.rules.siege[group] = WALLS[key][0]
		check(hit < fight.physical(striker, guard, 14, 0), "我军物攻减伤 " + key)
		check(counter == fight.physical(guard, striker, 14, 0), "不改变敌军物攻 " + key)
		check(magic == fight.spell_damage(striker, skill, 8, 1, guard.hp), "不改变伤害计 " + key)
		fight.rules.siege[group] = WALLS[key][1]
		for k in PALACE_BANS:
			check(fight.battle_blocks_spell(k) == (key == "06"), "禁计只在行宫 " + key)
		if key != "06":
			fight.magic(striker, guard, 41, true)
			check(fight.physical(striker, guard, 14, 0) > hit, "嘲骂仍能破单将城防 " + key)
			guard.status.erase(41)
			fight.magic(striker, {}, 42, true)
			check(fight.physical(striker, guard, 14, 0) > hit, "伪退仍能破城防 " + key)
	check(field.army.db.rules.siege == original, "原卡城防表不变")
	for level in 3:
		deploy("06", level)
		check_palace_bans()
		deploy("05", level)
		for k in PALACE_BANS:
			check(fight.eligible(k) and not fight.battle_blocks_spell(k), "离开殿战解除禁用")
		fight.start(field.army, 26, 0)
		check(not fight.battle_blocks_spell(42) and fight.rules.siege == original, "不影响前六章")


func check_palace_bans():
	var hero: Dictionary = fight.sides[0][0]
	var lord: Dictionary = fight.sides[1][0]
	field.battle_root()
	field.spell_book("计策", PALACE_BANS)
	var tp: int = fight.available_tp()
	var sp: int = lord.sp
	for k in PALACE_BANS:
		var name: String = field.army.spell(k).name
		field.current.pos = PALACE_BANS.find(k)
		check(not fight.eligible(k) and not fight.eligible(k, 1), "双方禁用 " + name)
		check(Guide.summary(fight, hero, k).why == "此战禁用", "菜单显示禁用 " + name)
		check(Guide.preview(fight, hero, k, lord).value == 0., "禁计成功率 " + name)
		check(fight.hit_threshold(k, 255, 1, 5, 0) == 0, "智力与阵形不能绕过 " + name)
		field.current.ok.call(field.current.pos)
		check(page() == "spell" and field.info == "此战禁用" and fight.plans.is_empty(), "不下令 " + name)
		fight.magic(hero, lord, k)
		check(not fight.spell_success, "我方禁用 " + name)
		fight.magic(lord, hero, k)
		check(not fight.spell_success, "敌方禁用 " + name)
	field.pages.clear()
	for roll in [0, 1]:
		fight._clear_action()
		fight.actor = hero
		fight.Items.begin(fight, hero, fight.Items.MANUAL, roll)
		check(not fight.spell_success and lord.status.is_empty(), "兵法书不能绕过禁计")
	check(fight.available_tp() == tp and lord.sp == sp, "禁计不耗点")
	check(hero.status.is_empty() and lord.status.is_empty(), "不施加单体状态")
	check(not fight.buffs[0].has(42) and not fight.buffs[1].has(42), "双方不失去城防")
	for k in [5, 20, 30, 33, 34, 35, 36, 37, 48, 52]:
		check(not fight.battle_blocks_spell(k), "其他计策仍正常 " + str(k))


func check_sorcery():
	for key in ["07A", "07B"]:
		var data: Dictionary = wu.cast.waves[key].duplicate(true)
		for difficulty in 3:
			deploy(key, difficulty)
			var master: Dictionary = fight.sides[1][0]
			var first: Array = master.enemyMagic.duplicate()
			var shadow: Dictionary = fight.sides[1][1]
			var last := []
			for round_index in 24:
				var skills: Array = master.enemyMagic
				check(skills.size() == 6 and skills != last and 34 in skills and 52 in skills, "每回合换计，保留解策、招魂")
				check(fight.round_no == round_index + 1, "轮次")
				for k in skills:
					check(skills.count(k) == 1 and fight.eligible(k, 1), "同轮计策可用且互异")
					check(k in wu.cast.book.ji.skills, "图鉴收录")
				check(52 not in shadow.enemyMagic, "分身不能互相招魂")
				last = skills.duplicate()
				fight.step()
			check(master.sp == master.max_sp, "换计不额外扣点")
			deploy(key, difficulty)
			master = fight.sides[1][0]
			shadow = fight.sides[1][1]
			check(master.enemyMagic == first, "复用种子可重现")
			fight.turn()
			check(master.enemyMagic == first, "下令后不再换计")
			fight.queue.clear()
			for i in 32:
				master.sp = master.max_sp
				check(fight.opponent(master).k != 52, "无阵亡目标不招魂")
			fight.set_hp(shadow, 0)
			master.sp = 31
			check(fight.opponent(master).k != 52, "谋略不足不招魂")
			master.sp = master.max_sp
			fight.buffs[0][33] = true
			check(fight.opponent(master).k != 52, "免策期间不能强行复活")
			fight.buffs[0].erase(33)
			var raised := false
			for i in 512:
				master.sp = master.max_sp
				var order: Dictionary = fight.opponent(master)
				if order.k != 52:
					continue
				check(is_same(order.target, shadow), "招魂指向阵亡分身")
				fight.queue = [{"unit":master,"cmd":order}]
				check(fight.step() and fight.spell_success and shadow.hp == 400, "实战招魂恢复400")
				check(master.sp == master.max_sp - fight.rules.enemySP[52], "招魂仅扣一次")
				check(fight.changes.get(6) == 400 and fight.playback.change_at > 0, "敌军复活动画与结算")
				raised = true
				break
			check(raised, "三档难度实际可招魂 " + str(difficulty) + key)
			check(wu.cast.waves[key] == data, "不改写战役表")
	deploy("05", 2)
	var defender: Dictionary = fight.sides[1][0]
	var initial: Array = defender.enemyMagic.duplicate()
	fight.step()
	check(defender.enemyMagic == initial, "普通战场不继承换计")


func check_dispellers(label: String):
	fight.buffs[0][33] = true
	var count := 0
	for v in fight.sides[1]:
		var action: Dictionary = fight.opponent(v)
		if action.k == 34:
			count += 1
			check(v.sp >= fight.rules.enemySP[34] and 34 in v.enemyMagic, "解策合法")
	check(count >= 2, "已有免策时可由多将解策 " + label)


func check_wards():
	for key in Stage.WAVES:
		for level in [1, 2]:
			deploy(key, level)
			check_dispellers(key)
	deploy("06", 2)
	var user: Dictionary = fight.sides[1][0]
	var used := false
	for i in 32:
		fight._clear_action()
		fight.buffs[0][33] = true
		user.sp = user.max_sp
		var cmd: Dictionary = fight.opponent(user)
		if cmd.k == 34:
			fight.queue = [{"unit":user,"cmd":cmd}]
			fight.step()
			check(user.sp == user.max_sp - fight.rules.enemySP[34], "解策实扣谋略")
			if not fight.buffs[0].has(33):
				used = true
				break
	check(used, "确实可解开免策")
