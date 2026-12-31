extends "res://tools/check_system.gd"

const CrtLayer = preload("res://game/rendering/crt_layer.gd")
const CRT_ROW = preload("res://game/ui/field_options.gd").Option.CRT
const COMMON_ROWS := [20, 4, 2, 3, 0, 1, 5, 6]


func check_crt(mode: int, label: String):
	var layer = field.crt
	check(layer.mode == mode and layer.visible == (mode != CrtLayer.Mode.OFF), "CRT mode " + label)
	check(field.option(CRT_ROW) == ["CRT 滤镜", label], "CRT label " + label)
	if mode == CrtLayer.Mode.OFF:
		return
	var mat: ShaderMaterial = layer.get_node("Filter").material
	if mode == CrtLayer.Mode.CLASSIC:
		check(mat.shader == preload("res://game/rendering/crt.gdshader"), "original scanlines")
	else:
		check(mat.shader == CrtLayer.PHOSPHOR, "phosphor shader")
		check(mat.get_shader_parameter("tube") == float(mode == CrtLayer.Mode.TV), "tube shape " + label)


func check_legacy_crt():
	var cfg := ConfigFile.new()
	cfg.set_value("ui", "crt", true)
	field.crt.load_preferences(cfg)
	check_crt(CrtLayer.Mode.CLASSIC, "经典扫描线")
	cfg.set_value("ui", "crt", false)
	for bad in [-1, 4, "tv"]:
		cfg.set_value("ui", "crt_mode", bad)
		field.crt.load_preferences(cfg)
		check_crt(CrtLayer.Mode.OFF, "关闭")
	var chinese = field.chinese
	var initial: String = chinese.language
	for lang in [chinese.SIMPLIFIED, chinese.TRADITIONAL]:
		chinese.select(lang)
		for label in CrtLayer.LABELS:
			for letter in chinese.display(label):
				check(chinese.pixel_font().has_char(letter.unicode_at(0)), "CRT glyph " + lang + " " + letter)
	chinese.select(initial)


func check_crt_menu():
	var pos: int = field.current.rows.find(CRT_ROW)
	field.current.pos = pos
	check_crt(CrtLayer.Mode.CLASSIC, "经典扫描线")
	key(KEY_RIGHT)
	check_crt(CrtLayer.Mode.MONITOR, "平面彩监")
	var mat = field.crt.get_node("Filter").material
	await snap("display_monitor")
	choose(pos)
	check_crt(CrtLayer.Mode.TV, "曲面彩电")
	check(field.crt.get_node("Filter").material == mat, "shared monitor and TV material")
	await snap("display_tv")
	key(KEY_RIGHT)
	check_crt(CrtLayer.Mode.OFF, "关闭")
	if shots:
		tap_point(Vector2(666, 234))
		check_crt(CrtLayer.Mode.OFF, "关闭")
	key(KEY_LEFT)
	check_crt(CrtLayer.Mode.TV, "曲面彩电")
	var title: String = app.get_window().title
	for code in [KEY_F6, KEY_EQUAL, KEY_MINUS]:
		key(code)
	check_crt(CrtLayer.Mode.TV, "曲面彩电")
	check(app.get_window().title == title and title == field.chinese.window_title(), "normal window title")


func check_map_captions():
	check(not app.caption_label.visible, "no shortcut overlay while playing")
	key(KEY_TAB)
	check(app.panel.visible and app.caption_label.visible, "map directory opens")
	check("F8" not in app.songs.get_item_text(0), "map music without key hints")
	check(
		app.caption_label.text.begins_with("地图与音频") and "F9" not in app.caption_label.text,
		"directory shows status"
	)
	key(KEY_TAB)
	# 测试时关闭了主循环，手动刷新图层以检查当帧标题。
	key(KEY_F5)
	app.refresh()
	check(app.caption_label.text == app.maps[app.index].code + "  地面", "ground layer name only")
	key(KEY_F5)
	app.refresh()
	check(app.caption_label.text == app.maps[app.index].code + "  前景", "foreground layer name only")
	key(KEY_F5)
	app.refresh()
	check(not app.caption_label.visible and not app.panel.visible, "no overlay on return")


func tap_point(at: Vector2):
	var finger := InputEventScreenTouch.new()
	finger.position = field.get_global_transform() * at
	for down in [true, false]:
		finger.pressed = down
		app._input(finger)


func home_settings():
	ui.home()
	var menu = ui.title_screen
	check(menu.rows.slice(-3) == ["武将图鉴", "游戏设置", "退出游戏"], "collection, settings and exit stay last")
	menu.cursor = menu.rows.find("游戏设置")
	menu.queue_redraw()
	await snap("resume" if app.grid else "title")
	key(KEY_Z)
	check(field.home_load and field.current.rows == ["常用设置", "画面设置", "按键映射", "游戏难度"], "only shared groups")


func run():
	shots = DisplayServer.get_name() != "headless"
	out_folder = "res://build/preferences/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	var scratch := "user://test_prefs_" + str(OS.get_process_id())
	field.prefs = scratch + ".cfg"
	app.bgm.settings_path = scratch + "_audio.cfg"
	check(not field.fast_text, "normal text by default")
	check(field.option(4) == ["文字速度", "正常"], "normal speed in settings")
	await home_settings()
	await snap("groups")
	check(
		not app.grid and not field.crt.visible and app.tilted and app.hdr_enabled, "startup defaults with HDR"
	)
	check_legacy_crt()
	choose(0)
	check(field.current.rows == COMMON_ROWS, "title common settings order")
	key(KEY_UP)
	check(field.current.pos == 7 and field.option(field.current.rows[7])[0] == "按键记忆", "last common option")
	key(KEY_DOWN)
	check(field.current.pos == 0, "wrap to first common option")
	field.current.pos = field.current.rows.find(2)
	key(KEY_LEFT)
	check(app.bgm.music_level == 95 and app.bgm.effects_level == 100, "music alone")
	await snap("common")
	if shots:
		check(field.touch_options.is_empty(), "common settings have no direct touch")
		tap_point(Vector2(666, 367))
		check(app.bgm.effects_level == 100, "tap cannot change volume")
	field.current.pos = field.current.rows.find(3)
	ui.touch_key(KEY_LEFT, false)
	check(app.bgm.effects_level == 95, "sfx via virtual left")
	for id in [0, 1, 4, 5, 6]:
		choose(field.current.rows.find(id))
	key(KEY_X)
	choose(1)
	check(field.current.rows == [10, 19, 7, 8, 9, 23, 11, 17, 18, 21], "title display options")
	var initial_touch: bool = field.virtual_buttons
	await snap("display")
	var shake_index: int = field.current.rows.find(field.Options.Option.HIT_SHAKE)
	check(field.hit_shake and field.option(23) == ["受击画面抖动", "开启"], "screen shake initially on")
	choose(shake_index)
	check(not field.hit_shake and field.option(23)[1] == "关闭", "screen shake off in title settings")
	await snap("shake-off")
	check(field.pixel, "pixel by default")
	choose(field.current.rows.find(10))
	check(not field.pixel, "system font selectable")
	for id in [10, 7, 19, 8, 9, 18]:
		choose(field.current.rows.find(id))
	check(not app.tilted and field.crt.visible and field.pixel, "apply from cold start")
	check(field.virtual_buttons == initial_touch, "display edits preserve touch")
	await snap("pixel")
	await check_crt_menu()
	if field.virtual_buttons:
		key(KEY_F1)
	var style_pos: int = field.current.rows.find(17)
	if shots:
		var left = field.touch_options.filter(func(a): return a[1] == style_pos and a[2] < 0)[0]
		tap_point(left[0].get_center())
	else:
		field.current.pos = style_pos
		key(KEY_LEFT)
	check(
		field.option(17) == ["虚拟摇杆样式", "十字键"] and ui.touch.visible and ui.touch._pad.cross, "switch on title"
	)
	await snap("title_cross")
	key(KEY_X)
	choose(2)
	check(field.current.id == "mapping", "mapping group")
	key(KEY_RIGHT)
	check(field.device == 1, "controller map")
	key(KEY_X)
	key(KEY_X)
	check(ui.mode == ui.Mode.MENU and ui.title_screen.rows[ui.title_screen.cursor] == "游戏设置", "return cursor")
	var menu_path: String = field.prefs
	var audio_path: String = app.bgm.settings_path
	var before := [FileAccess.get_sha256(menu_path), FileAccess.get_sha256(audio_path)]
	choose_new()
	check(
		(
			ui.mode == ui.Mode.PROLOGUE
			and ui.title_screen.pixel
			and field.fast_text
			and app.bgm.orchestral
			and app.sfx.stereo
		),
		"new game inherits preferences"
	)
	check(
		ui.title_screen.opening.revealed == ui.title_screen.opening.body.length(),
		"first page uses current text speed"
	)
	check(
		before == [FileAccess.get_sha256(menu_path), FileAccess.get_sha256(audio_path)],
		"start does not overwrite settings"
	)
	key(KEY_X)
	check(ui.mode == ui.Mode.PROLOGUE, "back preserves the opening")
	var old_settings := ConfigFile.new()
	check(
		old_settings.load(menu_path) == OK and not old_settings.has_section_key("ui", "hdr"),
		"HDR is not stored in settings"
	)
	old_settings.set_value("ui", "hdr", false)
	check(old_settings.save(menu_path) == OK, "prepare legacy HDR setting")
	app.queue_free()
	await process_frame
	await process_frame
	load_game()
	field.prefs = menu_path
	app.bgm.settings_path = audio_path
	field.load_prefs()
	ui.refresh_touch()
	app.bgm.load_settings()
	check(field.fast and field.fast_text and not field.remember, "saved common")
	check(not field.hit_shake, "shake preference survives restart")
	check(
		(
			field.swap_touch_ab
			and field.virtual_buttons
			and field.pixel
			and field.crt.visible
			and not app.tilted
		),
		"saved display"
	)
	check_crt(CrtLayer.Mode.TV, "曲面彩电")
	check(ui.touch.visible and ui.touch._pad.cross and ui.touch.swapped, "saved cross and A/B together")
	check(
		app.hdr_enabled and not app.paper.dof and not app.paper.outlined,
		"ignore legacy HDR off and keep other preferences"
	)
	check(
		app.bgm.music_level == 95 and app.bgm.effects_level == 95 and app.bgm.orchestral and app.sfx.stereo,
		"saved audio"
	)
	key(KEY_ENTER)
	key(KEY_ENTER)
	check(ui.title_screen.difficulty_cursor == 0, "saved preferences select default difficulty")
	key(KEY_ENTER)
	check(
		(
			ui.mode == ui.Mode.PROLOGUE
			and ui.title_screen.pixel
			and field.fast_text
			and app.bgm.orchestral
			and app.sfx.stereo
		),
		"cold start uses saved preferences"
	)
	key(KEY_X)
	check(ui.mode == ui.Mode.PROLOGUE, "back cannot skip opening")
	preload("res://tools/support/dialogue_steps.gd").opening(ui)
	check(
		(
			ui.mode == ui.Mode.TALK
			and ui.portrait.accessibility_name == "皇帝"
			and ui.words.visible_characters == ui.words.text.length()
		),
		"instant audience after reading"
	)
	preload("res://tools/support/dialogue_steps.gd").talk(ui)
	party.reset()
	ui.xuzhou()
	app.refresh()
	check(not app.paper.visible and app.landscape.visible, "flat map")
	await snap("flat")
	var pos: Vector2 = app.pos
	await home_settings()
	choose(1)
	for id in [10, 7, 8, 9]:
		choose(field.current.rows.find(id))
	key(KEY_X)
	key(KEY_X)
	key(KEY_X)
	check(ui.mode == ui.Mode.FIELD and app.pos == pos and app.paper.visible, "resume with low perspective")
	await snap("map_crt")
	key(KEY_X)
	choose(7)
	check(field.current.rows == ["常用设置", "画面设置", "游戏辅助", "按键映射", "游戏难度", "返回标题界面"], "field settings groups")
	await snap("field_groups")
	if shots:
		check(field.touch_options.is_empty(), "no direct group selection")
	choose(0)
	check(field.current.rows == COMMON_ROWS, "field common settings match title")
	await snap("field_common")
	key(KEY_X)
	choose(1)
	check(
		(
			field.current.rows == [10, 19, 7, 8, 9, 23, 11, 17, 18, 21]
			and field.crt.visible
			and app.tilted
			and app.hdr_enabled
		),
		"field shares title changes"
	)
	check(field.option(17)[1] == "十字键" and ui.touch._pad.cross, "field inherits title style")
	field.current.pos = shake_index
	key(KEY_RIGHT)
	check(field.hit_shake, "battle screen shake on in field settings")
	await snap("shake-on")
	await snap("field_options")
	if shots:
		check(field.touch_options.size() == 5, "three virtual control rows and two left arrows")
		for area in field.touch_options:
			check(field.current.rows[area[1]] in [17, 18, 21], "only virtual control options")
		var swap: bool = field.swap_touch_ab
		var swap_row: Rect2 = field.touch_options.filter(func(a): return a[1] == style_pos + 1 and a[2] > 0)[0][0]
		tap_point(swap_row.get_center())
		check(field.swap_touch_ab != swap, "swap by touch")
		tap_point(swap_row.get_center())
		check(field.swap_touch_ab == swap, "swap back")
		var style_row: Rect2 = field.touch_options.filter(func(a): return a[1] == style_pos and a[2] > 0)[0][0]
		tap_point(style_row.get_center() + Vector2.RIGHT * 128.)
	else:
		choose(style_pos)
	check(field.option(17)[1] == "隐藏" and not ui.touch.visible, "hide from field")
	choose(field.current.rows.find(CRT_ROW))
	check(not field.crt.visible, "disable CRT from field")
	for i in 3:
		key(KEY_X)
	await snap("map")
	check_map_captions()
	key(KEY_F10)
	check(not app.hdr_enabled, "temporary HDR toggle")
	field.save_prefs()
	var saved := ConfigFile.new()
	check(
		saved.load(menu_path) == OK and not saved.has_section_key("ui", "hdr"),
		"temporary HDR toggle does not persist"
	)
	key(KEY_F10)
	check(app.hdr_enabled, "restore HDR")
	await home_settings()
	choose(1)
	check_crt(CrtLayer.Mode.OFF, "关闭")
	check(field.option(17)[1] == "隐藏" and not ui.touch.visible, "title inherits hide")
	choose(field.current.rows.find(CRT_ROW))
	for i in 3:
		key(KEY_X)
	field.begin_combat(0)
	await snap("battle")
	for path in [menu_path, audio_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	app.queue_free()
	await process_frame
	print("PREFERENCES ", checks, " checks, ", failed, " failures")
	quit(1 if failed else 0)


func choose_new():
	ui.title_screen.cursor = 0
	key(KEY_Z)
	check(ui.title_screen.difficulty_cursor == 0, "choose difficulty before new game")
	key(KEY_Z)
