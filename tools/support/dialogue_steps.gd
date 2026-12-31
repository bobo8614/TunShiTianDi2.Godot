extends RefCounted
## 回归用例依次确认每页，不依赖取消键，也不代答剧情选项。


static func opening(ui, through_audience := false) -> void:
	# 旧流程用例从开始游戏进入，按确认保留当前档位。直接进入序章的用例不多按一次。
	if ui.mode == ui.Mode.MENU and ui.title_screen.difficulty_cursor >= 0:
		ui.touch_key(KEY_ENTER, false)
	var intro = ui.title_screen.opening
	for tick in 4096:
		if ui.mode != ui.Mode.PROLOGUE:
			if through_audience:
				talk(ui)
			return
		if not intro.moving:
			ui.touch_key(KEY_ENTER, false)
		intro.advance(1. / 60.)
	push_error("序章未结束")


static func talk(ui) -> void:
	for step in 256:
		if ui.mode != ui.Mode.TALK:
			return
		if ui.page_delay > 0.:
			ui.advance(ui.page_delay / 60.)
		else:
			ui.touch_key(KEY_ENTER, false)
	push_error("对白未结束")


## 同一帧内检查取消键的各个入口，不让字速或自动翻页影响判断。
static func back_inputs(node, pad) -> void:
	for code in [KEY_X, KEY_K, KEY_ESCAPE]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = true
		node._input(key)
		key.echo = true
		node._input(key)
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_B
	button.pressed = true
	node._input(button)
	if pad.visible:
		for down in [true, false]:
			var finger := InputEventScreenTouch.new()
			finger.index = 3
			finger.position = pad._center(pad._keys[pad.B])
			finger.pressed = down
			node._input(finger)
		pad._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
