extends "res://tools/check_system.gd"
## 按实际方向、取消、手柄轴和绘制出的点击区域走菜单。所有资料只在本次测试内存里。
var render := false


class Panels:
	extends "res://game/ui/field_paint.gd"
	var boxes: Array[Rect2] = []

	func render(control):
		boxes.clear()
		super.render(control)

	func frame(x: float, y: float, w: float, h: float, portrait := false):
		boxes.append(Rect2(x, y, w, h))
		super.frame(x, y, w, h, portrait)


func draw(screen := ""):
	if not render:
		return
	field.queue_redraw()
	await RenderingServer.frame_post_draw
	if not screen.is_empty():
		await snap(screen)


func cursor(page: String, index: int):
	check(
		field.current.get("id") == page and field.current.get("pos") == index,
		"%s at %d, got %s at %d" % [page, index, field.current.get("id", "-"), field.current.get("pos", -1)]
	)


func axis(v: float, which := JOY_AXIS_LEFT_Y):
	var e := InputEventJoypadMotion.new()
	e.axis = which
	e.axis_value = v
	app._input(e)


func dpad(button: JoyButton, down: bool):
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = down
	app._input(e)


func pad_check():
	ui.home()
	axis(.95)
	check(ui.title_screen.cursor == 1, "left stick on title")
	axis(0.)
	ui.change(ui.Mode.FIELD)
	field.open_commands()
	cursor("root", 0)
	axis(.25)
	axis(1., JOY_AXIS_RIGHT_Y)
	cursor("root", 0)
	axis(.9)
	axis(.87, JOY_AXIS_LEFT_X)
	axis(.86)
	axis(0., JOY_AXIS_LEFT_X)
	cursor("root", 1)
	ui.advance(.2)
	cursor("root", 1)
	ui.advance(.17)
	cursor("root", 2)
	axis(.4)
	cursor("root", 2)
	axis(.2)
	ui.advance(.5)
	cursor("root", 2)
	dpad(JOY_BUTTON_DPAD_DOWN, true)
	ui.advance(.4)
	cursor("root", 4)
	dpad(JOY_BUTTON_DPAD_DOWN, false)
	ui.advance(.5)
	cursor("root", 4)
	dpad(JOY_BUTTON_DPAD_UP, true)
	dpad(JOY_BUTTON_A, true)
	dpad(JOY_BUTTON_A, false)
	ui.advance(.6)
	cursor("packs", 0)
	dpad(JOY_BUTTON_DPAD_UP, false)
	key(KEY_RIGHT)
	ui.touch_key(KEY_RIGHT, true)
	cursor("bag", 0)
	key(KEY_LEFT)
	ui.touch_key(KEY_LEFT, true)
	cursor("packs", 0)
	field.close()


func team_check():
	var escort := [2, party.LADY, 3, 1]
	var picks := [3]
	check(Panels.order_preview(escort, []) == [], "escort waits for first selection")
	check(Panels.order_preview(escort, picks) == [3, party.LADY], "fixed slot shown before third position")
	check(picks == [3] and escort[0] == 2, "preview does not change the squad or pending choices")
	field.open_commands()
	choose(1)
	choose(0)
	var original: Array = field.s.order.duplicate()
	choose(1)
	await draw("order_undo")
	key(KEY_X)
	check(field.current.extra.waiting == original, "undo restores entry at original position")
	for i in original.size():
		choose(0)
	check(field.current.extra.waiting.is_empty() and field.s.order == original, "unchanged order")
	await draw("order_done")
	ui.touch_key(KEY_ENTER, false)
	check(ui.mode == ui.Mode.FIELD, "finish order without another edit")
	field.open_commands()
	choose(0)
	key(KEY_DOWN)
	key(KEY_Z)
	key(KEY_RIGHT)
	cursor("officer", 2)
	key(KEY_X)
	cursor("members", 2)
	key(KEY_X)
	choose(2)
	choose(0)
	key(KEY_RIGHT)
	cursor("equip", 1)
	key(KEY_DOWN)
	cursor("equip", 2)
	key(KEY_UP)
	cursor("equip", 1)
	key(KEY_DOWN)
	key(KEY_RIGHT)
	check(field.current.extra.id == 2 and field.pages[-2].pos == 1, "next officer, same weapon slot")
	var first: Array = party.loadout(1).duplicate(true)
	key(KEY_Z)
	check(field.current.id == "wear" and field.current.extra.id == 2, "officer callback rebound")
	key(KEY_Z)
	check(party.worn(2, 0) != 0 and party.loadout(1) == first, "equipping does not modify former wearer")
	key(KEY_X)
	cursor("members", 1)
	choose(0)
	if render:
		ui.touch_key(KEY_DOWN, false)
		ui.touch_key(KEY_RIGHT, false)
		check(field.current.extra.id == 2, "next wearer by pad")
		ui.touch_key(KEY_LEFT, false)
		check(field.current.extra.id == 1, "previous wearer by pad")
	field.s.armory.clear()
	var swords := 0
	for k in range(8, 84):
		if party.slot(k) == 0 and party.compatible(1, k):
			party.stash(k)
			swords += 1
			if swords == 7:
				break
	choose(2)
	check(field.current.rows.size() == 7, "two pages of weapons with a partial last page")
	key(KEY_LEFT)
	cursor("wear", 5)
	key(KEY_DOWN)
	key(KEY_RIGHT)
	cursor("wear", 1)
	field.current.pos = 4
	key(KEY_RIGHT)
	cursor("wear", 6)
	await draw("equip_end")
	if render:
		ui.touch_key(KEY_LEFT, false)
		cursor("wear", 1)
		ui.touch_key(KEY_RIGHT, false)
		cursor("wear", 6)
	field.close()


func lists_check():
	field.s.armory.clear()
	for k in range(8, 40):
		party.stash(k, 3)
	field.open_commands()
	choose(3)
	key(KEY_UP)
	key(KEY_Z)
	key(KEY_RIGHT)
	key(KEY_DOWN)
	cursor("bag", 11)
	var item: int = field.current.extra.items[11].k
	key(KEY_X)
	check(field.packs.selection(field.current) == 11, "directory previews the remembered page")
	key(KEY_DOWN)
	key(KEY_Z)
	cursor("bag", 0)
	key(KEY_X)
	key(KEY_UP)
	key(KEY_Z)
	cursor("bag", 11)
	check(field.current.extra.items[11].k == item, "return to the same stock item")
	field.close()
	field.service({"lines": [0x49]})
	key(KEY_RIGHT)
	key(KEY_UP)
	key(KEY_Z)
	cursor("bag", 0)
	key(KEY_RIGHT)
	key(KEY_DOWN)
	key(KEY_X)
	key(KEY_LEFT)
	key(KEY_RIGHT)
	key(KEY_Z)
	cursor("bag", 11)
	field.close()
	field.s.store.clear()
	for k in range(84, 93):
		field.s.store.append([k, 1, false])
	field.service({"lines": [0x8c]})
	choose(1)
	key(KEY_RIGHT)
	cursor("withdraw", 8)
	await draw("warehouse_last")
	if render:
		ui.touch_key(KEY_RIGHT, false)
		cursor("withdraw", 0)
		ui.touch_key(KEY_LEFT, false)
		cursor("withdraw", 8)
	key(KEY_Z)
	key(KEY_X)
	cursor("withdraw", 8)
	field.close()


func arts_check():
	party.reset()
	for id in [8, 4, 5, 7]:
		ui.campaign.roster.join(id)
	field.s.advisor = 8
	field.s.level = 50
	field.s.tp = 240
	party.rest()
	field.update_walk()
	field.open_commands()
	choose(4)
	await draw("field_arts")
	for i in 2:
		if field.current.pos != i:
			ui.touch_key(KEY_DOWN, false)
		ui.touch_key(KEY_ENTER, false)
		check(
			(
				field.current.id == "magic"
				and (field.current.extra.spells[0] <= 20 or field.current.extra.spells[0] > 30) == (i == 0)
			),
			"arts group " + str(i)
		)
		key(KEY_X)
	key(KEY_X)
	choose(7)
	choose(1)
	field.current.pos = field.current.rows.find(field.Options.Option.TOUCH_LAYOUT)
	key(KEY_LEFT)
	check(ui.touch.editor == null, "no decrease for layout editor")
	field.current.pos = field.current.rows.find(field.Options.Option.PIXEL_FONT)
	var pixel: bool = field.pixel
	ui.touch_key(KEY_LEFT, false)
	ui.touch_key(KEY_LEFT, true)
	check(pixel != field.pixel, "hold does not toggle twice")
	key(KEY_RIGHT)
	field.close()


func dock_check(screen: String):
	if not render:
		return
	await draw(screen)
	var rects: Array = field.paint.boxes
	check(not rects.is_empty(), "visible dock " + screen)
	for i in rects.size():
		var box: Rect2 = rects[i]
		check(
			box.position.y >= field.paint.DOCK_Y and Rect2(0, 0, 1280, 720).encloses(box),
			"dock outside all five units " + screen
		)
		for j in i:
			check(not box.intersects(rects[j]), "independent panels " + screen)


func battle_check():
	app.open_map(0)
	party.bag(1).clear()
	for k in [84, 85, 86, 87, 88]:
		party.bag(1).append([k, 1, false])
	field.begin_combat(0)
	check(field.fight.sides[0].size() == 5 and field.fight.sides[1].size() == 5, "two complete lines")
	dpad(JOY_BUTTON_DPAD_RIGHT, true)
	ui.advance(.38)
	cursor("battle", 1)
	dpad(JOY_BUTTON_DPAD_RIGHT, false)
	key(KEY_LEFT)
	cursor("battle", 0)
	choose(4)
	key(KEY_UP)
	key(KEY_RIGHT)
	cursor("consume", 4)
	await dock_check("items")
	key(KEY_X)
	choose(2)
	await dock_check("spells")
	key(KEY_RIGHT)
	ui.touch_key(KEY_RIGHT, true)
	cursor("spell", 1)
	key(KEY_LEFT)
	choose(1 if field.fight.near_water else 0)
	check(field.current.id == "target" and field.current.extra.units.back().get("all", false), "group spell")
	key(KEY_RIGHT)
	check(field.current.extra.units[field.current.pos].get("all", false), "target entire team")
	await dock_check("all_targets")
	if render:
		var pad = ui.touch
		var enabled: bool = pad.visible
		pad.hide()
		var event := InputEventScreenTouch.new()
		event.position = field.get_global_transform() * field.paint.all_targets_rect().get_center()
		for down in [true, false]:
			event.pressed = down
			app._input(event)
		pad.visible = enabled
		check(field.current.id == "target" and field.fight.plans.is_empty(), "direct tap cannot cast")
		ui.touch_key(KEY_ENTER, false)
		check(field.current.id == "action" and field.fight.plans.size() == 1, "one plan per A")
	key(KEY_X)
	check(field.fight.plans.is_empty() and field.s.spent == 0, "cancel before casting")
	field.battle_root()
	choose(2)
	choose(0 if field.fight.near_water else 1)
	check(not field.info.is_empty(), "terrain warning")
	await dock_check("terrain")
	field.battle_root()
	for title in ["计策", "阵法"]:
		field.battle_root()
		var first := 31 if title == "计策" else 21
		field.spell_book(title, range(first, first + 7))
		key(KEY_RIGHT)
		key(KEY_DOWN)
		key(KEY_DOWN)
		cursor("spell", 5)
		ui.touch_key(KEY_DOWN, false)
		cursor("spell", 6)
		check(field.current.extra.spells[6] == first + 6 and field.fight.plans.is_empty(), "partial grid")
		if title == "计策":
			await dock_check("partial_grid")
		key(KEY_RIGHT)
		cursor("spell", 6)
		key(KEY_UP)
		cursor("spell", 4)
		key(KEY_PAGEDOWN)
		cursor("spell", 6)
		key(KEY_DOWN)
		cursor("spell", 0)
		key(KEY_X)
		check(field.current.id == "battle", "book cancel")
	for total in range(1, 7):
		field.battle_root()
		field.spell_book("计策", [31, 32, 33, 34, 35, 36].slice(0, total))
		for start in total:
			for code in [KEY_LEFT, KEY_UP, KEY_RIGHT, KEY_DOWN]:
				field.current.pos = start
				key(code)
				check(
					(
						field.current.pos >= 0
						and field.current.pos < total
						and field.current.rows[field.current.pos] != ""
					),
					"valid grid cell"
				)
	field.fight.fixed = 50
	field.battle_root()
	key(KEY_RIGHT)
	cursor("battle", 0)
	key(KEY_DOWN)
	cursor("battle", 4)
	await dock_check("duel")
	if render:
		check(range(field.current.rows.size()).filter(func(i): return field.MenuInput.grid_enabled(field, field.current, i)) == [0, 4], "duel commands")
	check(field.fight.plans.is_empty() and field.s.spent == 0, "inspection never spends points")


func run():
	render = DisplayServer.get_name() != "headless"
	shots = render and "--shots" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			out_folder = arg.trim_prefix("--output=")
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	AudioServer.set_bus_mute(0, true)
	load_game()
	field.paint = Panels.new()
	field.paint.setup(field)
	field.pixel = "--smooth" not in OS.get_cmdline_user_args()
	if "--hant" in OS.get_cmdline_user_args():
		field.chinese.select("hant")
	ui.change(ui.Mode.FIELD)
	party.reset()
	field.update_walk()
	ui.xuzhou()
	pad_check()
	await team_check()
	await lists_check()
	await arts_check()
	await battle_check()
	app.queue_free()
	await process_frame
	await process_frame
	print("MENU NAVIGATION ", checks, " checks, ", failed, " failures")
	quit(int(failed > 0))
