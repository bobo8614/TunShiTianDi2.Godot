extends SceneTree
## 真正的启动页切换到主场景，连续发触屏 A 和键盘重复事件。需图形窗口和 --touch-controls。
var checks := 0
var failures := 0


func _initialize():
	run.call_deferred()


func check(value: bool, message: String):
	checks += 1
	if not value:
		failures += 1
		if failures <= 5:
			printerr("FAIL ", message)


func touch_a(node, pad, down: bool):
	var event := InputEventScreenTouch.new()
	event.index = 2
	event.position = pad._center(pad._keys[pad.A])
	event.pressed = down
	node._input(event)


func tap(node, pad):
	touch_a(node, pad, true)
	touch_a(node, pad, false)


func echo_a(node):
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_Z
	event.echo = true
	node._input(event)


func run():
	if DisplayServer.get_name() == "headless" or "--touch-controls" not in OS.get_cmdline_user_args():
		printerr("Run with a window and -- --touch-controls")
		quit(1)
		return
	AudioServer.set_bus_mute(0, true)
	var boot = load("res://game/launcher/start.tscn").instantiate()
	root.add_child(boot)
	current_scene = boot
	while not boot.touch:
		await RenderingServer.frame_post_draw
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = Vector2(root.size) * .5
		event.pressed = down
		boot._input(event)
	check(boot.phase == boot.Phase.INTRO, "background touch cannot skip the startup screen")
	tap(boot, boot.touch)
	await RenderingServer.frame_post_draw
	tap(boot, boot.touch)
	check(boot.difficulty_cursor == 0 and not boot.opening, "difficulty before prologue")
	touch_a(boot, boot.touch, true)
	await RenderingServer.frame_post_draw
	if not boot.opening:
		printerr("FAIL touch A did not start prologue")
		quit(1)
		return
	var opening = boot.opening
	var shown_before: int = opening.revealed
	preload("res://tools/support/dialogue_steps.gd").back_inputs(boot, boot.touch)
	check(
		boot.phase == boot.Phase.PROLOGUE and opening.row == 0 and opening.revealed == shown_before,
		"B leaves startup narration untouched"
	)
	check(boot.touch.held(4), "launcher A held")
	var focus_loss := "--focus-loss" in OS.get_cmdline_user_args()
	if focus_loss:
		boot.touch._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		check(not boot.touch.held(4), "blur cancels the held finger")
	var previous_row: int = opening.row
	var start := Time.get_ticks_msec()
	while current_scene == boot and Time.get_ticks_msec() - start < 45000:
		echo_a(boot)
		await RenderingServer.frame_post_draw
		check(opening.row <= previous_row + 1, "no bulk skips during handoff")
		previous_row = opening.row
	if current_scene == boot:
		printerr("FAIL startup timed out")
		quit(1)
		return
	var game = current_scene
	game.set_process(false)
	var ui = game.front
	var total: int = opening.schedule.pages.size()
	check(is_same(opening, ui.title_screen.opening), "same prologue after handoff")
	shown_before = opening.revealed
	preload("res://tools/support/dialogue_steps.gd").back_inputs(game, ui.touch)
	check(
		ui.mode == ui.Mode.PROLOGUE and opening.row == previous_row and opening.revealed == shown_before,
		"B leaves narration untouched after handoff"
	)
	check(ui.touch.held(4) == (not focus_loss), "carry only a live finger after handoff")
	if focus_loss:
		for j in 180:
			ui.advance(1. / 60.)
		check(opening.row == previous_row and not opening.hold.active, "blur prevents automatic pages")
		touch_a(game, ui.touch, true)
	for tick in 480:
		echo_a(game)
		ui.advance(1. / 60.)
		if not opening.moving and opening.row > previous_row:
			check(opening.revealed == opening.body.length(), "next page instantly complete")
			break
	check(opening.row > previous_row and not opening.moving, "automatic next page")
	touch_a(game, ui.touch, false)
	previous_row = opening.row
	for j in 180:
		echo_a(game)
		ui.advance(1. / 60.)
		check(opening.row == previous_row and ui.mode == ui.Mode.PROLOGUE, "release stops paging")
	ui.title_screen.start_game()
	var shown := {}
	var presses := 0
	var ticks := 0
	while ui.mode == ui.Mode.PROLOGUE and ticks < 3600:
		var row: int = opening.row
		if row < total and not opening.moving and opening.revealed >= opening.body.length():
			shown[row] = true
		if ticks % 6 == 0:
			var moving: bool = opening.moving
			var before: float = opening.ticks
			for burst in 3:
				tap(game, ui.touch)
				presses += 1
			check(not moving or (row == opening.row and opening.ticks == before), "A changed animation")
			check(opening.row == row or (opening.row == row + 1 and shown.has(row)), "skipped unread page")
		echo_a(game)
		game._process(1. / 60.)
		ticks += 1
		await RenderingServer.frame_post_draw
	check(shown.size() == total, "every page fully visible")
	preload("res://tools/support/dialogue_steps.gd").back_inputs(game, ui.touch)
	check(
		ui.mode == ui.Mode.TALK and ui.page == 0 and ui.portrait.accessibility_name == "皇帝",
		"first hall dialogue"
	)
	check(game.maps[game.index].code == "0D", "Xuzhou")
	print(
		"BOOT INPUT ",
		shown.size(),
		"/",
		total,
		" pages ",
		presses,
		" taps ",
		ticks,
		" ticks ",
		checks,
		" checks ",
		failures,
		" failures"
	)
	game.queue_free()
	await process_frame
	await process_frame
	quit(int(failures != 0))
