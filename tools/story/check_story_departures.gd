extends "res://tools/check_chapter_four.gd"
## 只检验离场和控制权，完全不进战斗。地图、格子、角色、镜头和逐帧移动都使用游戏本身。
const Exit = preload("res://game/world/story_exit.gd")
const Rescue = Four.Changban
const Xu = Three.Xu
const DIRECT := [
	["R47-6", 125, Vector2i(6, 3), Vector2i(6, 4), Vector2i(9, 14), "D"],
	["R47-6", 125, Vector2i(6, 3), Vector2i(6, 2), Vector2i(9, 14), "D"],
	["R47-6", 125, Vector2i(6, 3), Vector2i(5, 3), Vector2i(9, 14), "D"],
	["R47-6", 125, Vector2i(6, 3), Vector2i(7, 3), Vector2i(9, 14), "D"],
	["22", Xu.GUEST, Vector2i(5, 8), Vector2i(5, 9), Vector2i(7, 14), "D"],
	["22", Xu.GUEST, Vector2i(5, 8), Vector2i(6, 8), Vector2i(7, 14), "D"],
	["3F", Xu.GUEST, Vector2i(9, 8), Vector2i(9, 9), Vector2i(7, 14), "D"],
	["3B", Rescue.GAN, Vector2i(8, 23), Vector2i(9, 23), Vector2i(15, 29), "D"],
	["3B", Rescue.GAN, Vector2i(8, 23), Vector2i(8, 24), Vector2i(15, 29), "D"],
	["38", Rescue.GAN, Vector2i(14, 23), Vector2i(15, 24), Vector2i(31, 17), "R"],
	["26", 157, Vector2i(32, 6), Vector2i(33, 6), Vector2i(47, 7), "R"],
	["21", 135, Vector2i(24, 5), Vector2i(23, 6), Vector2i(24, 29), "D"],
	["21", 138, Vector2i(21, 19), Vector2i(21, 18), Vector2i(23, 29), "D"],
	["21", 138, Vector2i(27, 19), Vector2i(27, 18), Vector2i(23, 29), "D"],
	["21", 139, Vector2i(14, 5), Vector2i(13, 5), Vector2i(23, 29), "D"],
	["21", 139, Vector2i(15, 5), Vector2i(16, 5), Vector2i(23, 29), "D"],
	["94", 464, Vector2i(6, 7), Vector2i(7, 6), Vector2i(6, 29), "D"],
	["85", 406, Vector2i(13, 8), Vector2i(14, 8), Vector2i(13, 14), "D"],
	["00", 98, Vector2i(238, 140), Vector2i(243, 140), Vector2i(230, 140), "L"]
]
const FURTHER := [
	["3F", 253, Vector2i(7, 6), Vector2i(6, 6), 0x75ab3],
	["R47-8", 78, Vector2i(8, 5), Vector2i(8, 4), 0x74db4],
	["92", 453, Vector2i(6, 5), Vector2i(6, 6), 0x76e3e],
	["92", 455, Vector2i(6, 7), Vector2i(7, 6), 0x7717b],
	["98", 471, Vector2i(8, 5), Vector2i(8, 6), 0x777c4],
	["94", 465, Vector2i(6, 5), Vector2i(7, 6), 0x77706],
	["00", 13, Vector2i(200, 42), Vector2i(200, 45), 0x75498]
]


func prepare(row: Array):
	app.open_map(app.by_code[row[0]])
	app.pos = Vector2(row[3]) * 16. + Vector2(8, 8)
	app.form_up(Vector2.UP, true)
	for other in app.people.active.duplicate():
		app.people.remove_actor(other)
	var actor = app.people.spawn(app, row[1], Vector2(row[2]) * 16. + Vector2(8, 8))
	app.refresh()
	c.walk_scene.start()
	return actor


func direct(row: Array, entering := false):
	var actor = prepare(row)
	var original: Vector2 = app.pos
	var path = c.walk_scene
	var label := "%s %s %s" % [row[0], row[1], row[3]]
	path.passage(app, [[row[1], row[4], row[5]]], entering)
	check(path.paths.size() == 1, "depart " + label)
	if path.paths.is_empty():
		return
	var steps: String = path.paths[0][1]
	var reached := false
	var start: Vector2 = actor.at
	var first: Vector2 = start
	var blocked := false
	var jumps := false
	var walked := 0
	for i in path.end_tick:
		if i == 0 or i % 8 == 7:
			app.refresh()
		path.frame(app)
		path.ticks += 1
		if not actor.at.is_equal_approx(first) and is_equal_approx(actor.at.distance_to(first), 2.):
			walked += 1
		else:
			jumps = true
		first = actor.at
		if i % 8 == 7:
			if Vector2i(actor.at / 16.) == row[4]:
				reached = true
			if actor.at == original or (app.in_bounds(actor.at) and not app.valid(actor.at)):
				blocked = true
		if i + 1 < path.end_tick and actor not in app.people.active:
			check(false, "premature removal " + label)
			break
	check(
		not blocked and (reached or Exit.outside(app, row[4])),
		"clear passage via gate " + label + " " + steps
	)
	check(not jumps and walked == steps.length() * 8, "continuous motion " + label)
	var end := Vector2i((start if entering else first) / 16.)
	check(
		(app.interior_view and end.y > app.grid.get_height()) or Exit.outside(app, end),
		"beyond image " + label
	)
	check((actor in app.people.active) == entering, "actor list " + label)
	if entering:
		check(actor.at == actor.home and not actor.passing and not actor.offstage, "return to post " + label)
	check(
		path.advance(app, 0.) and app.pos == original and app.index == app.by_code[row[0]],
		"player and map unchanged " + label
	)
	print("PASSAGE ", label, " ", steps, " ", end)


func original_path(row: Array):
	var actor = prepare(row)
	var path = c.walk_scene
	var original: String = path.Paths.steps(path.Paths.actor_plan(app, actor, row[4], false))
	path.march(app, [[row[1], row[4], false]], true)
	var extended: String = path.paths[0][1]
	var label := "%s %s %s" % [row[0], row[1], extended]
	check(extended.begins_with(original), "cartridge path preserved " + label)
	path.advance(app, path.end_tick / 60. + .001)
	var at := Vector2i(actor.at / 16.)
	check(
		(app.interior_view and at.y > app.grid.get_height()) or Exit.outside(app, at),
		"exit to edge " + label + str(at)
	)
	check(
		(
			actor.offstage
			and not actor.flat.visible
			and not actor.body.visible
			and not app.people.occupied(actor.at)
		),
		"off duty " + label
	)
	print("CONTINUE ", label, " ", at)


# 从实际示警和复谈进入退场，避免只测寻路却漏掉对白后直接清人的分支。
func hall_exit(slot: int, hero: Vector2i, cue: String):
	inject([11, 3], 99)
	if slot == 138:
		f.s.flags.chapter_three = Three.Step.RAID
		f.s.flags.liu_qi_summon = true
	else:
		f.s.chapter = 4
		f.s.flags.chapter_four = Four.Step.YIELD
		f.s.flags.death_done = true
	app.open_map(app.by_code["21"])
	app.pos = Vector2(hero) * 16. + Vector2(8, 8)
	app.form_up(Vector2.DOWN, true)
	app.refresh()
	if slot == 138:
		check(c.arrived("21", false), "Yi Ji warns at the aisle")
		approach()
	else:
		app.people.cue = cue
		app.people.sync_story(app, "21")
		check(c.talk(slot), "Cai Mao audience")
	var actor = app.people.by_slot(slot)
	check(actor != null and ui.mode == ui.Mode.TALK, "speaker present " + cue)
	for i in 20:
		if ui.mode != ui.Mode.TALK: break
		ui.advance_page()
	var path = c.walk_scene
	check(ui.mode == ui.Mode.APPROACH and path.paths.size() == 1, "walk before cleanup " + cue)
	if path.paths.size() != 1 or actor == null: return
	var steps: String = path.paths[0][1]
	check(path.paths[0][0] == actor and actor.exiting, "leaving speaker " + cue)
	check(steps == Exit.plan(app, actor, Vector2i(23, 29), "D") and "D" in steps, "south door " + cue)
	approach()
	check(not app.people.by_slot(slot) and app.people.cue.is_empty(), "remove after exit " + cue)
	if slot == 138:
		check(f.s.flags.get("raid_warned", false) and not ui.busy(), "secret passage available")
		check(not c.arrived("21", false), "no repeat warning")
	else:
		check(ui.mode == ui.Mode.TALK and ui.pages[0].begins_with("刘备："), "Liu Bei responds after exit")
		pages()
	check(c.code == "21" and cell() == hero and not ui.busy(), "hall control " + cue)
	print("HALL EXIT ", cue, " ", hero, " ", steps)


func shore_exit(hero: Vector2i):
	inject([11, 3], 99)
	f.s.chapter = 5
	f.s.flags.chapter_five = c.Five.Step.WULING
	f.s.flags.done_48 = true
	app.open_map(app.by_code["V3D-16-25"])
	var gong = app.people.by_slot(251)
	check(gong != null, "Gong Zhi on the cape")
	if not gong:
		return
	app.pos = Vector2(hero) * 16. + Vector2(8, 8)
	app.form_up((gong.cell - app.pos).normalized(), true)
	app.refresh()
	ui.talk()
	pages()
	check(f.current.get("id", "") == "confirm", "Gong Zhi offer")
	key(KEY_Z)
	for i in 20:
		if ui.mode != ui.Mode.TALK:
			break
		ui.advance_page()
	var path = c.walk_scene
	check(ui.mode == ui.Mode.APPROACH and path.paths.size() == 1, "Gong Zhi departs")
	if path.paths.size() != 1:
		return
	var steps: String = path.paths[0][1]
	var point: Vector2 = gong.cell
	for direction in steps:
		point += Vector2(Exit.DELTA[direction]) * 16.
		check(app.valid(point), "Gong Zhi crosses blocked terrain " + str(point))
	check(Exit.outside(app, Vector2i(point / 16.)), "Gong Zhi walks out of view")
	approach()
	check(cell() == hero and not ui.busy() and not app.people.by_slot(251), "return control on shore")
	check(f.s.flags.get("gong_pledged", false) and "吊桥" in c.goal(), "bridge after shore")
	print("SHORE EXIT ", hero, " ", steps)


func run():
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	c = ui.campaign
	f = ui.field
	army = f.army
	f.fast_text = true
	f.encounters = false
	f.records.folder = "user://departure_check_" + str(OS.get_process_id())
	await process_frame
	for k in [KEY_ENTER, KEY_ENTER]:
		key(k)
		await process_frame
	preload("res://tools/support/dialogue_steps.gd").opening(ui)
	pages()
	inject([11, 3], 99)
	for view in [[1280, 720, true], [1600, 720, true], [1280, 720, false]]:
		root.size = Vector2i(view[0], view[1])
		app.tilted = view[2]
		await process_frame
		print("CAMERA ", app.get_viewport_rect().size, " tilted=", view[2])
		for row in DIRECT:
			direct(row)
			if row[1] == Xu.GUEST:
				direct(row, true)
		for row in FURTHER:
			original_path(row)
		hall_exit(138, Vector2i(21, 18), "raid")
		hall_exit(139, Vector2i(13, 5), "cai")
		hall_exit(139, Vector2i(16, 5), "cai_right")
		shore_exit(Vector2i(2, 10))
		shore_exit(Vector2i(3, 9))
	print("STORY DEPARTURES ", checks, " checks, ", failures, " failures")
	quit(int(failures > 0))
