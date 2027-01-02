extends "res://tools/check_system.gd"
## 同帧连按、连点和交易边界。窗口模式下传 -- --shots --output=目录 可留图。
const PILL := 84
const PRICE := 50


func open_shop(gold := 5000, shop := 0x4e):
	if not field.pages.is_empty():
		field.close()
	party.reset()
	field.s.gold = gold
	party.bag(1).clear()
	field.service({"lines": [shop]})
	if shop == 0x4e:
		check(field.current.extra.goods[0] == PILL and party.item(PILL).price == PRICE, "first offer")


func amount(rows: Array, item: int) -> int:
	var count := 0
	for row in rows:
		if row[0] == item:
			count += row[1]
	return count


func button(code: JoyButton):
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = down
		app._input(event)


# 同一个柜台只切换光标和问话。选人、确认和返回时，商品及队伍面板应保持原位。
func purchase_layout():
	var steps := [
		[KEY_Z, "members"], [KEY_X, "offers"],
		[KEY_Z, "members"], [KEY_Z, "confirm"], [KEY_X, "members"], [KEY_X, "offers"]
	]
	for shop in [0x49, 0x4e]:
		open_shop(5000, shop)
		var view := Vector2(1280, 960)
		var width: float = field.paint.page_width(field, view)
		check(width == 1120., "keep 4:3 offer size")
		var rendered := DisplayServer.get_name() != "headless"
		var original := Transform2D.IDENTITY
		if rendered:
			await RenderingServer.frame_post_draw
			original = field.get_global_transform_with_canvas()
		for step in steps:
			key(step[0])
			var label := "%s %s" % [field.pages[0].title, step[1]]
			check(field.current.id == step[1], "purchase step " + label)
			check(field.paint.page_width(field, view) == width, "4:3 counter width " + label)
			if rendered:
				await RenderingServer.frame_post_draw
				check(field.get_global_transform_with_canvas().is_equal_approx(original), "steady counter " + label)
		check(field.s.gold == 5000, "back without paying")


func rapid_keys():
	open_shop()
	for i in 7:
		key(KEY_Z)
		var n := maxi(0, i - 1)
		check(field.s.gold == 5000 - PRICE * n and amount(party.bag(1), PILL) == n, "press %d" % (i + 1))
	check(field.current.pos == 0 and field.current.rows == ["再买一件", "返回"], "repeat ready")
	check(field.pages.size() == 3 and field.current.extra.bought == 5, "one prompt")
	await snap("repeat")
	var held := InputEventKey.new()
	held.pressed = true
	held.keycode = KEY_Z
	held.echo = true
	for i in 20:
		app._input(held)
	check(field.s.gold == 4750, "holding confirm does not spend")
	key(KEY_ENTER)
	key(KEY_SPACE)
	button(JOY_BUTTON_A)
	check(field.s.gold == 4600 and amount(party.bag(1), PILL) == 8, "enter, space and gamepad")
	button(JOY_BUTTON_B)
	check(field.current.id == "offers" and field.current.pos == 0, "one back to offers")
	key(KEY_Z)
	choose(1)
	var before: Dictionary = field.s.duplicate(true)
	key(KEY_DOWN)
	key(KEY_Z)
	check(
		field.current.id == "members" and field.current.pos == 1 and field.s == before, "cancel without cost"
	)
	key(KEY_Z)
	key(KEY_Z)
	key(KEY_Z)
	key(KEY_X)
	key(KEY_Z)
	check(field.current.id == "members" and field.current.pos == 1, "remember receiver")
	check(amount(party.bag(2), PILL) == amount(before.members["2"].bag, PILL) + 2, "same receiver")


func limits():
	open_shop(PRICE * 2 + 1)
	for i in 4:
		key(KEY_Z)
	check(field.info.contains("再买还差 49 金"), "reason for stopping")
	for i in 8:
		key(KEY_Z)
	check(field.s.gold == 1 and amount(party.bag(1), PILL) == 2, "stop before overspending")
	check(field.current.id == "offers" and field.info.contains("金钱不足"), "insufficient gold")
	open_shop()
	var bag: Array = party.bag(1)
	bag.append([PILL, 8, false])
	while party.used_slots(1) < party.LIMIT:
		bag.append([85, 9, false])
	var stored := amount(field.s.armory, PILL)
	for i in 3:
		key(KEY_Z)
	check(
		bag[0][1] == 9 and field.current.id == "offers" and field.info.contains("随身已满"),
		"last space ends repeat"
	)
	check(field.s.gold == 4950 and amount(field.s.armory, PILL) == stored, "no silent redirection")
	key(KEY_Z)
	key(KEY_Z)
	check(field.current.title.contains("随身已满") and field.current.title.contains("辎重"), "warn before stock")
	key(KEY_X)
	check(field.s.gold == 4950 and field.current.id == "members", "can decline stock")
	choose(field.current.rows.find("辎重"))
	for i in 15:
		key(KEY_Z)
	check(amount(field.s.armory, PILL) == stored + 15 and field.s.gold == 4200, "repeat into stock")
	check(field.pages.size() == 3 and bag[0][1] == 9, "stock repeat stays flat")
	await snap("stock")
	choose(1)
	check(field.current.id == "offers" and field.s.gold == 4200, "return button")


func equipment():
	open_shop(5000, 0x49)
	party.equip_stock(1, 8)
	check(party.worn(1, 0) == 8, "start with short sword")
	field.pages[0].extra.goods = party.db.shops[2]
	field.market_tab(1)
	field.market_tab(0)
	var stock: Array = field.s.armory.duplicate(true)
	var price: int = party.item(9).price
	key(KEY_Z)
	key(KEY_Z)
	check(field.current.rows == ["是", "否"] and field.current.pos == 0, "immediately confirm wearing")
	button(JOY_BUTTON_B)
	check(field.current.id == "members" and field.s.gold == 5000, "cancel before paying")
	button(JOY_BUTTON_A)
	button(JOY_BUTTON_A)
	check(field.current.id == "offers" and party.worn(1, 0) == 9, "equip once")
	check(field.s.gold == 5000 - price and amount(party.bag(1), 8) == 1, "replace once")
	for i in 2:
		key(KEY_Z)
		key(KEY_Z)
		check(field.current.pos == 0, "yes resets on next purchase")
		choose(1)
		check(field.current.id == "offers", "no returns to offers")
	check(amount(party.bag(1), 9) == 2 and field.s.gold == 5000 - 3 * price, "buy spares separately")
	check(field.s.armory == stock, "no stock movement")
	key(KEY_RIGHT)
	key(KEY_Z)
	key(KEY_Z)
	check(field.current.rows == ["取消", "卖出"] and field.current.pos == 0, "sale defaults to cancel")
	key(KEY_Z)
	check(field.current.id == "bag" and field.s.gold == 5000 - 3 * price, "cancel sale")


func sale_quantity():
	open_shop()
	var bag: Array = party.bag(1)
	bag.assign([[PILL, 9, false], [PILL, 4, false]])
	key(KEY_RIGHT)
	choose(0)
	choose(0)
	var unit: int = party.sale_price(PILL)
	check(unit == 37 and field.current.pos == 0, "round each unit and start on cancel")
	ui.touch_key(KEY_LEFT, false)
	check(field.current.title.contains("×9，获得 333 金") and field.current.pos == 0, "quick maximum")
	button(JOY_BUTTON_DPAD_RIGHT)
	check(field.current.title.contains("×1，获得 37 金"), "wrap to one")
	key(KEY_RIGHT)
	key(KEY_X)
	check(field.current.id == "bag" and field.s.gold == 5000 and bag[0][1] == 9, "back cancels quantity")
	key(KEY_Z)
	key(KEY_RIGHT)
	key(KEY_RIGHT)
	key(KEY_DOWN)
	check(field.current.title.contains("×3，获得 111 金") and field.visible_letters() < 0, "live total")
	await snap("sell_three")
	key(KEY_Z)
	check(bag == [[PILL, 6, false], [PILL, 4, false]] and field.s.gold == 5111, "only selected stack")
	check(field.current.id == "bag" and field.current.pos == 0, "keep sale cursor")

	open_shop(5000, 0x49)
	field.s.armory.assign([[9, 42, false], [8, 1, false]])
	key(KEY_RIGHT)
	choose(field.current.rows.find("辎重"))
	choose(1)
	var held := InputEventKey.new()
	held.pressed = true
	held.keycode = KEY_RIGHT
	held.echo = true
	app._input(held)
	check(field.current.extra.sale.count == 1, "no repeat carried from opening the sale")
	key(KEY_RIGHT)
	for i in 8:
		app._input(held)
	check(field.current.extra.sale.count > 10, "accelerate held direction")
	for i in 8:
		app._input(held)
	check(field.current.extra.sale.count == 42, "hold stops at maximum")
	await snap("sell_stock")
	key(KEY_DOWN)
	key(KEY_Z)
	check(field.s.armory == [[8, 1, false]], "remove all from sorted stock")
	check(field.s.gold == 5000 + 42 * party.sale_price(9), "weapon shop proceeds")

	open_shop(party.GOLD_MAX - unit * 2 - 1)
	party.bag(1).append([PILL, 5, false])
	var before: Dictionary = field.s.duplicate(true)
	for count in [-1, 0, 3, 6]:
		party.sell(1, 0, false, count)
		check(field.s == before, "invalid sale quantity %d" % count)
	key(KEY_RIGHT)
	choose(0)
	choose(0)
	key(KEY_LEFT)
	check(field.current.extra.sale.count == 2, "limit to fully paid units")
	await snap("sell_limit")
	choose(1)
	check(field.s.gold == party.GOLD_MAX - 1 and party.bag(1)[0][1] == 3, "no excess items consumed")
	key(KEY_Z)
	key(KEY_LEFT)
	check(field.current.pos == 0 and field.current.title.contains("×1，获得 1 金"), "last coin")
	await snap("sell_last_coin")
	choose(1)
	key(KEY_Z)
	check(field.info == "金钱已满" and party.bag(1)[0][1] == 2, "stop at gold cap")


func tap_point(at: Vector2, double := false):
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = at

		event.pressed = down
		event.double_tap = double and down
		app._input(event)


func rapid_taps():
	open_shop()
	var pad = ui.touch
	field.virtual_buttons = true
	ui.refresh_touch()
	var buy: Vector2 = pad._center(pad._keys[pad.A])
	for i in 2:
		tap_point(buy)
	await snap("confirm")
	await RenderingServer.frame_post_draw
	check(field.current.rows == ["是", "否"] and field.current.pos == 0, "buy confirmation")
	for i in 10:
		tap_point(buy, i % 2 == 1)
		check(field.s.gold == 5000 - PRICE * (i + 1), "one charge per A press %d" % i)
	await RenderingServer.frame_post_draw
	check(party.bag(1) == [[PILL, 9, false], [PILL, 1, false]], "cross stack boundary")
	tap_point(pad._center(pad._keys[pad.B]))
	check(field.current.id == "offers" and field.s.gold == 4500, "exit without buying")


func virtual_buttons():
	field.virtual_buttons = true
	ui.refresh_touch()
	open_shop()
	await process_frame
	var pad = ui.touch
	for i in [4, 4, 4, 4, 4, 5]:
		for down in [true, false]:
			var event := InputEventScreenTouch.new()
			event.pressed = down
			event.position = pad._center(pad._keys[i])
			app._input(event)
	check(field.current.id == "offers" and field.s.gold == 4850, "five taps A then B")
	check(amount(party.bag(1), PILL) == 3 and pad._fingers.is_empty(), "no extra touch")
	if DisplayServer.get_name() == "headless":
		return
	key(KEY_Z)
	key(KEY_Z)
	await RenderingServer.frame_post_draw
	var buy: Vector2 = pad._center(pad._keys[pad.A])
	for i in 5:
		for down in [true, false]:
			var event := InputEventScreenTouch.new()
			event.position = buy
			event.pressed = down
			Input.parse_input_event(event)
			Input.flush_buffered_events()
		check(field.s.gold == 4850 - PRICE * (i + 1), "one charge per screen tap %d" % i)
	await process_frame
	check(amount(party.bag(1), PILL) == 8 and field.s.gold == 4600, "no duplicate finger event")


func run():
	shots = DisplayServer.get_name() != "headless" and "--shots" in OS.get_cmdline_user_args()
	out_folder = "res://build/shop_repeat/"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			out_folder = arg.trim_prefix("--output=")
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	field.virtual_buttons = false
	field.pixel = true
	field.chinese.select("hans")
	await purchase_layout()
	await rapid_keys()
	await limits()
	equipment()
	await sale_quantity()
	if DisplayServer.get_name() != "headless":
		await rapid_taps()
	await virtual_buttons()
	print("SHOP REPEAT ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(failed > 0))
