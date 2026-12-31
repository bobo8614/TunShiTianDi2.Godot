extends SceneTree
## 用运行时的场景、键位、地图和独立测试存档验证第一章边界。
const Chapter = preload("res://game/story/chapter_one.gd")
const FieldLines = preload("res://game/story/field_dialogue.gd")
const Step = Chapter.Step
var app
var ui
var f
var c
var army
var checks := 0
var failed := 0
var output := ""


func _initialize():
	call_deferred("run")


func check(value: bool, label: String):
	checks += 1
	if not value:
		failed += 1
		printerr(
			"FAIL ",
			label,
			" map=",
			c.code,
			" cell=",
			Vector2i(app.pos / 16),
			" mode=",
			ui.mode,
			" stage=",
			c.step
		)


func key(code: Key = KEY_Z):
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	app._input(ev)


# 核对事件编号所指的完整分页和实际首屏，换行由对话框按字体重新排版。
func showing(id: String, count: int) -> bool:
	var expected := FieldLines.text(id).split("\f")
	if ui.mode != ui.Mode.TALK or ui.page != 0 or ui.pages.size() != count or expected.size() != count:
		return false
	for i in count:
		if ui.pages[i].replace("\n", "") != expected[i].replace("\n", ""):
			return false
	var first: String = expected[0]
	if ui.box.portrait.visible and first.contains("："):
		first = first.substr(first.find("：") + 1)
	return ui.words.text.replace("\n", "") == f.chinese.display(first).replace("\n", "")


func pages():
	for i in 24:
		if ui.mode == ui.Mode.APPROACH:
			ui.advance(2.)
		elif ui.mode == ui.Mode.TALK and ui.page_delay > 0:
			ui.advance(2.)
		elif ui.mode == ui.Mode.TALK:
			key()
		else:
			return
	check(false, "dialogue loop")


func snap(name: String):
	if output.is_empty():
		return
	app.refresh()
	for i in 5:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(name + ".png")) == OK, name)


func place(code: String, x: int, y: int, d := Vector2.UP):
	if c.code != code:
		app.open_map(app.by_code[code])
	app.place_test(x, y)
	app.facing[0] = d
	app.refresh()


func walk(d: Vector2):
	app.gate_delay = 0.
	app.walk(d, app.step_seconds(), 1)


func reset(step: int, escorts := false):
	c.new_game()
	f.fast_text = true
	f.encounters = false
	if escorts:
		c.roster.join(201)
		c.roster.join(240)
	if step >= Step.CITY and step < Step.LETTER:
		c.roster.join(2)
	if step >= Step.JI_LING and step < Step.LETTER:
		c.roster.join(3)
	if step >= Step.SIEGE:
		c.roster.join(7, 201)
	c.set_stage(step)


func quantity(k: int) -> int:
	var count: int = f.s.key_items.count(k)
	for item in f.s.armory:
		if item[0] == k:
			count += item[1]
	for id in f.s.order:
		for item in army.bag(id):
			if item[0] == k:
				count += item[1]
	return count


func test_pickup_music():
	for enhanced in [false, true]:
		reset(Step.JI_LING)
		place("03", 27, 2)
		app.bgm.set_versions(enhanced, enhanced)
		app.bgm.return_to_map()
		f.fast_text = false
		f.receive_treasure("59,272", Chapter.MAP)
		check(
			app.bgm.current_track == 0x18 and app.bgm.playing and app.bgm.celebrating, "music before reveal"
		)
		var playing = app.bgm.get_stream_playback()
		key(KEY_X)
		check(ui.mode == ui.Mode.TALK and ui.page == 0, "B keeps treasure message")
		pages()
		f.receive_treasure("59,272", Chapter.MAP)
		pages()
		check(app.bgm.get_stream_playback() == playing, "no repeat after reading")
		app.bgm.return_to_map()
		f.receive_treasure("61,272", 98)
		pages()
		check(not app.bgm.celebrating, "ordinary medicine")
		c.run([["say", "254", true]])
		key(KEY_X)
		check(
			ui.mode == ui.Mode.TALK and ui.page == 0 and not app.bgm.celebrating, "B does not trigger award"
		)
		pages()
		check(app.bgm.current_track == 0x18 and app.bgm.celebrating, "read story award")
		app.bgm.return_to_map()


func test_box():
	reset(Step.JI_LING)
	place("03", 27, 3)
	key()
	pages()
	check(f.s.found.is_empty() and ui.words.text == "什么也没有发现", "FC search uses feet")
	walk(Vector2.UP)
	check(f.records.write(1), "write closed slot")
	app.place_test(27, 4)
	await snap("chest-before")
	app.place_test(27, 2)
	key()
	check(ui.words.text == "刘备向四处张望", "002")
	key()
	check(ui.words.text == "找到了宝箱" and app.grid.get_pixel(27, 2).r8 == 1, "005 and immediate visible change")
	await snap("chest-opening")
	key()
	check(ui.words.text == "得到了地图" and app.bgm.current_track == 0x18, "007 and music")
	pages()
	check(f.s.found.has("59,272") and f.records.write(2), "save opened slot")
	app.place_test(27, 4)
	await snap("chest-after")
	check(app.paper.city.grid.get_pixel(27, 2).r8 == 1, "stage invalidation")
	check(app.visual_grid.get_pixel(27, 2).r8 == 1, "flat map grid")
	if DisplayServer.get_name() != "headless":
		check(
			app.mat.get_shader_parameter("grid").get_image().get_pixel(27, 2).r8 == 1, "flat map GPU texture"
		)
	app.tilted = false
	app.refresh()
	await snap("chest-flat")
	app.tilted = true
	check(f.records.restore(1), "reload closed")
	app.refresh()
	check(
		app.grid.get_pixel(27, 2).r8 == 0 and app.paper.city.grid.get_pixel(27, 2).r8 == 0,
		"same-map load closes"
	)
	check(f.records.restore(2), "reload opened")
	app.refresh()
	check(
		app.grid.get_pixel(27, 2).r8 == 1 and app.paper.city.grid.get_pixel(27, 2).r8 == 1,
		"same-map load opens"
	)
	place("04", 15, 18)
	place("03", 27, 2)
	check(app.grid.get_pixel(27, 2).r8 == 1, "reentry keeps open")
	var count := 0
	for code in ["03", "04"]:
		app.open_map(app.by_code[code])
		var origin := Vector2i(app.people.origin)
		var raw: Image = app.map_library.images.image(app.maps[app.index].grid)
		for loc in army.db.chests:
			var at := Vector2i(int(loc.get_slice(",", 0)), int(loc.get_slice(",", 1))) - origin
			if not Rect2i(Vector2i.ZERO, raw.get_size()).has_point(at):
				continue
			count += 1
			if app.grid.get_pixelv(at).r8 == 1:
				continue
			check(raw.get_pixelv(at).r8 == 0, "bank closed tile " + loc)
			app.place_test(at.x, at.y)
			army.bag(1).clear()
			var gold: int = f.s.gold
			var k: int = army.db.chests[loc]
			var items := quantity(k)
			key()
			pages()
			var tile: Color = app.grid.get_pixelv(at)
			check(
				f.s.found.has(loc) and tile.r8 == 1 and tile.g8 == raw.get_pixelv(at).g8,
				"open preserves collision " + loc
			)
			check(f.s.gold > gold if k < 8 else quantity(k) == items + 1, "reward " + loc)
			var before: Array = [f.s.gold, quantity(k)]
			key()
			pages()
			check(ui.words.text == "什么也没有发现" and before == [f.s.gold, quantity(k)], "repeat " + loc)
	check(count == 13 and f.s.found.size() == 13, "13 unique chests")
	army.bag(1).clear()
	army.bag(2).assign([[0x54, 3, false]])
	army.collect("stack_test", 0x54)
	check(
		army.bag(1).is_empty() and army.bag(2)[0][1] == 4, "834F stack takes priority over earlier empty slot"
	)
	print("CHESTS ", count, " including map, gold, equipment, medicine, same-map saves and reentry")


func fill_bags():
	for id in f.s.order:
		var bag: Array = army.bag(id)
		bag.clear()
		while bag.size() < 6:
			bag.append([84, 9, false])
		bag[0] = [0x66, 1, false]


func test_full():
	reset(Step.AUDIENCE)
	place("03", 23, 2)
	fill_bags()
	var original: Array = army.bag(1).duplicate(true)
	key()
	pages()
	check(
		army.bag(1) == original and f.s.armory.has([37, 1, false]) and f.s.found.has("55,272"),
		"gear bypasses full bags"
	)
	place("03", 29, 2)
	key()
	pages()
	check(
		not ui.busy() and ui.words.text.contains("辎重"), "full pack announces stock without an exchange prompt"
	)
	check(
		army.bag(1) == original and app.grid.get_pixel(29, 2).r8 == 1 and f.s.found.has("61,272"),
		"open chest without replacing anything"
	)
	check(f.s.armory.has([98, 1, false]), "medicine in stock")
	key()
	pages()
	check(ui.words.text == "什么也没有发现" and quantity(98) == 1, "overflowing chest cannot pay twice")
	reset(Step.LETTER)
	place("1E", 8, 4)
	f.s.found["59,272"] = true
	fill_bags()
	check(c.roster.give(Chapter.MAP), "map accepted with every pack full")
	var before: Dictionary = f.s.members.duplicate(true)
	key()
	check(
		ui.mode == ui.Mode.TALK and not c.roster.carries(Chapter.LETTER),
		"Zheng starts writing without a use prompt"
	)
	check(showing("123", 6), "map to 123 without 1E1")
	pages()
	check(
		not ui.busy() and f.s.members == before and f.s.key_items == [Chapter.MAP, Chapter.LETTER],
		"letter bypasses full bags"
	)
	check(c.step == Step.FERRY and c.roster.carries(Chapter.LETTER), "letter and stage")
	key()
	check(showing("124", 1), "124")
	pages()
	print("FULL PACK stock overflow, no discard, shared letter and repeat")


func check_residents(late: bool):
	var expected := {0x10d: 0x11e, 0x10e: 0x11f, 0x10f: 0x120, 0x110: 0x122}
	var count := 0
	for actor in app.people.active:
		var lines: Array = actor.data.lines
		if lines.size() != 2 or not expected.has(int(lines[0])):
			continue
		var slot: int = int(lines[0])
		var text: String = app.people.text_for(actor.id, late)
		check(text == c.text_for("%x" % (expected[slot] if late else slot)), "town dialogue " + str(slot))
		count += 1
	check(count == 4, "all four residents")


func test_town():
	reset(Step.CITY)
	place("02", 10, 18, Vector2.DOWN)
	walk(Vector2.DOWN)
	for i in [16, 24, 48, 8]:
		ui.advance(i / 60.)
		var pt: Vector2i = {
			16: Vector2i(16, 24), 24: Vector2i(16, 21), 48: Vector2i(10, 21), 8: Vector2i(10, 20)
		}[i]
		check(Vector2i(app.people.by_role(3).at / 16) == pt, "Zhang waypoint " + str(pt))
	pages()
	key(KEY_X)
	check(showing("109", 1), "109")
	pages()
	check(f.current.get("id") == "confirm", "Zhang Fei insists")
	key()
	pages()
	check(c.step == Step.JI_LING, "108 join")
	place("02", 22, 13)
	check_residents(false)
	key()
	check(showing("111", 3), "111")
	pages()
	key()
	check(showing("112", 1), "112")
	pages()
	place("1E", 8, 4)
	check(not app.people.by_role(0x104), "no Zheng before 64C4")
	place("00", 339, 142, Vector2.RIGHT)
	walk(Vector2.RIGHT)
	check(Vector2i(app.pos / 16) == Vector2i(340, 142) and not ui.busy(), "no invented Ji Ling tripwire")
	walk(Vector2.DOWN)
	check(Vector2i(app.pos / 16) == Vector2i(340, 142) and not ui.busy(), "walking into NPC is not talk")
	c.set_stage(Step.YUAN_YIN)
	place("00", 359, 102)
	walk(Vector2.UP)
	check(Vector2i(app.pos / 16) == Vector2i(359, 101) and not ui.busy(), "no invented Yuan Yin tripwire")
	c.set_stage(Step.YUAN_SHU)
	place("04", 14, 18, Vector2.RIGHT)
	walk(Vector2.RIGHT)
	check(Vector2i(app.pos / 16) == Vector2i(15, 18) and not ui.busy(), "no invented Yuan Shu tripwire")
	key()
	check(showing("115", 1), "115")
	reset(Step.CHE_ZHOU)
	for stage in [Step.CHE_ZHOU, Step.CHEN_DENG]:
		c.set_stage(stage)
		place("00", 321, 119)
		walk(Vector2.UP)
		check(c.code == "02" and c.step == stage, "normal return")
		check_residents(true)
		check(not app.people.by_role(0x101) and app.people.by_role(7) != null, "Dong Cheng replaced")
		check((app.people.by_role(241) != null) == (stage == Step.CHE_ZHOU), "Che Zhou condition")
		walk(Vector2.DOWN)
		check(c.code == "00" and not ui.busy(), "free exit before recruiting Chen")
	place("02", 20, 28)
	key()
	pages()
	key(KEY_X)
	check(showing("11c", 1), "11C")
	pages()
	key()
	pages()
	check(c.step == Step.SIEGE and army.db.bags["201"].all(func(r): return quantity(r[0]) > 0), "11D")
	print("TOWN scripts, refusal, residents, collision, warning, pre-siege exits")


func test_wounded_retreat():
	reset(Step.SIEGE)
	place("00", 321, 118, Vector2.DOWN)
	f.s.order = [2, 3, 1, 7]
	army.member(3).hp = 0
	f.update_walk()
	walk(Vector2.DOWN)
	check(ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == 4, "gate retry after returning to the world")
	ui.advance(66. / 60.)
	ui.advance(72. / 60.)
	for i in 5:
		key()
	f.fast_text = false
	# 两倍战斗演出从第 18 帧开始报将，正常文字每两个逻辑帧一个字。
	var reveal_frame: int = ui.siege.appear[0] + 4
	ui.advance(reveal_frame / 60.)
	check(ui.siege.lines() == PackedStringArray(["曹操"]), "normal text reveals 030 gradually")
	ui.advance((414. - reveal_frame) / 60.)
	check(f.current.id == "battle" and f.chosen.id == 2, "first living officer in reordered party")
	f.current.pos = 5
	key()
	ui.advance(17. / 60.)
	check(ui.siege.lines() == PackedStringArray(["刘备"]), "normal retreat text")
	ui.advance(52. / 60.)
	# $96FF 为 [关羽、刘备、陈登、空、空]。伤员在布阵时已经被跳过，撤退不留空位。
	check(f.fight.sides[0].map(func(u): return u.id) == [2, 1, 7], "JP 4 siege-wounded")
	check(
		(
			ui.siege.turns == [0, 1, 2]
			and ui.siege.turned(1)
			and not ui.siege.turned(2)
			and not ui.siege.turned(3)
		),
		"wounded officer not deployed"
	)
	await snap("siege-fallen")
	if output:
		var stage = ui.battlefield
		check(
			stage.units[1].visible and stage.units[2].visible and not stage.units[3].visible,
			"three active ally positions"
		)
	for i in range(69, 205):
		ui.advance(1. / 60.)
	check(
		ui.mode == ui.Mode.TALK and f.s.order == [1, 7] and app.facing[0] == Vector2.DOWN,
		"three live units reach 126 six frames sooner"
	)
	pages()
	f.fast_text = true
	walk(Vector2.DOWN)
	check(app.party_member_visible(1), "Chen Deng follows on the next step")
	walk(Vector2.UP)
	ui.advance(66. / 60.)
	for frame in 480:
		if f.current.get("id") != "siege":
			break
		ui.advance(1. / 60.)
	check(f.current.id == "battle" and f.fight.fixed == 5, "return without prologue")
	await snap("siege-return")
	if output:
		check(
			ui.battlefield.units[0].material.get_shader_parameter("facing") == -1.,
			"next battle faces forward"
		)
	f.current.pos = 5
	key()
	key()
	check(f.current.id == "retreat", "group 5 also turns without repeating the separation")
	ui.advance(2.)
	check(not ui.busy() and c.step == Step.LETTER, "no second separation")


func test_siege():
	reset(Step.SIEGE)
	place("00", 321, 118)
	for id in f.s.order:
		army.member(id).hp = 0
	c.after_battle(4, "lose")
	check(
		c.step == Step.SIEGE and c.code == "0D" and Vector2i(app.pos / 16) == Vector2i(7, 6),
		"siege defeat checkpoint"
	)
	check(army.active() == [1, 2, 3] and army.member(7).hp == 0, "only A258 heroes revived")
	check(f.records.write(1) and f.records.restore(1), "palace checkpoint save")
	place("00", 321, 118)
	c.after_battle(4, "win")
	check(f.s.order == [1, 7] and ui.mode == ui.Mode.APPROACH, "victory hands off to the separation scene")
	ui.advance(3.)
	pages()
	check(c.step == Step.LETTER and not ui.busy(), "victory unlocks the letter without a second siege")
	check(f.records.restore(1), "independent retreat fixture")
	place("00", 321, 118)
	c.after_battle(4, "escape")
	check(
		c.step == Step.SIEGE and f.s.order == [1, 7] and ui.mode == ui.Mode.APPROACH, "separation on retreat"
	)
	key()
	ui.advance(.5)
	check(
		ui.mode == ui.Mode.APPROACH and app.facing[0] == Vector2.DOWN,
		"F245 removes two officers before the hold"
	)
	ui.advance(.5)
	check(app.facing[0] == Vector2.LEFT, "B96F")
	ui.advance(10. / 60.)
	check(app.facing[0] == Vector2.RIGHT, "B97B")
	ui.advance(10. / 60.)
	check(app.facing[0] == Vector2.DOWN and showing("126", 1) and c.step == Step.SIEGE, "126")
	pages()
	check(c.step == Step.LETTER, "unlock after 126")
	place("00", 321, 119)
	walk(Vector2.UP)
	check(
		ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == 5 and Vector2i(app.pos / 16) == Vector2i(321, 119),
		"return has group 5"
	)
	ui.advance(2.)
	for frame in 480:
		if f.current.get("id") != "siege":
			break
		ui.advance(1. / 60.)
	check(f.current.get("id") == "battle" and f.fight.fixed == 5, "no replay of 125")
	f.current.pos = 5
	key()
	key()
	ui.advance(63. / 60.)
	check(ui.siege.turned(0) and not ui.siege.turned(1), "group 5 turns in order")
	ui.advance(1.)
	check(c.step == Step.LETTER and not ui.busy(), "second retreat leaves campaign intact")
	for id in f.s.order:
		army.member(id).hp = 0
	c.after_battle(-1, "lose")
	check(c.code == "1E" and Vector2i(app.pos / 16) == Vector2i(8, 4), "Zheng checkpoint")
	check(army.active() == [1] and army.member(7).hp == 0, "Chen remains wounded")
	key()
	check(showing("1e1", 5), "1E1")
	pages()
	key()
	check(showing("1e2", 1), "1E2")
	pages()
	place("00", 358, 79)
	walk(Vector2.UP)
	walk(Vector2.UP)
	check(not ui.busy() and Vector2i(app.pos / 16) == Vector2i(358, 78), "no letter no boarding")
	c.set_stage(Step.FERRY)
	c.roster.give(Chapter.LETTER)
	walk(Vector2.UP)
	check(c.ferry.sailing, "event bit allows shared letter")
	for i in 700:
		if c.ferry.waiting:
			break
		ui.advance(1. / 60.)
	for i in 28:
		c.advance_ferry(1. / 60., Vector2.UP)
	check(c.step == Step.COMPLETE and f.s.chapter == 1, "no early switch of troop tables")
	f.s.chapter = 2
	check(
		f.records.write(2) and f.records.restore(2) and c.step == Step.COMPLETE and f.s.chapter == 1,
		"legacy completed save"
	)
	reset(Step.SIEGE)
	for id in [1, 7]:
		army.member(id).hp = 0
	c.after_battle(4, "escape")
	pages()
	check(army.member(1).hp == 1 and army.member(7).hp == 1, "B94F two survivors revive at one soldier")
	print("SIEGE actual retreat / checkpoint states / gate 5 / 1E1 and 1E2 / pier")


func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if output:
		DirAccess.make_dir_recursive_absolute(output)
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	f = ui.field
	c = ui.campaign
	army = f.army
	f.records.folder = "user://chapter_audit_" + str(OS.get_process_id())
	army.rng.seed = 20261222
	test_pickup_music()
	await test_box()
	await test_full()
	test_town()
	test_siege()
	await test_wounded_retreat()
	for slot in range(1, 3):
		f.records.erase(slot)
	print("CHAPTER AUDIT ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
