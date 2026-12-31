extends SceneTree
## 从标题待机、直接开场到徐州大殿。--shots --output=目录 可另核对每帧卡带原画。
var output := "res://build/prologue/preview"
var screen
var checks := 0
var app
var ui
var art
var errors := 0
var shots := false
var opening_border := PackedByteArray()
var opening_hash := HashingContext.new()
var captured := {}
const FULL_ART_HASH := "e481f38b4b99c7ed5865d00972698f40d9eadaad9030de7665a682b6d7409929"


func _initialize():
	call_deferred("run")


func check(ok: bool, reason: String):
	checks += 1
	if not ok:
		errors += 1
		printerr("FAIL ", reason)


func key(code: Key, shift := false):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.shift_pressed = shift
	app._input(event)


func tap_point(at: Vector2):
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = true
	app._input(event)


# 取自旧图集第 4 至 39 幅的剑尖坐标，含原速折返、越位和回弹。
const SWORD_X := [
	236,
	220,
	204,
	188,
	172,
	156,
	140,
	124,
	108,
	92,
	76,
	60,
	44,
	28,
	12,
	-4,
	-20,
	-36,
	-52,
	-68,
	-84,
	-100,
	-116,
	-132,
	-148,
	-164,
	-140,
	-116,
	-92,
	-68,
	-44,
	-20,
	4,
	28,
	52,
	28
]
var blade: Image
var lettering: Image
var landed: Image


func logo_rect() -> Rect2i:
	return Rect2i(Vector2i(art.global_position), Vector2i(Vector2(256, 72) * art.scale))


func compare_flight(frame: Image, index: int, touch := false):
	var expected: Image = lettering.duplicate()
	var tip := Vector2i(art.to_global(Vector2(SWORD_X[index], 49)))
	expected.blit_rect(blade, Rect2i(Vector2i.ZERO, blade.get_size()), tip)
	# 包含原 FC 标题区域之外的整条剑身。只有窗口边界允许截断。
	var rect := Rect2i(0, logo_rect().position.y, frame.get_width(), logo_rect().size.y)
	if touch:
		check(frame.get_region(rect).get_data() == expected.get_region(rect).get_data(), "touch above sword")
	else:
		check(frame.get_data() == expected.get_data(), "uncropped flight " + str(index))


func source_check():
	var rgba: PackedByteArray = preload("res://assets/title/logo.png").get_data()
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(rgba)
	check(
		hash.finish().hex_encode() == "94553f025be8a9709e3ea2076e3f9b73fa8be0233bda895b1725b688bcfe064f",
		"one FC sword, subtitle and ink masks"
	)
	var touch: bool = ui.touch.visible
	if shots:
		ui.touch.hide()
		blade = Image.create_from_data(art.SHEET.x, art.SHEET.y, false, Image.FORMAT_RGBA8, rgba).get_region(
			Rect2i(art.SWORD)
		)
		blade.convert(Image.FORMAT_RGB8)
		blade.resize(roundi(204 * art.scale.x), roundi(17 * art.scale.y), Image.INTERPOLATE_NEAREST)
		hash.start(HashingContext.HASH_SHA256)
	for tick in art.MENU_TICK:
		check(ui.mode == ui.Mode.TITLE and art.visible and art.ticks == tick, "title tick " + str(tick))
		if tick == 77:
			check(app.sfx.players[0].stream == null, "before sword")
		if tick == 78:
			check(app.sfx.players[0].stream == app.sfx.original[0x3c - 0x1a], "sword cue")
		if tick == art.SWORD_TICK:
			check(not app.bgm.playing, "before menu music")
		var index: int = tick - art.DRAW_TICK
		if index >= 0 and tick < art.SWORD_TICK:
			check(art.sword_x(tick) == SWORD_X[index], "original sword position " + str(index))
		if shots and tick in [5, 15, 25]:
			await RenderingServer.frame_post_draw
			var mid := Vector2i(art.to_global(Vector2(189.5, 1.5)))
			var green := root.get_texture().get_image().get_pixelv(mid).g8
			check(absi(green - [20, 77, 170][tick / 10]) <= 1, "smooth title fade " + str(tick))
		if shots and (tick in [0, 10, 20, 30] or index >= 0):
			await RenderingServer.frame_post_draw
			var frame: Image = root.get_texture().get_image()
			frame.convert(Image.FORMAT_RGB8)
			if tick == 30:
				lettering = frame
			if tick == art.SWORD_TICK:
				landed = frame.get_region(logo_rect())
			elif index >= 0:
				compare_flight(frame, index)
			# 仅在对照原卡哈希时还原 FC 两侧的遮挡。运行时不使用此裁切。
			var fc := frame.get_region(logo_rect())
			fc.resize(256, 72, Image.INTERPOLATE_NEAREST)
			for x in [0, 248]:
				fc.fill_rect(Rect2i(x, 0, 8, 72), Color.BLACK)
			hash.update(fc.get_data())
		ui.advance(1. / 60.)
	if shots:
		check(
			hash.finish().hex_encode() == "9e9e413c91e9787e44f58627439eebb66756ad40ec36a7290bebf6b285fad4c9",
			"all 41 original FC images"
		)
		ui.touch.visible = touch
	check(
		ui.mode == ui.Mode.MENU and not art.visible and screen.cursor == 0, "menu immediately after landing"
	)
	check(app.bgm.current_track == 0 and app.bgm.titles[0] == "武将介绍" and app.bgm.playing, "menu music")
	print("Opening ", art.MENU_TICK, " ticks, one sword, ", rgba.size(), " RGBA bytes")


func pad(code: JoyButton):
	var event := InputEventJoypadButton.new()
	event.button_index = code
	event.pressed = true
	app._input(event)


func snap(file: String):
	if not shots:
		return
	for i in 3:
		await RenderingServer.frame_post_draw
	var frame: Image = root.get_texture().get_image()
	if not file.is_empty():
		check(frame.save_png(output.path_join(file + ".png")) == OK, file)
	frame.convert(Image.FORMAT_RGB8)
	if ui.mode == ui.Mode.TITLE:
		var index: int = floori(art.ticks) - art.DRAW_TICK
		if ui.touch.visible:
			compare_flight(frame, index, true)
			ui.touch.hide()
			for i in 2:
				await RenderingServer.frame_post_draw
			frame = root.get_texture().get_image()
			ui.touch.show()
			frame.convert(Image.FORMAT_RGB8)
		compare_flight(frame, index)
	if ui.mode == ui.Mode.MENU:
		check(
			frame.get_region(logo_rect()).get_data() == landed.get_data(),
			"exact logo after landing or skip " + file
		)
	if file == "fade":
		var shadow := Vector2i(art.to_global(Vector2(77.5, 53.5)))
		check(frame.get_pixelv(shadow) == Color.BLACK, "no blade through caption when fading")
		var steel := Vector2i(art.to_global(Vector2(60.5, 55.5)))
		check(abs(frame.get_pixelv(steel).r8 - 124) <= 1, "blade fades to half brightness")
	if ui.mode == ui.Mode.PROLOGUE:
		var transform: Transform2D = screen.get_global_transform()
		var bounds: Rect2 = ui.box.text_rect()
		var border := Rect2i(
			Vector2i(transform * bounds.position),
			Vector2i(transform.get_scale() * Vector2(bounds.size.x, 18))
		)
		var pixels := frame.get_region(border).get_data()
		if opening_border.is_empty():
			check(pixels.count(0) < pixels.size(), "visible first page frame")
			opening_border = pixels
		check(pixels == opening_border, "continuous frame on page " + str(screen.opening.row))
	if ui.mode == ui.Mode.PROLOGUE and screen.opening.image >= 0:
		var index: int = screen.opening.image
		var source := picture_at(screen.opening.texture.get_image(), index)
		var scale: int = roundi(4 * ui.screen.scale.x)
		source.convert(Image.FORMAT_RGB8)
		source.resize(128 * scale, 80 * scale, Image.INTERPOLATE_NEAREST)
		var actual := frame.get_region(
			Rect2i(Vector2i(screen.get_global_transform() * (Vector2(384, 68))), source.get_size())
		)
		check(actual.get_data() == source.get_data(), "pixel-exact art " + str(index))
		if not captured.has(index):
			actual.resize(128, 80, Image.INTERPOLATE_NEAREST)
			opening_hash.update(actual.get_data())
			captured[index] = true


# 仅供校验的 CPU 参照，逐色号核对实际着色器，并对照旧真彩 20 幅画面的总摘要。
func picture_at(sheet: Image, index: int) -> Image:
	var group := index / 4
	var level := absi([3, 7, 8, 15, 16][group] - index)
	var gain: float = [1., .77, .4, .16][level]
	var pic := Image.create_empty(128, 80, false, Image.FORMAT_RGB8)
	for y in 80:
		for x in 128:
			var c := sheet.get_pixel(x, group * 80 + y)
			if c.a8 & (1 << level):
				pic.set_pixel(x, y, Color8(roundi(c.r8 * gain), roundi(c.g8 * gain), roundi(c.b8 * gain)))
	return pic


func check_intro_palette(movie):
	# 同时从运行中的真彩图和武将头像取样，避免两处配色各自漂移。
	var sheet := Image.create_empty(128, 1600, false, Image.FORMAT_RGB8)
	var poses: Image = movie.texture.get_image()
	for n in 20:
		sheet.blit_rect(picture_at(poses, n), Rect2i(0, 0, 128, 80), Vector2i(0, n * 80))
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(sheet.get_data())
	check(hash.finish().hex_encode() == FULL_ART_HASH, "all original true color pixels")
	# 每幅开场画和挥击帧在不同高度都应是纯白底。
	for frame in [3, 7, 8, 15, 16]:
		var bottom := (
			Vector2i(0, 12) if frame == 3 else (Vector2i(127, 79) if frame in [7, 8] else Vector2i(0, 38))
		)
		for p in [Vector2i.ZERO, bottom]:
			check(
				sheet.get_pixel(p.x, frame * 80 + p.y) == Color.WHITE,
				"white background " + str(frame) + " " + str(p)
			)
	for sample in [
		[3, 74, 6, 1, 42, 2, "刘备盔缨"],
		[3, 58, 29, 1, 46, 10, "刘备额饰暗金"],
		[3, 48, 52, 1, 24, 18, "刘备左护颈金边"],
		[3, 78, 52, 1, 24, 18, "刘备右护颈金边"],
		[3, 16, 15, 2, 24, 14, "关羽头巾"],
		[3, 122, 18, 3, 56, 18, "张飞头带暗红"],
		[3, 121, 71, 3, 40, 80, "张飞衣领"],
		[3, 124, 44, 3, 0, 86, "张飞面部"],
		[7, 78, 10, 2, 24, 14, "挥刀头巾"],
		[7, 92, 44, 2, 8, 88, "挥刀手臂"],
		[7, 56, 8, 2, 24, 14, "关羽巾结"],
		[7, 72, 14, 2, 8, 88, "关羽额头"],
		[15, 110, 44, 67, 10, 28, "交战盔沿"],
		[15, 115, 3, 67, 0, 90, "交战红缨"]
	]:
		var face: Image = ui.field.army.face(sample[3]).get_image()
		check(
			sheet.get_pixel(sample[1], sample[0] * 80 + sample[2]) == face.get_pixel(sample[4], sample[5]),
			sample[6]
		)
	for x in [46, 75]:
		var y := 62 if x == 46 else 58
		check(sheet.get_pixel(x, 3 * 80 + y) == Color("e92b24"), "刘备红甲 " + str(x))
	for x in [46, 80]:
		check(sheet.get_pixel(x, 3 * 80 + 52) == Color("e92b24"), "刘备护颈红面 " + str(x))
	for x in [50, 73]:
		check(sheet.get_pixel(x, 3 * 80 + 52) == Color.BLACK, "刘备护颈内轮廓 " + str(x))
	check(sheet.get_pixel(29, 15 * 80 + 3) == Color("ffbd13"), "董卓金冠")
	for p: Vector2i in [Vector2i(2, 3 * 80 + 77), Vector2i(67, 7 * 80 + 44)]:
		check(sheet.get_pixelv(p) == Color("2677eb"), "关羽蓝衣 " + str(p))
	for x in [53, 62, 68]:
		var y := 59 if x == 68 else 60
		check(sheet.get_pixel(x, 3 * 80 + y) == Color.WHITE, "刘备白色领结 " + str(x))
	for n in [15, 16]:
		for p: Vector2i in [Vector2i(55, 17), Vector2i(16, 47)]:
			var fur := sheet.get_pixel(p.x, n * 80 + p.y)
			check(fur.r8 > fur.g8 and fur.g8 > fur.b8, "董卓虎皮披肩 " + str(p))
	check(sheet.get_pixel(1, 3 * 80 + 60).b8 > sheet.get_pixel(1, 3 * 80 + 60).r8, "关羽结义蓝衣亮边")
	for n in [7, 8]:
		for p: Vector2i in [Vector2i(88, 4), Vector2i(65, 34), Vector2i(90, 33), Vector2i(64, 56)]:
			var robe := sheet.get_pixel(p.x, n * 80 + p.y)
			check(robe.b8 > robe.g8 and robe.g8 > robe.r8, "关羽肩头和衣褶 " + str(p))
		check(sheet.get_pixel(81, n * 80 + 61) == Color("ed9a01"), "关羽腰绳保留金色")
	for p: Vector2i in [Vector2i(52, 2), Vector2i(40, 37), Vector2i(90, 75)]:
		var steel := sheet.get_pixel(p.x, 7 * 80 + p.y)
		check(steel.r8 >= steel.b8 and abs(steel.r8 - steel.b8) < 12, "刀身银灰 " + str(p))
	check(sheet.get_pixel(62, 7 * 80 + 16) == sheet.get_pixel(56, 7 * 80 + 9), "关羽头巾下沿")


func test_intro():
	var movie = screen.opening
	check(movie.texture.get_size() == Vector2(128, 400), "only five true-color poses")
	if shots:
		opening_hash.start(HashingContext.HASH_SHA256)
	check_intro_palette(movie)
	var seen := {}
	var pages := 0
	var ticks := 0
	var typing := 0
	var type_frames := 0
	var expected_sounds := 0
	var confirms := 0
	var pictures := []
	var last := -1
	var mult: int = app.sfx.VOICES
	# 不快进实际出字，每帧读取贴图编号和已发出的声音指令。
	while ui.mode == ui.Mode.PROLOGUE and ticks < 5400:
		var prior: int = app.sfx._turn
		ui.advance(1. / 60. if ticks else 0.)
		ticks += 1
		if ui.mode != ui.Mode.PROLOGUE:
			break
		if prior != app.sfx._turn:
			check(
				(
					app.sfx._turn == (prior + 1) % mult
					and app.sfx.players[prior].stream == app.sfx.original[0x29 - 0x1a]
				),
				"original typing sound"
			)
			typing += 1
		if last != movie.image:
			last = movie.image
			if last >= 0:
				pictures.append(last)
				if last in [3, 8, 16] and not seen.has(last):
					key(KEY_F3)
					check(
						movie.texture.get_size() == Vector2(128, 400) and movie.image == last,
						"F3 leaves true color unchanged"
					)
				seen[last] = true
				await snap("frame-%02d" % last if last in [7, 8, 15, 16] else "")
		if movie.moving:
			continue
		var visible: int = movie.body.left(movie.revealed).replace("\n", "").length()
		check(
			visible == floori(movie.ticks / 2.),
			"two frames per Chinese character: " + str([movie.row, movie.ticks])
		)
		if movie.revealed < movie.body.length():
			continue
		check(not movie.body.is_empty() and movie.body.count("\n") < 3, "opening dialogue")
		check(
			movie.dialogue == ui.box and ui.box.visible and not ui.box.portrait.visible,
			"shared field dialogue"
		)
		check(
			(
				ui.box.words.text == ui.field.chinese.display(movie.body)
				and ui.box.words.visible_characters == movie.body.length()
			),
			"all narration"
		)
		check(ui.box.arrow.visible == movie.entry.arrow, "field arrow at end of line")
		check(movie.ticks == visible * 2, "last character unlocks page " + str(movie.row))
		type_frames += int(movie.ticks)
		expected_sounds += (visible - 1) / 3
		if movie.page == 0:
			await snap("story-" + movie.BLOCKS[movie.block])
		pages += 1
		prior = app.sfx._turn
		var arrow: bool = movie.entry.arrow
		key(KEY_Z)
		if movie.moving:
			await snap("")
		if arrow:
			confirms += 1
		check(app.sfx._turn == (prior + int(arrow)) % mult, "only $D6CA confirms with sound")
		if arrow:
			check(app.sfx.players[prior].stream == app.sfx.original[0x2c - 0x1a], "confirmation clip")
	if shots:
		check(
			captured.size() == 20 and opening_hash.finish().hex_encode() == FULL_ART_HASH,
			"20 shader outputs match original true color"
		)
	check(pages == 27 and seen.size() == 20, "all pages and pictures")
	check(
		pictures == [0, 1, 2, 3, 2, 1, 0, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19],
		"JP art order"
	)
	check(typing == expected_sounds and confirms == 22, "text sounds aligned with Chinese, original confirms")
	check(type_frames == 664, "332 visible characters in 664 frames")
	print(
		"INTRO text ticks ",
		type_frames,
		" text cues ",
		typing,
		" confirms ",
		confirms,
		" total ticks ",
		ticks
	)
	check(
		(
			ui.mode == ui.Mode.TALK
			and ui.portrait.accessibility_name == "皇帝"
			and app.maps[app.index].code == "0D"
		),
		"emperor speaks"
	)
	check(ui.field.s.order == [1] and app.bgm.current_track == 0x0b, "palace entry")
	ui.reveal()
	await snap("audience")
	print("INTRO ", pages, " pages, ", seen.size(), " frames")


func run():
	AudioServer.set_bus_mute(0, true)
	shots = "--shots" in OS.get_cmdline_user_args()
	for opt in OS.get_cmdline_user_args():
		if opt.begins_with("--output="):
			output = opt.trim_prefix("--output=")
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
		root.borderless = true
		root.size = Vector2i(1920, 1080) if "--full" in OS.get_cmdline_user_args() else Vector2i(1280, 720)
		await RenderingServer.frame_post_draw
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	art = ui.art
	screen = ui.title_screen
	check(ui.mode == ui.Mode.TITLE and art.is_visible_in_tree(), "title")
	var temp := "user://title_probe_%d_" % OS.get_process_id()
	ui.field.records.folder = temp + "records"
	ui.field.refresh_slots()
	ui.field.prefs = temp + "ui.cfg"
	app.bgm.settings_path = temp + "audio.cfg"
	await source_check()
	await snap("title")
	ui.advance(24.)
	key(KEY_UP)
	key(KEY_DOWN)
	ui.advance(1749. / 60.)
	check(ui.mode == ui.Mode.MENU and screen.cursor == 0, "last stationary frame")
	var menu_song = app.bgm.get_stream_playback()
	ui.advance(1. / 60.)
	check(ui.mode == ui.Mode.ATTRACT and not art.visible, "menu starts fading after 1750 ticks")
	check(
		app.bgm.current_track == 0 and app.bgm.get_stream_playback() == menu_song,
		"same music into officer roll"
	)
	check(ui.touch.visible == ui.field.virtual_buttons, "idle roll follows button preference")
	ui.advance(15.5 / 60.)
	check(screen.modulate.is_equal_approx(Color(.5, .5, .5)), "menu fade at half a frame")
	await snap("fade")
	ui.advance(15.5 / 60.)
	check(not art.visible and screen.Roll.group(31) == -1 and screen.modulate.a == 0., "fade to black")
	check(screen.Roll.group(87) == -1 and screen.Roll.group(88) == 0, "first portraits after 88 ticks")
	check(screen.Roll.STARTS == [88, 1148, 2208, 3268, 4327], "original group boundaries")
	for i in 5:
		ui.advance((screen.Roll.STARTS[i] + 685. - screen.ticks) / 60.)
		check(screen.Roll.group(roundi(screen.ticks)) == i, "officer group")
		for j in 3:
			var id: int = screen.Roll.CAST[3 * i + j][0]
			check(ui.field.army.face(id) != null, "officer " + str(id))
		await snap("officers-" + str(i + 1))
		ui.advance((screen.Roll.STARTS[i] + 978. - screen.ticks) / 60.)
		check(is_equal_approx(screen.modulate.a, .5), "roll fade midpoint")
	ui.advance((5319. - screen.ticks) / 60.)
	check(ui.mode == ui.Mode.ATTRACT, "last fade frame")
	ui.advance(1. / 60.)
	check(ui.mode == ui.Mode.MENU and app.grid == null and screen.cursor == 0, "attract returns to menu")
	check(app.bgm.get_stream_playback() == menu_song, "officer roll ends without restarting music")
	ui.title()
	ui.advance(52. / 60.)
	await snap("sword")
	key(KEY_F9, true)
	check(app.bgm.orchestral and app.sfx.stereo, "audio shortcut")
	key(KEY_F9, true)
	tap_point(Vector2(200, 200))
	check(ui.mode == ui.Mode.TITLE, "background tap ignored in TITLE")
	key(KEY_ENTER)
	check(ui.mode == ui.Mode.MENU and app.bgm.current_track == 0, "home")
	check(screen.rows == ["开始游戏", "读取记录", "武将图鉴", "游戏设置", "退出游戏"], "home without saves")
	await snap("menu")
	tap_point(Vector2(16, 16))
	check(ui.mode == ui.Mode.MENU, "empty margin")
	key(KEY_N)
	check(ui.mode == ui.Mode.BOOK, "book")
	key(KEY_ESCAPE)
	ui.advance(29.)
	key(KEY_DOWN)
	pad(JOY_BUTTON_DPAD_DOWN)
	ui.advance(1749. / 60.)
	check(ui.mode == ui.Mode.MENU and screen.rows[screen.cursor] == "武将图鉴", "input resets menu timeout")
	ui.advance(1. / 60.)
	check(ui.mode == ui.Mode.ATTRACT, "menu attract")
	tap_point(Vector2(100, 90))
	check(ui.mode == ui.Mode.ATTRACT, "background tap ignored in ATTRACT")
	key(KEY_X)
	check(ui.mode == ui.Mode.MENU and screen.rows[screen.cursor] == "武将图鉴", "return to selected menu entry")
	key(KEY_ENTER)
	check(ui.mode == ui.Mode.COMMAND and ui.field.current.title == "武将图鉴", "collection is third without saves")
	key(KEY_X)
	var audio_hash := FileAccess.get_sha256(app.bgm.settings_path)
	tap_point(screen.get_global_transform() * (screen.row_rect(0).get_center()))
	check(ui.mode == ui.Mode.MENU, "background tap ignored in MENU")
	key(KEY_UP)
	key(KEY_UP)
	key(KEY_ENTER)
	check(screen.difficulty_cursor == 0 and ui.mode == ui.Mode.MENU, "difficulty defaults to easy")
	key(KEY_ENTER)
	check(ui.mode == ui.Mode.PROLOGUE and app.bgm.current_track == 0x0e, "key starts prologue")
	check(
		(
			not FileAccess.file_exists(ui.field.prefs)
			and FileAccess.get_sha256(app.bgm.settings_path) == audio_hash
		),
		"start does not write preferences"
	)
	check(ui.field.pixel and screen.pixel, "default pixel font")
	check(
		(
			screen.get_theme_default_font() == ui.screen.theme.default_font
			and screen.get_theme_default_font().has_char("诸".unicode_at(0))
		),
		"Chinese menu font"
	)
	print("Menu font ", screen.get_theme_default_font().get_font_name())
	await snap("start")
	if ui.mode == ui.Mode.PROLOGUE:
		await test_intro()
	if ui.mode == ui.Mode.TALK:
		preload("res://tools/support/dialogue_steps.gd").talk(ui)
	var where: Vector2 = app.pos
	key(KEY_ESCAPE)
	check(
		ui.mode == ui.Mode.MENU and screen.rows == ["开始游戏", "读取记录", "武将图鉴", "游戏设置", "退出游戏"],
		"unsaved game keeps five menu entries"
	)
	await snap("resume")
	key(KEY_X)
	check(ui.mode == ui.Mode.FIELD and app.pos == where, "back keeps current progress")
	key(KEY_ESCAPE)
	check(screen.cursor == 0 and screen.rows[screen.cursor] == "开始游戏", "first entry starts a new game")
	key(KEY_ENTER)
	check(
		ui.field.current.get("id", "") == "confirm" and ui.field.current.pos == 0,
		"restart defaults to cancel"
	)
	key(KEY_ENTER)
	check(ui.mode == ui.Mode.MENU and app.pos == where, "cancel restart retains game")
	# 在主菜单的常用设置、画面设置中分别选择交响、瞬间文字、像素字体。
	screen.cursor = screen.rows.find("游戏设置")
	key(KEY_Z)
	ui.advance(40.)
	check(ui.mode == ui.Mode.COMMAND and ui.field.current.id == "config", "settings do not time out")
	key(KEY_Z)
	for id in [0, 4]:
		ui.field.current.pos = ui.field.current.rows.find(id)
		key(KEY_Z)
	key(KEY_X)
	key(KEY_DOWN)
	key(KEY_Z)
	ui.field.current.pos = ui.field.current.rows.find(10)
	key(KEY_Z)
	check(not screen.pixel and not ui.field.pixel, "system font at title")
	key(KEY_Z)
	key(KEY_X)
	key(KEY_X)
	var pref_hash := FileAccess.get_sha256(ui.field.prefs)
	audio_hash = FileAccess.get_sha256(app.bgm.settings_path)
	check(
		(
			ui.mode == ui.Mode.MENU
			and screen.pixel
			and ui.field.fast_text
			and app.bgm.orchestral
			and not app.sfx.stereo
		),
		"menu applies settings"
	)
	screen.cursor = screen.rows.find("开始游戏")
	key(KEY_ENTER)
	key(KEY_DOWN)
	key(KEY_ENTER)
	check(screen.difficulty_cursor == 0, "restart difficulty")
	key(KEY_ENTER)
	check(
		(
			ui.mode == ui.Mode.PROLOGUE
			and screen.pixel
			and ui.field.fast_text
			and app.bgm.orchestral
			and not app.sfx.stereo
		),
		"restart straight into opening"
	)
	check(
		(
			FileAccess.get_sha256(ui.field.prefs) == pref_hash
			and FileAccess.get_sha256(app.bgm.settings_path) == audio_hash
		),
		"restart preserves settings files"
	)
	check(screen.opening.revealed == screen.opening.body.length(), "instant text")
	await snap("restart")
	key(KEY_ESCAPE)
	check(ui.mode == ui.Mode.PROLOGUE and screen.opening.row == 0, "back keeps opening")
	preload("res://tools/support/dialogue_steps.gd").opening(ui)
	check(
		ui.mode == ui.Mode.TALK and ui.page == 0 and ui.portrait.accessibility_name == "皇帝",
		"read to first audience"
	)
	check(ui.words.text.begins_with("皇帝：刘皇叔") and ui.box.visible, "opening keeps first line")
	await snap("restart-audience")
	key(KEY_X)
	check(ui.mode == ui.Mode.TALK and ui.page == 0, "back keeps palace dialogue")
	preload("res://tools/support/dialogue_steps.gd").talk(ui)
	check(
		(
			ui.mode == ui.Mode.FIELD
			and not ui.box.visible
			and app.pos == where
			and ui.field.fast_text
			and ui.field.pixel
			and app.bgm.orchestral
		),
		"leave audience"
	)
	var saved := ConfigFile.new()
	check(
		(
			saved.load(ui.field.prefs) == OK
			and saved.get_value("ui", "pixel")
			and saved.get_value("ui", "instant_text")
		),
		"stored choices"
	)
	check(
		(
			saved.load(app.bgm.settings_path) == OK
			and saved.get_value("audio", "orchestra")
			and not saved.get_value("audio", "stereo_sfx")
		),
		"stored soundtrack"
	)
	for path in [ui.field.prefs, app.bgm.settings_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("TITLE ", checks, " checks, ", errors, " errors")
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(errors > 0))
