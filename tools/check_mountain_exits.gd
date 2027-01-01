extends "res://tools/check_chapter_six.gd"
## 从大地图进入蜀栈道，沿可行走路线取北边两个宝箱。另用真实行军逐格检查山道外缘。


func run():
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
	f.records.folder = "user://mountain_exits_" + str(OS.get_process_id())
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	inject([3, 15, 87, 123, 124], 35)
	f.s.chapter = 6
	f.s.flags.merge({"ma_done": true, "done_58": true, "fu_shore": true})
	c.set_stage(Step.SHU)
	app.noclip = false
	for x in [119, 122]:
		visit_chest(x)
		if failures:
			break
	for code in ["68", "65", "66", "36", "62"]:
		check_edges(code)
	# 备用山图的北向洞口是明确的图内出口，不能当作崖边拦住。
	app.open_map(app.by_code["62"])
	app.history = [[app.by_code["00"], Vector2(119, 111) * 16 + Vector2(8, 8), Vector2.DOWN]]
	app.place_test(10, 6)
	walk(Vector2i.UP)
	check(c.code == "00" and cell() == Vector2i(119, 111), "cave mouth facing north")
	app.open_map(app.by_code["P61-10"])
	app.history = [[app.by_code["00"], Vector2(100, 135) * 16 + Vector2(8, 8), Vector2.DOWN]]
	for x in [4, 5, 6, 7, 8, 11, 15]:
		app.place_test(x, 0)
		walk(Vector2i.UP)
		check(c.code == "P61-10" and cell() == Vector2i(x, 0) and app.history.size() == 1, "north ridge")
	app.place_test(15, 8)
	walk(Vector2i.RIGHT)
	check(c.code == "00" and cell() == Vector2i(100, 135), "side exit still works")
	# 林间山道没有大地图入口，给它一层回程记录，确认西边的小路仍能离开。
	app.open_map(app.by_code["P65-5"])
	app.history = [[app.by_code["00"], Vector2(100, 135) * 16 + Vector2(8, 8), Vector2.DOWN]]
	app.place_test(45, 5)
	walk(Vector2i.UP)
	check(c.code == "P65-5" and cell() == Vector2i(45, 5), "trees above the chest")
	go(17, 12)
	walk(Vector2i.LEFT)
	check(c.code == "00" and app.history.is_empty(), "forest path west exit")
	check_manor()
	print("MOUNTAIN EXITS ", checks, " checks, ", failures, " failures")
	quit(int(failures > 0))


func check_manor():
	# 水镜庄北沿在图内第 15 行（从 0 起算），越过它和从东边出去原先都会触发回程。
	app.open_map(app.by_code["00"])
	app.place_test(225, 160)
	walk(Vector2i.RIGHT)
	check(c.code == "P49-18" and cell() == Vector2i(15, 22), "enter Shuijing Manor")
	var trail: Array = app.history.duplicate(true)
	for x in [15, 14, 13, 12]:
		go(x, 16)
		walk(Vector2i.UP)
		check(c.code == "P49-18" and cell() == Vector2i(x, 16) and app.history == trail, "manor north " + str(x))
		if failures:
			return
	app.walk(Vector2.UP, 1., 2)
	check(app.pos == app.dest and not app.returning and app.pending.is_empty() and app.history == trail, "hold north")
	go(9, 21)
	check(c.code == "33", "enter Sima Hui's cottage")
	go(8, 14)
	go(16, 22)
	check(c.code == "00" and cell() == Vector2i(226, 160) and app.history.is_empty(), "manor east exit")
	app.place_test(225, 160)
	walk(Vector2i.RIGHT)
	go(15, 29)
	walk(Vector2i.DOWN)
	check(c.code == "00" and cell() == Vector2i(226, 160) and app.history.is_empty(), "manor south exit")


func visit_chest(x: int):
	var west := x == 119
	var chest := Vector2i(21 if west else 59, 0)
	var treasure := "229,1815" if west else "267,1815"
	app.open_map(app.by_code["00"])
	app.place_test(x, 111 if west else 109)
	walk(Vector2i.UP if west else Vector2i.DOWN)
	check(c.code == "68" and app.history.size() == 1, "enter from " + str(x))
	go(chest.x, chest.y)
	check(cell() == chest, "reach chest " + treasure)
	if failures:
		return
	walk(Vector2i.UP)
	check(c.code == "68" and cell() == chest, "stay at north chest " + treasure)
	if failures:
		return
	key(KEY_Z)
	pages()
	check(f.s.found.has(treasure), "open chest " + treasure)
	record(6)
	app.gate_delay = 0.
	app.walk(Vector2.UP, 1., 2)
	check(c.code == "68" and cell() == chest and f.s.found.has(treasure), "hold up after reload " + treasure)
	check(app.dest == app.pos and app.pending.is_empty() and not app.returning, "no delayed transfer")
	go(79 if west else 0, 21)
	walk(Vector2i.RIGHT if west else Vector2i.LEFT)
	check(c.code == "00" and cell() == Vector2i(122 if west else 119, 110), "cross Shu path")


func check_edges(code: String):
	app.open_map(app.by_code[code])
	app.history = [[app.by_code["00"], Vector2(119, 111) * 16 + Vector2(8, 8), Vector2.DOWN]]
	var size: Vector2i = app.grid.get_size()
	var origin: Vector2i = Vector2i(app.people.origin)
	var blocked := 0
	var doors := 0
	for d in DIRS:
		for i in (size.x if d.y else size.y):
			var edge := Vector2i(i, 0 if d.y < 0 else size.y - 1)
			if d.x:
				edge = Vector2i(0 if d.x < 0 else size.x - 1, i)
			if app.tile_flag(edge) >= 8:
				continue
			var link: Array = app.doors.get(origin + edge + d, [])
			app.place_test(edge.x, edge.y)
			var trail: Array = app.history.duplicate(true)
			walk(d)
			if not link.is_empty() and link[5] == 1:
				check(c.code == link[2] and cell() == Vector2i(link[3], link[4]), "door " + code + str(edge))
				doors += 1
			else:
				check(c.code == code and cell() == edge and app.history == trail, "closed " + code + str(edge))
				blocked += 1
			if c.code != code:
				app.open_map(app.by_code[code])
	print("EDGES ", code, " blocked=", blocked, " doors=", doors)
	# 圣山的门位于图内，已由第四章来回穿越。这里统计的只是地图外缘。
	var expected := {"68": [56, 8], "65": [8, 7], "66": [3, 9], "36": [8, 0], "62": [22, 0]}
	check([blocked, doors] == expected[code], "covered perimeter " + code)
