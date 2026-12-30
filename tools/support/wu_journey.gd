extends SceneTree
## 真实输入、门格、对话、过渡和 Battle.step。测试档单独放在 user:// 下，绝不进入玩家记录目录。
const Stage = preload("res://game/wu/wu_stages.gd")
const Army = preload("res://game/state/army.gd")
const Six = preload("res://game/story/chapter_six.gd")
const TEAM := [18, 11, 70, 123, 8]
const WEAPONS := [59, 66, 76, 66, 59]
const STEPS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
var app
var host
var ui
var wu
var field
var records
var folder: String
var errors := 0
var checks := 0


func _initialize():
	call_deferred("run")


func check(condition: bool, why: String):
	checks += 1
	if not condition:
		printerr("FAIL ", why)
		errors += 1


func press(key := KEY_Z):
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = key
	host._input(ev)


func attach(node):
	host = node
	host.set_process(false)
	host.set_process_input(false)
	ui = host.front
	field = ui.field
	wu = ui.wu
	field.fast_text = true
	field.fast = true


func source() -> Dictionary:
	var army = ui.field.army
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	army.reset(true)
	var s: Dictionary = army.state
	s.order = TEAM.duplicate()
	s.reserve = [1, 2, 3, 4]
	s.chapter = 6
	s.flags = {"chapter_six": Six.Step.COMPLETE, "end_done": true, "luoyang_rest": true}
	s.level = 60
	s.gold = 150000
	s.advisor = 8
	s.form = 3
	s.tp = 160
	s.spent = 0
	for i in 5:
		var id: int = TEAM[i]
		var wear := [WEAPONS[i], 42, 48, 75].map(func(k): return [k, 1, true])
		wear.append(army.wear_row(81, army.TREASURE))
		s.members[str(id)] = {"hp": army.maximum(id), "bag": [[88, 9, false], [87, 3, false]], "wear": wear}
	for id in [2, 3, 4]:
		s.members[str(id)] = {"hp": army.maximum(id), "bag": [], "wear": []}
	ui.field.update_walk()
	var sample: Dictionary = records.snapshot().duplicate(true)
	check(records.valid(sample), "valid test party")
	return sample


func ready_game():
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	attach(app)
	records = field.records
	folder = "user://qa_wu_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	records.folder = folder
	field.prefs = folder.path_join("settings.cfg")
	source()
	field.encounters = false
	var from_story := "--story-record" in OS.get_cmdline_user_args()
	if from_story:
		records.folder = "user://isolated_playthrough1"
		check(records.restore(7), "play_story.gd part 22")
		records.folder = folder
	else:
		var flags: Dictionary = field.s.flags
		for key in [
			"done_49",
			"done_80",
			"done_112",
			"done_122",
			"done_123",
			"done_124",
			"north_done",
			"suo_done",  # 通关测试队已过鲁城，不能留下只在北伐中接令的关索。
			"bagua_done",
			"dam_open",
			"wine_given",
			"bo_done",
			"done_12",
			"pass_clear",
			"powder_used"
		]:
			flags[key] = true
		host.noclip = false
		host.history.clear()
		host.history.append([host.by_code["00"], wu.center(Vector2i(287, 121)), Vector2.DOWN])
		host.history.append([host.by_code["8C"], wu.center(Vector2i(23, 9)), Vector2.DOWN])
		host.open_map(host.by_code["9A"], true)
		host.pos = wu.center(Vector2i(7, 6))
		host.place_party(Vector2.UP)
	host.gate_delay = 0.
	check(wu.unlocked and not wu.active and code() == "9A", "普通通关记录")
	check(records.write(1), "copy clear record")
	# 自组队只填最少的剧情标记。与真实玩家一致，首次读入先完成旧档的赤兔马及终章迁移。
	if not from_story:
		check(records.restore(1), "首次导入通关记录")
		host.gate_delay = 0.


func run():
	ready_game()
	finish()


func finish():
	print("WU ", checks, " checks, ", errors, " failures")
	quit(int(errors != 0))


func code() -> String:
	return ui.campaign.code


func cell() -> Vector2i:
	return Vector2i(host.pos / 16.)


func page() -> String:
	return field.current.get("id", "")


func where() -> String:
	return "%s %s mode=%d page=%s" % [code(), cell(), ui.mode, page()]


func drain() -> String:
	var words := ""
	for i in 1800:
		match ui.mode:
			ui.Mode.TALK:
				words += ui.pages[ui.page].replace("\n", "")
				press()
			ui.Mode.APPROACH, ui.Mode.SAIL:
				ui.advance(1. / 60.)
			_:
				return words
	check(false, "对话或行走没有结束 " + where())
	return words


func select(label: String):
	var idx: int = field.current.get("rows", []).find(label)
	check(idx >= 0, "找不到 %s %s %s" % [label, field.current.get("rows", []), where()])
	if idx < 0:
		return
	field.current.pos = idx
	if field.current.has("text_length"):
		press()
	press()


func start_east():
	wu.from_slot()
	check("夷陵" in drain() and page() == "confirm", "军议")
	select("是")
	drain()
	check(wu.active and not ui.busy(), "接受东征 " + where())


func reload_here(slot := 2):
	var previous := where()
	check(not ui.busy() and not field.combat, "未交还操作 " + previous)
	var order: Array = field.s.order.duplicate()
	var roster: Array = field.s.reserve.duplicate()
	var gold: int = field.s.gold
	var before: Dictionary = field.s.members.duplicate(true)
	var inventory: Array = field.s.armory.duplicate(true)
	var state: Dictionary = wu.progress.duplicate(true)
	var here: String = wu.town.room_key()
	var ship: bool = ui.campaign.ferry.canal.riding
	var track: int = host.bgm.field_track()
	check(records.write(slot), "保存 " + previous + " " + records.save_error)
	check(records.restore(slot), "读档 " + previous)
	check(where() == previous and wu.town.room_key() == here, "恢复入口 " + previous + " -> " + where())
	check(wu.progress == state, "事件变化 " + previous)
	check(ship == ui.campaign.ferry.canal.riding, "船的状态 " + previous)
	check(field.s.order == order and field.s.reserve == roster, "同行和待机队伍 " + previous)
	check(
		field.s.members == before and field.s.gold == gold and field.s.armory == inventory,
		"兵力装备钱粮 " + previous
	)
	var path: String = records.path(slot)
	check(
		not FileAccess.file_exists(path + ".wu.a") and not FileAccess.file_exists(path + ".wu.b"), "只写普通档"
	)
	if host.index < 2:
		check(host.bgm.field_track() == track and (track == host.bgm.SHIP) == ship, "岸上、海上配乐连贯 " + previous)


func step(d: Vector2):
	host.gate_delay = 0.
	host.walk(d, 8. / 60., 1)


func near(goal: Vector2i, beside := false, water := false) -> Array:
	var start := cell()
	var via := {start: start}
	var todo := [start]
	var origin: Array = host.maps[host.index].origin
	var base := Vector2i(origin[0], origin[1])
	var index := 0
	while index < todo.size():
		var here: Vector2i = todo[index]
		index += 1
		if (beside and here.distance_squared_to(goal) == 1) or (not beside and here == goal):
			var path := [here]
			while here != start:
				here = via[here]
				path.push_front(here)
			return path
		for d in STEPS:
			var q: Vector2i = here + d
			if q in via or host.people.occupied(wu.center(q)):
				continue
			if q != goal or beside:
				var flag: int = host.tile_flag(q)
				if water:
					if q in wu.voyage.STRAITS or (host.island_view and not host.YAMATAI_AREA.has_point(q)):
						continue
					if flag != 10 or (wu.voyage.patrol() and q in wu.voyage.FLEET):
						continue
				elif flag < 0 or flag >= 8 or host.doors.has(q + base):
					continue
			via[q] = here
			todo.append(q)
	return []


func go(x: int, y: int, beside := false, water := false) -> bool:
	var goal := Vector2i(x, y)
	var path := near(goal, beside, water)
	if not path:
		check(false, "无路可走 %s -> %s" % [where(), goal])
		return false
	for q in path.slice(1):
		var before := where()
		var old := code()
		step(Vector2(q - cell()))
		if q == goal and (code() != old or ui.busy()):
			return true
		if cell() != q or host.pos != host.dest or code() != old or ui.busy():
			check(false, "过格时中断 %s -> %s at %s" % [before, q, where()])
			return false
	if beside:
		host.facing[0] = Vector2(goal - cell())
		host.gate_delay = 0.
	return true


func enter(x: int, y: int, site: String):
	go(x, y)
	check(site == code() and not ui.busy(), "入门 %s %s" % [site, where()])


func visit(id: int) -> String:
	var person = host.people.by_slot(id)
	check(person != null, "找不到居民 %d %s" % [id, where()])
	if not person:
		return ""
	var at := Vector2i(person.cell / 16.)
	if person.data.counter and host.people.look(host, wu.center(at + Vector2i(0, 2)), Vector2.UP) == person:
		if not go(at.x, at.y + 2):
			return ""
		host.facing[0] = Vector2.UP
	elif not go(at.x, at.y, true):
		return ""
	check(host.people.look(host, host.pos, host.facing[0]) == person, "面对居民 " + str(id))
	host.gate_delay = 0.
	press()
	check(ui.busy(), "交谈 " + str(id) + " " + where())
	return drain()


func inspect(x: int, y: int) -> String:
	if not go(x, y, true):
		return ""
	press()
	return drain()


func leave():
	var before := where()
	var origin: Array = host.maps[host.index].origin
	var base := Vector2i(origin[0], origin[1])
	var start := cell()
	var via := {start: start}
	var todo := [start]
	var index := 0
	while index < todo.size():
		var here: Vector2i = todo[index]
		index += 1
		for d in [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]:
			var q: Vector2i = here + d
			if q in via or host.people.occupied(wu.center(q)) or host.doors.has(q + base):
				continue
			var flag: int = host.tile_flag(q)
			if flag == 9 or flag == -1:
				var parent: String = host.maps[host.history.back()[0]].code
				if go(here.x, here.y):
					step(Vector2(d))
				check(code() == parent, "出门 %s -> %s 实到 %s" % [before, parent, where()])
				return
			if flag < 8:
				via[q] = here
				todo.append(q)
	check(false, "找不到出口 " + before)


# 测试准备：单测隔开的内河、城镇与海图边界时才单独摆放初始队伍。
# 正式游戏没有目的地菜单。航线测试由 go() 逐格走水面，不调用此函数。
func place_world(at: Vector2i, island: bool, aboard: bool):
	field.s.flags.overseas = island
	host.history.clear()
	if host.index >= 2:
		host.open_map(host.by_code["00"], true)
	host.pos = wu.center(at)
	host.sync_world_view()
	host.people.reset(host, host.maps[host.index])
	var canal = ui.campaign.ferry.canal
	canal.riding = aboard
	canal.moored = host.pos if aboard else Vector2.ZERO
	host.bgm.set_aboard(aboard)
	host.form_up(Vector2.DOWN, true)
	host.blocked_direction = Vector2.ZERO
	host.gate_delay = 0.
	host.refresh()
	check((host.tile_flag(at) == 10) == aboard, "起点水陆 " + str(at))


func sail_to(at: Vector2i):
	if errors:
		return
	check(ui.campaign.ferry.canal.riding, "已登船 " + where())
	go(at.x, at.y, false, true)
	check(cell() == at and ui.campaign.ferry.canal.riding and not ui.busy(), "手动航行 " + where())


func dock_at(at: Vector2i, direction: Vector2i):
	sail_to(at)
	if errors:
		return
	step(Vector2(direction))
	check(not ui.campaign.ferry.canal.riding and cell() == at + direction and not ui.busy(), "手动靠岸 " + where())


func return_to_luoyang():
	dock_at(wu.voyage.HARBORS["洛阳孟津"], Vector2i.DOWN)
	enter(279, 108, "1B")
	leave()
	enter(287, 121, "8C")


func embark():
	if ui.campaign.ferry.canal.riding:
		return
	var start := cell()
	var seen := {start: true}
	var todo := [start]
	var base := Vector2i(0, 1020)
	var index := 0
	while index < todo.size():
		var here: Vector2i = todo[index]
		index += 1
		for d in STEPS:
			var q: Vector2i = here + d
			if q in seen or host.people.occupied(wu.center(q)):
				continue
			var flag: int = host.tile_flag(q)
			if flag == 10 and q not in wu.voyage.FLEET and wu.voyage.at_dock(here, q):
				if go(here.x, here.y):
					host.gate_delay = 0.
					host.facing[0] = Vector2(d)
					press()
					host.walk(Vector2.ZERO, 8. / 60., 1)
					drain()
					check(cell() == q and ui.campaign.ferry.canal.riding, "唤船 " + where())
				return
			if flag in range(8) and not host.doors.has(q + base):
				seen[q] = true
				todo.append(q)
	check(false, "无水岸 " + where())


func prepare_boat():
	leave()
	leave()
	enter(279, 108, "1B")
	leave()
	go(280, 91)
	step(Vector2.UP)
	drain()
	check(cell() == Vector2i(280, 90) and ui.campaign.ferry.canal.riding, "孟津登船")


func from_port(harbor: String):
	if errors:
		return
	if harbor == "邪马台" and not host.island_view:
		sail_to(wu.voyage.MAINLAND)
		step(Vector2.DOWN)
		check(host.island_view, "过海到邪马台")
	elif harbor != "邪马台" and host.island_view:
		sail_to(wu.voyage.ISLAND)
		step(Vector2.DOWN)
		check(not host.island_view, "过海回大陆")
	var at: Vector2i = wu.voyage.HARBORS[harbor]
	if harbor == "柴桑" and wu.voyage.blockade():
		dock_at(wu.voyage.REED_PORT, Vector2i.RIGHT)
		return
	# 襄阳城边是内湖，从江面走原版汉水渡口。
	if harbor == "襄阳":
		at = Vector2i(163, 181)
	for d in [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]:
		if wu.voyage.at_dock(at + d, at):
			dock_at(at, d)
			return
	check(false, "渡口没有岸格 " + harbor)


# 这些航段中间有陆路和山道，不能以港口之间瞬移代替。
func pass_town(x: int, y: int, place: String):
	if errors:
		return
	enter(x, y, place)
	if not errors:
		leave()


func shu_to_hanzhong():
	pass_town(119, 123, "9C")
	pass_town(114, 112, "P61-28")
	if not errors:
		enter(119, 110, "68")
		enter(80, 21, "00")
	pass_town(114, 99, "V15-29-56")


func hanzhong_to_boat():
	pass_town(114, 99, "V15-29-56")
	if not errors:
		enter(122, 110, "68")
		enter(-1, 21, "00")
	pass_town(114, 112, "P61-28")
	pass_town(119, 123, "9C")
	if not errors:
		go(125, 168)
		step(Vector2.RIGHT)
		drain()
		check(ui.campaign.ferry.canal.riding and cell() == Vector2i(126, 168), "涪水渡登船")


func reboard(shore: Vector2i, d: Vector2i):
	if errors:
		return
	if go(shore.x, shore.y):
		step(Vector2(d))
		drain()
		check(ui.campaign.ferry.canal.riding and cell() == shore + d, "重新登船 " + str(shore))


func refill():
	for id in field.s.order:
		field.army.replenish(id)
	field.s.spent = 0


func deployed(key: String) -> bool:
	return field.fight.sides[1].any(func(u): return u.get("wu_id", "") == key)


func begin_fight(name: String) -> bool:
	drain()
	check(page() == "confirm", "应战 " + name + " " + where())
	if page() != "confirm":
		return false
	select("是")
	drain()
	check(ui.mode == ui.Mode.ENCOUNTER and wu.wave == name, "切入战斗 " + name + " " + where())
	var words := ""
	for tick in 320:
		if page() == "battle_text":
			words += field.fight.message
			press()
		elif page() == "battle" or page() == "result":
			break
		else:
			ui.advance(1.)
	check(not words.is_empty() and page() == "battle", "战前对话 " + name + " " + where())
	if page() != "battle":
		return false
	var fight = field.fight
	for u in fight.sides[1]:
		var named: bool = u.has("wu_id")
		check(u.gear.size() == 6 and u.weaponId == u.gear[0] and u.ac >= 220, u.title + " 防具")
		check(u.ap >= (180 if named else 140) and u.max_hp >= (9500 if named else 8500), u.title + " 武器和兵力")
	check(fight.city_siege == (name in ["03", "05"]), "城防 " + name)
	check(host.bgm.in_battle_music(), "战斗曲 " + name)
	check(host.bgm.current_track == (6 if name == "06" else 13), "东吴/决战曲 " + name)
	if name == "02":
		check(fight.initiative_bonus == wu.progress.has("alarm"), "点烽火后的先手")
	if name == "ST":
		check(fight.initiative_bonus == Stage.warned(wu.progress), "夹石军令提前送达")
	if name == "04":
		check(fight.initiative_bonus == wu.drum_raid, "西侧截鼓船先手")
		check((ui.battlefield.scenario == "04") == (not wu.drum_raid), "未击鼓时不点火")
	print(
		"BATTLE ",
		name,
		" ",
		fight.sides[1].map(func(u): return u.title),
		" round=",
		fight.round_no,
		" fire=",
		fight.field_fire
	)
	return true


# 过场、战果和复归路径使用可控胜负。实际回合和伤害由独立战斗用例验证。
func finish_fight(name: String, winning := true):
	var fight = field.fight
	var before: int = field.s.gold
	for u in fight.sides[1 if winning else 0]:
		fight.set_hp(u, 0)
	fight._check_defeat()
	field.settle()
	for i in 48:
		if page() != "battle_text":
			break
		press()
	check(page() == "result" and fight.done, "正常战果 " + name + " " + where())
	if page() == "result":
		if winning:
			check(fight.result_codes.has(0x3b) and field.s.gold >= before, "胜利结算 " + name)
		preload("res://tools/support/result_pages.gd").read_all(field, press, check)
	drain()
	check(wu.progress.has(name) == winning and wu.wave.is_empty(), "结局标志 " + name + " " + where())
	check(not field.combat and not ui.busy(), "战后回图 " + name + " " + where())
	check(host.bgm.current_track == host.bgm.field_track(), "恢复地图曲 " + name)
	check(not host.people.occupied(host.pos), "队首与居民重合 " + where())


func encounter(name: String, win := true):
	if begin_fight(name):
		finish_fight(name, win)
