extends SceneTree
## 真实入口和地图遍历。--shots 用窗口渲染，--all 逐位置验证面对面交谈。
var app
var ui
var people
var errors := 0
var shots := false
var attempted := 0
var reached := 0


func _initialize():
	call_deferred("run")


func check(ok: bool, reason: String):
	if not ok:
		errors += 1
		printerr("FAIL ", reason)


func key(code: Key):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	app._input(event)


func snap(file: String):
	if not shots:
		return
	for i in 4:
		await RenderingServer.frame_post_draw
	var output: Image = root.get_texture().get_image()
	check(output.save_png("res://build/cast/" + file + ".png") == OK, file)


func visit(officer: String):
	key(KEY_N)
	check(ui.mode == ui.Mode.BOOK, "open roster")
	for slot in ui.roster.hits.size():
		var row = people.cast[ui.roster.hits[slot]]
		if row.name == officer and row.codes.size() and row.lines.size():
			ui.roster.pick(slot)
			break
	check(people.cast[ui.roster.current].name == officer, "selected " + officer)
	key(KEY_ENTER)


func test_people():
	var total := 0
	var animated := 0
	var placed := {}
	var pages := 0
	var heads := 0
	var stationary := 0
	var guarded := 0
	var special := []
	for i in app.maps.size():
		var e: Dictionary = app.maps[i]
		app.open_map(i)
		var cells := {}
		for a in people.active:
			total += 1
			placed[a.id] = true
			check(app.in_bounds(a.cell) and not cells.has(a.cell), e.code + " cell")
			cells[a.cell] = a.id
			var frames := 1 if a.resting else 6
			check(
				a.body.hframes == frames and a.body.texture.get_size() == Vector2(18 * frames, 18),
				e.code + " frame"
			)
			check(
				(
					(a.at - Vector2(8, 8)) / 16. + people.origin
					== Vector2(a.data.get("field_x", a.data.x), a.data.get("field_y", a.data.y))
				),
				"ROM location"
			)
			if a.data.wander:
				animated += 1
			else:
				stationary += 1
			var gate: bool = app.doors.has(Vector2i(a.cell / 16 + people.origin))
			if gate:
				guarded += 1
			if a.data.lines.is_empty():
				continue
			attempted += 1
			if not people.approach(app, a.id):
				special.append([e.code, a.data.name, a.cell / 16])
				continue
			reached += 1
			var old: Vector2 = app.pos
			if not gate:
				app.start_step(app.facing[0])
				check(app.dest == old, e.code + " NPC collision")
			var toward: Vector2 = -app.facing[0]
			key(KEY_Z)
			if a.data.counter and a.data.lines[0] == 0x40:
				ui.advance(3.)
				check(
					(
						ui.mode == ui.Mode.COMMAND
						and ui.field.current.id == "inn"
						and ui.words.text == people.text_for(a.id)
					),
					"inn quote " + e.code
				)
				key(KEY_X)
				ui.advance(368. / 60.)
				check(ui.words.text == "这样啊，\n请别太勉强自己。", "decline inn")
				pages += 2
				key(KEY_Z)
				ui.advance(.5)
				check(ui.mode == ui.Mode.FIELD and a.face == toward and not people.speaker, "leave inn")
				continue
			if a.data.counter and a.data.lines[0] == 0x98:
				check(
					(
						ui.mode == ui.Mode.COMMAND
						and ui.field.current.id == "train"
						and ui.words.text == people.text_for(a.id)
					),
					"trainer quote"
				)
				ui.advance(3.)
				key(KEY_X)
				ui.advance(3.)
				check(ui.words.text == "这样啊，\n请别太勉强自己。", "decline training")
				pages += 2
				key(KEY_Z)
				check(ui.mode == ui.Mode.FIELD and a.face == toward, "leave trainer")
				continue
			check(
				ui.mode == ui.Mode.TALK and ui.talking == a.id and a.face == toward,
				e.code + " " + a.data.name
			)
			var body: String = people.text_for(a.id)
			check(ui.pages.size() > 0 and ui.pages[0] == body.split("\f")[0], "ROM text")
			for page in ui.pages:
				check(
					(
						page.length() > 0
						and page.count("\n") <= 2
						and not page.contains("[")
						and not page.contains("{")
					),
					"empty/control"
				)
				pages += 1
				key(KEY_ENTER)
				if a.data.counter and a.data.lines[0] in [0x56, 0x7a, 0x8c] and page == ui.pages[-1]:
					check(
						ui.mode == ui.Mode.COMMAND and ui.box.visible and ui.words.text == page,
						"counter choices keep greeting " + a.data.name
					)
				else:
					key(KEY_J)
			if a.data.counter or int(a.data.id) in [0x19, 0x17, 0x13, 0xf1]:
				check(
					ui.mode == ui.Mode.COMMAND and ui.field.current.id in ["shop", "offers"],
					"service or duel " + a.data.name
				)
				key(KEY_X)
				if a.data.counter and int(a.data.lines[0]) == 0x56:
					check(ui.mode == ui.Mode.TALK and ui.words.text == "这样啊，欢迎下次再来。", "office cancellation")
					key(KEY_ENTER)
					key(KEY_J)
					pages += 1
			check(
				ui.mode == ui.Mode.FIELD and a.face == toward and not people.speaker,
				"close " + e.code + " " + a.data.name
			)
		if i % 16 == 0:
			await process_frame
	for row: Dictionary in people.cast:
		if not row.codes.is_empty():
			heads += 1
	print(
		"MAPS ",
		app.maps.size(),
		" records=",
		people.cast.size(),
		" on-map records=",
		heads,
		" default distinct=",
		placed.size(),
		" appearances=",
		total,
		" roaming=",
		animated,
		" fixed=",
		stationary,
		" dialogues=",
		reached,
		"/",
		attempted,
		" pages=",
		pages
	)
	print("no adjacent tile ", special)
	check(special.is_empty(), "all speakers approachable")
	print("guarded doors (including shared world views) ", guarded)
	for id in people.cast.size():
		var actor: Dictionary = people.cast[id]
		if actor.name in ["皇帝", "董承", "居民", "兵士", "客栈掌柜", "武器商"]:
			check(people.portrait(id) == null, actor.name + " must not have an added portrait")
		if actor.name in ["刘备", "张飞", "关羽", "诸葛亮", "曹操"]:
			check(people.portrait(id) != null, actor.name + " requires officer portrait")
		if actor.codes.is_empty():
			# 未摆上地图的剧情人物逐条核验：文本编号必须能解析成整段，且无残留占位符。
			if actor.lines.size():
				for alt in [false, true]:
					if not alt or actor.lines.size() > 1:
						var body: String = people.text_for(id, alt)
						check(
							body.length() > 0 and not body.contains("{") and not body.contains("$"),
							"codeless dialogue " + str(id) + " " + actor.name + " alt=" + str(alt)
						)
			continue
		if placed.has(id) and actor.lines.size() < 2:
			continue
		ui.visit(id, true)
		check(app.maps[app.index].code in actor.codes, "alternate site")
		if actor.lines.size():
			check(
				(
					ui.mode == ui.Mode.TALK
					and ui.talking == id
					and ui.pages[0] == people.text_for(id, true).split("\f")[0]
				),
				"same-cell or alternate text " + str(id)
			)
			preload("res://tools/support/dialogue_steps.gd").talk(ui)


func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/cast"))
	AudioServer.set_bus_mute(0, true)
	shots = "--shots" in OS.get_cmdline_user_args()
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	people = app.people
	ui.advance(ui.art.MENU_TICK / 60.)
	check(ui.mode == ui.Mode.MENU and app.bgm.current_track == 0, "automatic menu")
	await snap("menu")
	key(KEY_ENTER)
	check(ui.title_screen.difficulty_cursor == 0, "easy selected")
	key(KEY_ENTER)
	check(ui.mode == ui.Mode.PROLOGUE, "direct opening")
	preload("res://tools/support/dialogue_steps.gd").opening(ui)
	check(app.maps[app.index].code == "0D" and not app.noclip, "start")
	check(
		ui.mode == ui.Mode.TALK and ui.page == 0 and ui.portrait.accessibility_name == "皇帝",
		"emperor opens automatically"
	)
	await snap("court")
	check(not ui.portrait.visible and not ui.portrait.texture, "emperor no portrait")
	var location: Vector2 = app.pos
	app._process(.16)
	check(
		(
			ui.words.visible_characters > 0
			and ui.words.visible_characters < ui.words.text.length()
			and app.pos == location
		),
		"typewriter"
	)
	key(KEY_Z)
	var emperor = people.speaker
	var at: Vector2 = emperor.at
	var before: int = emperor.body.frame
	var leader: int = app.paper.actors[0].frame
	var time: float = app.paper.elapsed
	var steps: int = ui.field.s.steps
	for i in 33:
		app._process(1. / 60.)
	check(
		emperor.body.frame != before and app.paper.actors[0].frame != leader,
		"speaking and listening idle frames"
	)
	check(
		app.paper.elapsed > time + .5 and app.pos == location and app.dest == location and emperor.at == at,
		"dialogue clock without moving"
	)
	check(
		ui.mode == ui.Mode.TALK and ui.field.s.steps == steps and ui.page == 0,
		"dialogue does not trigger field steps"
	)
	await snap("emperor")
	preload("res://tools/support/dialogue_steps.gd").talk(ui)
	check(ui.mode == ui.Mode.FIELD, "close")
	key(KEY_ESCAPE)
	check(ui.mode == ui.Mode.MENU and ui.title_screen.rows[0] == "开始游戏", "menu during play")
	key(KEY_X)
	check(ui.mode == ui.Mode.FIELD and app.pos == location, "resume")
	# 人物录的全地图核对使用无剧情筛选的浏览模式。主线走图见 check_chapter_one。
	ui.field.army.reset()
	ui.field.update_walk()
	ui.xuzhou()
	for i in 24:
		app.gate_delay = 0.
		app.walk(Vector2.DOWN, app.step_seconds(), 1)
		if app.maps[app.index].code == "02":
			break
	check(app.maps[app.index].code == "02" and app.pos == Vector2(168, 232), "leave palace onto its door")
	app.route_step(Vector2.DOWN, "02")
	app.route_step(Vector2.UP, "0D")
	app.place_test(8, 6)
	app.form_up(Vector2.UP)
	key(KEY_ENTER)
	check(ui.pages.size() >= 2 and ui.portrait.accessibility_name == "曹操", "Cao Cao")
	check(ui.portrait.visible and ui.portrait.texture != null, "Cao Cao portrait")
	key(KEY_ENTER)
	key(KEY_ENTER)
	key(KEY_ENTER)
	await snap("page2")
	check(ui.page == 1 and ui.words.text.contains("防他南下"), "Cao Cao must guard against Yuan Shao")
	for i in 4:
		key(KEY_ENTER)
	check(ui.page == 3 and ui.words.text.contains("朱灵、路昭"), "escorts on last page")
	preload("res://tools/support/dialogue_steps.gd").talk(ui)
	visit("董承")
	check(
		ui.portrait.accessibility_name == "董承" and not ui.portrait.visible and not ui.portrait.texture,
		"Dong Cheng no portrait"
	)
	key(KEY_Z)
	await snap("dongcheng")
	key(KEY_Z)
	check(ui.portrait.accessibility_name == "董承" and ui.page == 1, "continues on second page")
	key(KEY_Z)
	key(KEY_Z)
	check(ui.portrait.accessibility_name == "刘备" and ui.portrait.visible, "change speaker")
	preload("res://tools/support/dialogue_steps.gd").talk(ui)
	key(KEY_N)
	check(
		ui.roster.list.item_count == people.cast.size() and not ui.roster.list.allow_search,
		"browse cast without text input"
	)
	for slot in ui.roster.hits.size():
		if people.text_for(ui.roster.hits[slot]).contains("伪帝袁术"):
			ui.roster.list.select(slot)
			ui.roster.pick(slot)
			break
	check(ui.roster.script_text.text.contains("伪帝袁术"), "selected line")
	await snap("book")
	key(KEY_TAB)
	check(ui.roster.script_text.text.contains("袁术") or ui.roster.alternate, "alternative")
	key(KEY_TAB)
	key(KEY_ENTER)
	check(ui.mode == ui.Mode.TALK and ui.words.text.contains("伪帝"), "jump")
	key(KEY_Z)
	await snap("town_talk")
	preload("res://tools/support/dialogue_steps.gd").talk(ui)
	await snap("town")
	app.tilted = false
	app.refresh()
	await snap("flat")
	check(not app.tilted and people.active[1].flat.visible, "flat actors")
	app.tilted = true
	app.refresh()
	app.open_map(app.by_code["08"])
	app.place_test(8, 7)
	app.form_up(Vector2.UP)
	key(KEY_Z)
	check(ui.portrait.accessibility_name == "武器商", "speak across counter")
	key(KEY_ENTER)
	await snap("shop")
	key(KEY_ENTER)
	check(ui.mode == ui.Mode.COMMAND and ui.field.current.title == "武器店", "shop purchase menu")
	key(KEY_X)
	app.open_map(app.by_code["07"])
	app.place_test(10, 5)
	key(KEY_Z)
	ui.advance(3.)
	check(ui.words.text.contains("15金"), "Xuzhou inn quote")
	key(KEY_ESCAPE)
	ui.advance(368. / 60.)
	key(KEY_Z)
	ui.advance(.5)
	check(not ui.field.inn.active, "dismissed inn")
	visit("诸葛亮")
	check(
		ui.mode == ui.Mode.TALK and ui.portrait.accessibility_name == "诸葛亮" and ui.portrait.visible,
		"officer selected in archive"
	)
	key(KEY_Z)
	await snap("kongming")
	preload("res://tools/support/dialogue_steps.gd").talk(ui)
	app.open_map(app.by_code["02"])
	var resident = people.active[1]
	var from: Vector2 = resident.at
	for i in 430:
		people.advance(app, 1. / 60.)
	check(resident.at != from, "villagers move")
	var frozen: Vector2 = resident.at
	key(KEY_N)
	app._process(.16)
	check(resident.at == frozen, "freeze when browsing")
	key(KEY_ESCAPE)
	app.open_map(1)
	app.place_test(297, 282)
	app.route_step(Vector2.DOWN, "46")
	check(app.maps[app.index].code == "46", "guarded gate")
	app.test_travel()
	if "--all" in OS.get_cmdline_user_args():
		await test_people()
	print("PEOPLE ", "FAIL" if errors else "PASS", " errors=", errors)
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(errors > 0))
