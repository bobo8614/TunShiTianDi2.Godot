extends RefCounted
## 一个名字一个编号，按章收录我方武将和可战胜的具名敌将。
const Rules = preload("res://game/state/deployment.gd")
const Rift = preload("res://game/story/time_rift.gd")
# 只列剧情中确实可以入队的武将，赤壁、樊城沿用出阵名单。夫人不参战。
const ALLIES := [
	[1, 2, 3, 201, 240, 7],
	[32, 33, 12, 11, 9],
	[preload("res://game/state/xu_shu.gd").ID, 8],
	[238] + Rules.WU,
	Rules.LU + [13, 69, 70, 16, 17],
	[230, 15, 75, 87, 123, 124, 82, 86, 83, 102, 79, 4, 6, 18, 5]
]
# 行军曲在赤壁会审后切换。按首次可入队的章节划分，柴桑的三位书信武将也在会审前。
const EARLY_ALLIES := ALLIES[0] + ALLIES[1] + ALLIES[2] + ALLIES[3] + Rift.CHAISANG
const Gear = preload("res://game/state/enemy_gear.gd")
const PAGE := 8
const SCRIPTED := [4, 8, 16, 29, 30, 31]
# 按章依次列出可战胜的战役编组和野外巡逻队。编号不随存档的胜利顺序改变。
const GROUPS := [[0, 5], [6, 18], [19, 23], [24, 31], [33, 55], [56, 123]]
const STATS := ["max_hp", "strength", "iq", "speed", "ap", "ac"]
static var _catalog_db: Dictionary
static var _catalog: Dictionary


static func recruitable(id: int, entry = null) -> bool:
	if entry is Dictionary and entry.get("surrendered") == true:
		return named(id)
	if id in Rift.LETTERS:
		return true
	for chapter in ALLIES:
		if id in chapter:
			return true
	return false


static func named(id: int) -> bool:
	# 白马坡神秘将军、古城零兵张飞、大蛇和蛇，以及夫人、普通兵种不在收录范围。
	return id > 0 and id < 249 and id not in [3, 14, 29, 35, 231]


static func record(fight, place: String, track := -1):
	# 徐州围城、白马坡和赤壁追击的脚本退兵不作战胜。长沙鸣金和奉令放行亦不记。
	if fight.done or fight.ended != "win" or fight.fixed in SCRIPTED:
		return
	if not fight.live(1).is_empty():
		return
	var army = fight.army
	var state: Dictionary = army.state
	var book: Array = state.get("enemy_book", [])
	var seen := {}
	var recent := []
	for u in fight.sides[1]:
		if u.has("wu_id") or not named(u.id) or u.max_hp <= 0 or u.title.is_empty() or seen.has(u.title):
			continue
		seen[u.title] = true
		var wins := 1
		for i in book.size():
			if army.who(book[i].id) == u.title:
				wins += book.pop_at(i).wins
				break
		var entry := {"id": u.id, "wins": wins, "place": place, "chapter": state.chapter}
		# 只记录选曲号。相同武将有多场战斗时，曲目与兵力沿用同一场胜利。
		if u.has("former_chapter"):
			entry.postwar = true
		if track >= 0:
			entry.battle_music = track
		for k in STATS:
			entry[k] = u[k]
		recent.append(entry)
	if not recent.is_empty():
		state.enemy_book = recent + book
		army.collection_changed.emit(recent)


static func units(army) -> Array:
	var result := []
	for row in army.state.get("enemy_book", []):
		var unit: Dictionary = row.duplicate()
		# 黄邵、何仪、龚都、刘辟只在江夏平乱三战出场。图鉴统一按战役地点显示，
		# 不让收录时的底图名称出现在人物介绍里。
		if row.chapter == 3 and row.id in [242, 243, 244, 245]:
			unit.place = "江夏村落"
		unit.side = 1
		unit.hp = row.max_hp
		unit.sp = army.officer(row.id).enemyTP
		unit.gear = (
			army.OldGenerals.gear(army, row.id) if row.get("postwar", false)
			else Gear.slots(row.id, row.chapter)
		)
		result.append(unit)
	return result


static func collection(army, live = null, shared := false) -> Array:
	var known := {}
	for u in units(army):
		known[army.who(u.id)] = u
	# 同名时当前进度覆盖共享图鉴。先确定要展示的人，再计算装备、兵力与计策。
	var current := allies(live) if live else []
	var live_names := {}
	for u in current:
		live_names[army.who(u.id)] = true
	var friends := allies(army, live_names)
	if shared:
		for u in friends:
			u.status = "收录"
			u.shared = true
	friends.append_array(current)
	for u in friends:
		var title: String = army.who(u.id)
		if known.has(title):
			var prior: Dictionary = known[title]
			if prior.side == 1:
				u.defeated = prior
			elif prior.has("defeated"):
				u.defeated = prior.defeated
		known[title] = u
	# 固定编号只依赖原始编组。解锁状态、战绩和书信追加项每次按当前存档填充。
	var catalog := _titles(army)
	var result := []
	for title in catalog:
		result.append(known.get(title, {}))
	for id in Rift.LETTERS:
		var title: String = army.who(id)
		if known.has(title) and not catalog.has(title):
			result.append(known[title])
	return result


static func _titles(army) -> Dictionary:
	if is_same(_catalog_db, army.db):
		return _catalog
	var slots := {}
	for i in GROUPS.size():
		for id in ALLIES[i]:
			slots[army.who(id)] = true
		var span: Array = GROUPS[i]
		var teams := []
		for group in range(span[0], span[1] + 1):
			# 34 由 38 替代，84 至 87 为空组。神秘将军、退兵演出等不列入收藏。
			if group in SCRIPTED or group == 34 or group in range(84, 88):
				continue
			teams.append(army.db.battles[group])
		teams.append(army.db.patrols[i + 1])
		for team in teams:
			for id in team:
				if not named(id) or army.db.soldiers[army.officer(id).enemy & 127] <= 0:
					continue
				var title: String = army.who(id)
				if not title.is_empty():
					slots[title] = true
	_catalog_db = army.db
	_catalog = slots
	return _catalog


static func valid(book) -> bool:
	if not book is Array or book.size() > 255:
		return false
	var ids := {}
	for row in book:
		if not row is Dictionary or not row.get("place") is String:
			return false
		for k in ["id", "chapter", "wins"] + STATS:
			if not row.get(k) is int or row[k] < 0:
				return false
		if (
			not named(row.id)
			or ids.has(row.id)
			or row.chapter < 1
			or row.chapter > 6
			or row.wins < 1
			or row.max_hp < 1
		):
			return false
		ids[row.id] = true
	return true


# 在队武将直接读现有数据。离队前另存装备副本，不占用行囊、辎重或剧情物品槽。
static func archive(army, id: int):
	if not recruitable(id, army.state.members.get(str(id))):
		return
	var s: Dictionary = army.state
	if not s.has("ally_book"):
		s.ally_book = {}
	s.ally_book[str(id)] = {
		"level": s.level,
		"tp": s.tp,
		"wear": army.loadout(id).duplicate(true),
		"guest": id in Rules.LU and s.flags.has("vanguard")
	}
	if army.surrendered(id):
		s.ally_book[str(id)].surrendered = true


static func waiting_members(state: Dictionary) -> Dictionary:
	var waiting = state.flags.get("chapter_two_liu")
	if waiting is Dictionary and waiting.get("members") is Dictionary:
		return waiting.members
	return {}


# 图鉴显示和跨档收录沿用同一优先级。在队资料覆盖冀州暂留队伍，最后才用离队快照。
static func ally_entries(state: Dictionary, waiting: Dictionary) -> Dictionary:
	var entries: Dictionary = state.get("ally_book", {}).duplicate()
	entries.merge(waiting, true)
	entries.merge(state.members, true)
	return entries


static func allies(army, skip_names := {}) -> Array:
	var s: Dictionary = army.state
	var waiting := waiting_members(s)
	var entries := ally_entries(s, waiting)
	var result := []
	for key in entries:
		var id := int(key)
		if not recruitable(id, entries[key]):
			continue
		if not skip_names.is_empty() and skip_names.has(army.who(id)):
			continue
		var active: bool = s.members.has(key)
		var entry: Dictionary = entries[key]
		if entry.is_empty():
			continue
		var wear: Array = entry.get("wear", [])
		var gear: Array = army.gear_slots(wear)
		var u: Dictionary = army.stats_from_slots(id, gear)
		if army.surrendered(id, entry):
			u.surrendered = true
		var level: int = entry.get("level", s.level)
		var hp: int = army.maximum(id, level, entry)
		var status := "随队" if id in s.order else ("预备" if active else "离队")
		if not active and waiting.has(key):
			status = "暂离"
		if (
			not active
			and (
				(id == 32 and s.flags.get("yan_fallen", false))
				or (id == 33 and s.flags.get("wen_fallen", false))
			)
		):
			status = "阵亡"
		var school: int = army.study_school(id, entry, u.iq)
		u.merge(
			{
				"id": id,
				"side": 0,
				"status": status,
				"level": level,
				"hp": entry.get("hp", 0),
				"max_hp": hp,
				"sp": 1 + u.iq * int(entry.get("tp", s.tp)) / 256,
				"gear": gear,
				"wear": wear,
				"skills": army.skills_for_school(school, false, level)
			}
		)
		result.append(u)
	return result
