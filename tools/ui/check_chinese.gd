extends "res://tools/check_system.gd"
## 字库与设置回归。传 --reference=<字库对照报告目录> 时
## 对照游戏文字引擎实际栅格化的每个点，逐条检查换行、换页和占位符。
const Chinese = preload("res://game/ui/chinese.gd")
const Options = preload("res://game/ui/field_options.gd")
const Metrics = preload("res://game/ui/dialogue_metrics.gd")
const Two = preload("res://game/story/chapter_two.gd")
const GRID := Chinese.GRID
var reference := ""


func _read_json(filename: String):
	var path := reference.path_join(filename)
	check(FileAccess.file_exists(path), "reference file " + path)
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _check_glyphs(font: FontFile, rows: Array, lang: String):
	var ts := TextServerManager.get_primary_interface()
	var rid := font.get_rids()[0]
	var size := Vector2i(GRID, 0)
	var coverage: Dictionary = _read_json("coverage.json")
	var supplements: String = coverage.languages[lang].supplement_han
	var last_ink := 14 if lang == Chinese.SIMPLIFIED else 15
	var measured := 0
	check(not font.allow_system_fallback and font.fallbacks.is_empty(), lang + " single pixel font")
	check(font.get_height(GRID) == GRID and font.get_ascent(GRID) == 14., lang + " height and baseline")
	var ids := PackedInt32Array()
	for row in rows:
		var index := ts.font_get_glyph_index(rid, GRID, int(row[0]), 0)
		check(index > 0, lang + " missing U+%04X" % int(row[0]))
		ts.font_render_glyph(rid, size, index)
		ids.append(index)
	var atlases := {}
	var wrong := PackedStringArray()
	for i in rows.size():
		var row: Array = rows[i]
		var c := String.chr(int(row[0]))
		var index := ids[i]
		var advance := ts.font_get_glyph_advance(rid, GRID, index)
		check(advance.x == row[1], lang + " advance " + c + str(advance))
		if c in [" ", "　"]:
			continue
		var slot := ts.font_get_glyph_texture_idx(rid, size, index)
		if slot < 0:
			check(false, "unrendered " + c)
			continue
		if not atlases.has(slot):
			atlases[slot] = ts.font_get_texture_image(rid, size, slot)
		var atlas: Image = atlases[slot]
		var uv := Rect2i(ts.font_get_glyph_uv_rect(rid, size, index))
		var origin := Vector2i(ts.font_get_glyph_offset(rid, size, index)) + Vector2i(0, 14)
		var ink := PackedInt32Array()
		ink.resize(GRID)
		var outside := false
		for y in uv.size.y:
			for x in uv.size.x:
				var alpha := atlas.get_pixel(uv.position.x + x, uv.position.y + y).a
				if alpha == 0.:
					continue
				var px := origin.x + x
				var py := origin.y + y
				if alpha < 1. or px < 0 or py < 0 or px >= int(row[1]) or py >= GRID:
					outside = true
				else:
					ink[py] |= 1 << (15 - px)
		# 车胄的“胄”上部为“由”。旧字表误用了人名区的“胤”。
		if c == "胄":
			check(ink.slice(1, 7) == PackedInt32Array([0x100, 0x3ff8, 0x2108, 0x3ff8, 0x2108, 0x3ff8]), lang + " 车胄")
		# Check the actual rendered body, independently of the generated bitmaps.
		if c in "？！?!，,。：:；;…、·":
			var first := GRID
			var last := -1
			var mask := 0
			for y in GRID:
				if ink[y]:
					first = mini(first, y)
					last = y
					mask |= ink[y]
			check(advance.x == (8 if c.unicode_at(0) < 128 else 16), lang + " punctuation advance " + c)
			check(first >= 3 and last < 15, lang + " punctuation margins " + c)
			if c in "？！?!":
				check(first == 3 and last == 13 and ink[10] == 0 and ink[11] == 0, lang + " terminal " + c)
				check(
					mask == ((63 if c in "？?" else 3) << (16 - int(advance.x / 2) - (3 if c in "？?" else 1))),
					lang + " centered " + c
				)
			elif c in "·…":
				check(first == 7 and last == 8, lang + " middle dots " + c)
			elif c in "，,。、":
				check(last - first < 4, lang + " stop " + c)
		if c in supplements:
			var aligned := ink[0] == 0 and ink[1] != 0 and ink[last_ink] != 0
			if last_ink == 14:
				aligned = aligned and ink[15] == 0
			for line in ink:
				aligned = aligned and (line & 1) == 0
			check(aligned and advance.x == GRID, lang + " supplement alignment " + c)
			measured += 1
		if outside or ink != PackedInt32Array(row.slice(2)):
			if wrong.is_empty():
				print(
					"First bitmap mismatch ",
					lang,
					" ",
					c,
					" ",
					origin,
					" ",
					uv,
					" ",
					ink,
					" vs ",
					row.slice(2)
				)
			wrong.append(c)
	check(
		wrong.is_empty(), lang + " bitmap deviations " + str(wrong.size()) + " " + "".join(wrong.slice(0, 32))
	)
	check(measured > 0 and measured == supplements.length(), lang + " all supplements measured")
	print(lang, " supplements=", measured, " ink rows=1..", last_ink)
	print(lang, " native glyphs=", rows.size(), " mismatches=", wrong.size(), " textures=", atlases.size())


func _check_shaping(font: Font, rows: Array, lang: String):
	var ts := TextServerManager.get_primary_interface()
	var chars := ""
	for row in rows:
		chars += String.chr(int(row[0]))
	var line := TextLine.new()
	check(line.add_string(chars, font, 28), "shape " + lang)
	var n := 0
	for g in ts.shaped_text_get_glyphs(line.get_rid()):
		if g.start < 0 or g.start >= chars.length():
			continue
		check(
			g.font_rid.is_valid() and g.index > 0 and (g.flags & TextServer.GRAPHEME_IS_VALID) != 0,
			lang + " missing system glyph " + chars[g.start]
		)
		n += 1
	check(n >= rows.size() - 5, lang + " system glyphs " + str(n))


func _compare(chinese: Chinese):
	if reference.is_empty():
		return
	var strings: Array = _read_json("runtime.json")
	check(strings.size() > 8000, "full text corpus")
	for lang in [Chinese.SIMPLIFIED, Chinese.TRADITIONAL]:
		chinese.select(lang)
		var glyphs: Array = _read_json(lang + ".json")
		_check_glyphs(chinese.pixel_font(), glyphs, lang)
		_check_shaping(chinese.system_font(), glyphs, lang)
		_check_shaping(chinese.smooth_font(), glyphs, lang + " smooth")
		var col := 1 if lang == Chinese.SIMPLIFIED else 2
		var font := chinese.pixel_font()
		var seen := {}
		var total := 0
		for item in strings:
			var text := chinese.display(item[0])
			check(text == item[col] and text.length() == item[0].length(), "text " + item[0])
			for c in text:
				if not c in ["\r", "\n", "\f", "\t"] and not seen.has(c):
					check(font.has_char(c.unicode_at(0)), lang + " " + c)
					seen[c] = true
				total += 1
		print(lang, " strings=", strings.size(), " characters=", total, " unique=", seen.size())


func _pixel_layout(chinese: Chinese):
	for lang in [Chinese.SIMPLIFIED, Chinese.TRADITIONAL]:
		chinese.select(lang)
		var lines := PackedStringArray([chinese.display("兵力上限"), chinese.display("张郃")])
		# 全高清窗口扣除系统边框时，战斗读数不应从 48 像素骤降到 32。
		for height in [720, 900, 1061, 1079, 1080]:
			var ratio: float = height / 720.
			var battle := chinese.pixel_run(lines, 128., ratio, Chinese.BODY, true)
			var pixels := roundi(battle.points * battle.scale * ratio)
			check(pixels == floori(Chinese.BODY * ratio + .0001), lang + " battle height " + str(height))
			if height in [720, 1080]:
				check(battle.font == chinese.pixel_font(), lang + " integer battle pixels")
		for factor in [1., 768. / 720., 1.25, 1016. / 720., 1.5, 1179. / 720., 2., 3.]:
			var run := chinese.pixel_run(lines, 128., factor)
			if Chinese._phone and not is_equal_approx(factor * 2., roundf(factor * 2.)):
				check(run.font == chinese.smooth_font(), lang + " fractional phone glyphs")
				check(run.points == floori(32. * factor), lang + " proportional menu")
			else:
				check(run.font == chinese.pixel_font() and run.points == 16, lang + " crisp")
				check(is_equal_approx(run.scale * factor, floorf(2. * factor + .0001)), lang + " integer blocks")
			check(run.width <= 128.0001, lang + " full width")
		for room in [104., 110., 120., 127.]:
			var tight := chinese.pixel_run(lines, room, 1.)
			check(tight.font == chinese.smooth_font() and tight.scale == 1., lang + " smooth fit")
			check(tight.points == floori(room / 4.) and tight.width <= room, lang + " smooth width")
		var small := chinese.pixel_run(lines, 128., .75)
		check(small.points == 24 and small.font == chinese.smooth_font(), lang + " 540p")
		check(
			(
				chinese.smooth_font().antialiasing == TextServer.FONT_ANTIALIASING_GRAY
				and chinese.pixel_font().antialiasing == TextServer.FONT_ANTIALIASING_NONE
				and chinese.pixel_font().data == chinese.smooth_font().data
			),
			lang + " same font data"
		)


func _wording(chinese: Chinese):
	for pair in [
		["车胄、袁胤", "車胄、袁胤"],
		["简体中文　正體中文", "簡體中文　正體中文"],
		["姜母和姜维、孙乾、于禁、文丑、张松、阿斗", "姜母和姜維、孫乾、于禁、文醜、張松、阿斗"],
		["军师、辎重、锦囊、秘法书、六甲天书", "軍師、輜重、錦囊、秘法書、六甲天書"],
		["进入城里，行军千里", "進入城裡，行軍千里"],
		["孔明先生发明\n须发皆白\f御药防御", "孔明先生發明\n鬚髮皆白\f御藥防禦"],
		["这只是亮的一点浅见。那只凤雏", "這只是亮的一點淺見。那隻鳳雛"],
		["上游三只船，给他们松绑。", "上游三隻船，給他們鬆綁。"],
		["曹操挟天子以令诸\n候", "曹操挾天子以令諸\n侯"],
		["于\n禁：战斗！阿\n斗呢？", "于\n禁：戰鬥！阿\n斗呢？"],
		["{actor}使用{item}\n恢复 %d 兵力×9", "{actor}使用{item}\n恢復 %d 兵力×9"],
		["常用设置　语言　虚拟摇杆样式", "常用設定　語言　虛擬搖桿樣式"],
		["全军沖锋，冲刷，沖好茶", "全軍衝鋒，沖刷，沖好茶"],
		["病入膏盲，好象是吕布", "病入膏肓，好像是呂布"],
		["周将军、于吉、白发长须、五只杯子、一船干柴", "周將軍、于吉、白髮長鬚、五隻杯子、一船乾柴"],
	]:
		chinese.select(Chinese.TRADITIONAL)
		check(chinese.display(pair[0]) == pair[1], "wording " + chinese.display(pair[0]))
	chinese.select(Chinese.SIMPLIFIED)
	check(chinese.display("夏候惇、司马微、蒋婉、陷井计、湊效、機會") == "夏侯惇、司马徽、蒋琬、陷阱计、奏效、机会", "source variants")


func _joy(code: JoyButton):
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = pressed
		app._input(event)


func _tap(point: Vector2):
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.pressed = down
		event.position = point
		app._input(event)


func _shot(name: String):
	if not shots:
		return
	field.queue_redraw()
	await snap(name)


func _opening_trace(chinese: Chinese, lang: String) -> Array:
	chinese.select(lang)
	ui.refresh_language()
	party.rng.seed = 20261222
	# 两次从相同的序章入口开始，避开已有地图时才出现的重新开局确认框。
	ui.title_screen.start_game()
	check(ui.mode == ui.Mode.PROLOGUE, lang + " start opening")
	_joy(JOY_BUTTON_B)
	check(ui.mode == ui.Mode.PROLOGUE, lang + " B keeps opening")
	var intro = ui.title_screen.opening
	var steps := []
	for tick in 4096:
		if ui.mode != ui.Mode.PROLOGUE:
			break
		steps.append([intro.row, intro.moving, intro.revealed])
		if tick % 9 == 0:
			_joy(JOY_BUTTON_A)
		intro.advance(1. / 60.)
	check(
		ui.mode == ui.Mode.TALK and ui.page == 0 and ui.portrait.accessibility_name == "皇帝",
		lang + " automatic audience"
	)
	_joy(JOY_BUTTON_B)
	check(ui.mode == ui.Mode.TALK and ui.page == 0, lang + " B keeps audience")
	for tick in 512:
		if ui.mode != ui.Mode.TALK:
			break
		steps.append([ui.page, ui.box.printed, ui.box.complete])
		if tick % 9 == 0:
			_joy(JOY_BUTTON_A)
		ui.advance(1. / 60.)
	check(ui.mode == ui.Mode.FIELD and field.s.order == [1], lang + " audience completed")
	return [steps, field.s.duplicate(true), app.index, app.pos, party.rng.state, field.fight.jp_orders]


func _reading_invariant(chinese: Chinese):
	var prior: bool = field.fast_text
	field.fast_text = false
	var trace := []
	var responses := []
	for language in [Chinese.SIMPLIFIED, Chinese.TRADITIONAL]:
		chinese.select(language)
		ui.refresh_language()
		var before := JSON.stringify(field.s)
		var rng: int = party.rng.state
		var steps := []
		ui.campaign.say("刘备：军师请看，东吴的战船开始移动了！\f军师快来。")
		for tick in 12:
			ui.advance(1. / 60.)
			steps.append([ui.page, ui.box.printed, ui.box.complete])
		check(ui.box.printed == 6 and not ui.box.complete, language + " normal typing")
		# 模拟显示层截短或加长了译文，确认键仍只按原页进度补全、翻页。
		ui.words.text = "短"
		key(KEY_X)
		key(KEY_Z)
		check(ui.page == 0 and ui.box.complete, language + " first A fills the source page")
		ui.words.text = "长".repeat(64)
		key(KEY_Z)
		check(
			ui.mode == ui.Mode.TALK and ui.page == 1 and ui.box.printed == 0,
			language + " second A turns page"
		)
		preload("res://tools/support/dialogue_steps.gd").talk(ui)
		field.story_question("确认让军师率军前往东吴？", func(index): responses.append(index))
		ui.advance(.2)
		var progress: int = ui.box.printed
		chinese.toggle()
		ui.refresh_language()
		check(
			progress == 6 and ui.box.printed == progress and not ui.box.complete,
			language + " language switch keeps progress"
		)
		var count := responses.size()
		key(KEY_X)
		key(KEY_Z)
		check(responses.size() == count and ui.box.complete, language + " no unintended choice")
		key(KEY_X)
		check(responses.size() == count + 1 and responses.back() == 1, language + " visible B declines once")
		check(JSON.stringify(field.s) == before and party.rng.state == rng, language + " same party and RNG")
		trace.append(steps)
	check(trace[0] == trace[1], "identical typing frame by frame")
	chinese.select(Chinese.TRADITIONAL)
	ui.refresh_language()
	field.fast_text = prior


func _settings(chinese: Chinese):
	check(field.pixel and ui.title_screen.pixel, "new profile uses pixel font")
	var editors = app.find_children("*", "LineEdit", true, false)
	# Godot 4.8 在 PopupMenu 内部预建控件。确认它只存在于禁用搜索的下拉框。
	for e in editors:
		var popup := (e as LineEdit).get_window()
		check(
			popup is PopupMenu and not popup.allow_search and not popup.search_bar_enabled and not e.visible,
			"no text entry " + str(e.get_path())
		)
	for menu in [app.songs, app.audio_panel.clips]:
		check(not menu.search_bar_enabled and not menu.get_popup().allow_search, "no popup text search")
	check(app.find_children("*", "TextEdit", true, false).is_empty(), "no text editor")
	check(not ui.roster.list.allow_search and not app.list.allow_search, "no list keyword mode")
	var slot := "user://language_" + str(OS.get_process_id()) + ".cfg"
	field.prefs = slot
	var cfg := ConfigFile.new()
	cfg.set_value("ui", "last_slot", 1)
	check(cfg.save(slot) == OK, "old preferences")
	field.load_prefs()
	check(chinese.language == Chinese.SIMPLIFIED and field.pixel, "old preference defaults")
	cfg.set_value("ui", "pixel", false)
	check(cfg.save(slot) == OK, "explicit system preference")
	field.load_prefs()
	check(
		not field.pixel and ui.screen.theme.default_font == chinese.system_font(), "keep explicit system font"
	)
	cfg.erase_section_key("ui", "pixel")
	check(cfg.save(slot) == OK, "old settings without font")
	field.load_prefs()
	check(field.pixel, "missing font key uses pixel font")
	_joy(JOY_BUTTON_A)
	check(ui.mode == ui.Mode.MENU, "controller to title menu")
	ui.title_screen.cursor = ui.title_screen.rows.find("游戏设置")
	_joy(JOY_BUTTON_A)
	_joy(JOY_BUTTON_A)
	check(
		field.current.id == "settings" and field.current.rows[0] == Options.Option.LANGUAGE,
		"language first row"
	)
	await _shot("01_hans")
	_joy(JOY_BUTTON_DPAD_RIGHT)
	check(chinese.language == Chinese.TRADITIONAL, "right selects traditional")
	check(chinese.display(field.current.title) == "常用設定", "redraw active title")
	check(ui.screen.theme.default_font == chinese.smooth_font(), "active control font")
	check(ui.ending.title.text == "全劇終", "staff end card")
	check(app.songs.get_item_text(0).contains("跟隨地圖"), "map audio labels")
	await _shot("02_hant")
	check(cfg.load(slot) == OK and cfg.get_value("ui", "language") == "hant", "write preference")
	chinese.select("bad")
	check(chinese.language == Chinese.SIMPLIFIED, "invalid language fallback")
	field.load_prefs()
	check(chinese.language == Chinese.TRADITIONAL, "persist after reload")
	_joy(JOY_BUTTON_DPAD_LEFT)
	check(chinese.language == Chinese.SIMPLIFIED, "left selects simplified")
	_joy(JOY_BUTTON_A)
	check(chinese.language == Chinese.TRADITIONAL, "confirm switches")
	_joy(JOY_BUTTON_B)
	_joy(JOY_BUTTON_DPAD_DOWN)
	_joy(JOY_BUTTON_A)
	check(field.current.rows[0] == Options.Option.PIXEL_FONT, "display font option")
	await _shot("03_display")
	_joy(JOY_BUTTON_A)
	check(not field.pixel and ui.screen.theme.default_font == chinese.system_font(), "system traditional")
	await _shot("04_system")
	_joy(JOY_BUTTON_A)
	_joy(JOY_BUTTON_B)
	_joy(JOY_BUTTON_B)
	check(ui.mode == ui.Mode.MENU and field.pixel, "return title")
	await _shot("05_title")
	# 在同一套规则下用完全相同的手柄输入读完两次。对比每个逻辑帧及觐见后的队伍。
	var first := _opening_trace(chinese, Chinese.SIMPLIFIED)
	ui.home()
	var second := _opening_trace(chinese, Chinese.TRADITIONAL)
	check(first == second, "same opening, audience, party and RNG in both languages")
	check(
		ui.mode == ui.Mode.FIELD and field.pixel and chinese.language == Chinese.TRADITIONAL,
		"new game persists"
	)
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	party.reset()
	field.update_walk()
	app.gate_delay = 0.
	_joy(JOY_BUTTON_B)
	check(field.current.get("id", "") == "root", "field menu")
	await _shot("06_commands")
	var state := JSON.stringify(field.s)
	choose(7)
	choose(0)
	check(field.current.id == "settings", "field settings")
	field.touch_style = Options.TouchStyle.CROSS
	ui.refresh_touch()
	await process_frame
	var pad = ui.touch
	_tap(pad._center(pad._pad) + Vector2.RIGHT * pad._pad_unit * 125.)
	check(chinese.language == Chinese.SIMPLIFIED, "touch direction switches")
	_tap(pad._center(pad._keys[4]))
	check(chinese.language == Chinese.TRADITIONAL, "touch confirm switches")
	await _shot("07_touch")
	for i in 3:
		_tap(pad._center(pad._keys[5]))
	check(ui.mode == ui.Mode.FIELD and JSON.stringify(field.s) == state, "touch back and party unchanged")
	field.touch_style = Options.TouchStyle.HIDDEN
	ui.refresh_touch()
	field.prefs = ""


func _archive(chinese: Chinese):
	key(KEY_N)
	var book = ui.roster
	check(ui.mode == ui.Mode.BOOK and book.hits.size() == app.people.cast.size(), "browse full roster")
	var first: int = book.current
	_joy(JOY_BUTTON_DPAD_DOWN)
	check(book.current == book.hits[1], "controller list down")
	_joy(JOY_BUTTON_DPAD_RIGHT)
	check(book.current == book.hits[11], "controller page down")
	_joy(JOY_BUTTON_DPAD_LEFT)
	_joy(JOY_BUTTON_DPAD_UP)
	check(book.current == first and book.list.is_selected(0), "controller page up")
	await _shot("08_roster")
	ui.touch_key(KEY_DOWN, false)
	check(book.current == book.hits[1], "virtual direction")
	ui.touch_key(KEY_X, false)
	check(ui.mode == ui.Mode.FIELD, "virtual return")
	app.populate_directory()
	check(app.list.item_count == app.maps.size(), "no filtered directory")
	for i in app.maps.size():
		check(app.list.get_item_text(i).ends_with(chinese.display(app.maps[i].name)), "map " + str(i))
	app._toggle_directory()
	app.show_music_selection()
	check(app.songs.get_item_text(0).begins_with("跟隨地圖"), "translated active music selection")
	for i in app.audio_panel.clips.item_count:
		var shown: String = app.audio_panel.clips.get_item_text(i)
		check(shown == chinese.display(shown), "clip language " + str(i))
	await _shot("08_directory")
	_joy(JOY_BUTTON_B)
	check(not app.panel.visible, "back from directory")


func _texts(chinese: Chinese):
	var lines := "刘备、诸葛亮、姜维、张郃\n荀彧、刘璝、张顗、夏侯惇\n秘法书、六甲天书、锦囊"
	ui.change(ui.Mode.TALK)
	var panel := Rect2()
	for lang in [Chinese.SIMPLIFIED, Chinese.TRADITIONAL]:
		chinese.select(lang)
		for pixel in [true, false]:
			field.pixel = pixel
			ui.refresh_language()
			ui.box.present(lines, "诸葛亮", party.face(8))
			ui.box.reveal()
			check(ui.words.text == chinese.display(lines), "localized lines")
			check(ui.portrait.accessibility_name == chinese.display("诸葛亮"), "localized speaker")
			var rect: Rect2 = ui.box.text_rect()
			if not panel.has_area():
				panel = rect
			check(panel == rect, "constant dialogue frame")
			if pixel:
				var ratio: float = ui.box.get_global_transform().get_scale().x
				var grid := (
					ratio >= 1. and (is_equal_approx(Chinese.pixel_scale(ratio), 2.) if preload("res://game/ui/touch_layout.gd").phone_view() else (root.size.x > root.size.y * 1.6 or Chinese.pixel_scale(ratio) >= 1.8))
				)
				var expected_font := chinese.pixel_font() if grid else chinese.smooth_font()
				check(ui.words.get_theme_font("font") == expected_font, "dialogue glyph set")
				var height: float = ui.words.get_theme_font_size("font_size") * ui.words.scale.x * ratio
				var expected := 16 * floori(ratio * 2. + .00001) if grid else floori(32. * ratio + .00001)
				check(is_equal_approx(height, expected), "physical dialogue size " + str(height))
				for line in ui.words.text.split("\n"):
					check(
						chinese.pixel_font().get_string_size(line, 0, -1, GRID).x == GRID * line.length(),
						"uniform cells " + line
					)
			await _shot("09_dialogue_" + lang + ("_pixel" if pixel else "_system"))
	ui.change(ui.Mode.FIELD)
	field.pixel = true
	var c = ui.campaign
	field.army.reset(true)
	field.s.level = 8
	c.roster.join(7)
	c.init_chapter_two()
	c.swap_parties()
	c.set_stage(Two.Step.SLUICE)
	c.roster.join(Two.LADY)
	field.update_walk()
	app.open_map(app.by_code["00"])
	app.place_test(255, 102)
	field.army.rng.seed = 0x901
	field.fast_text = false
	field.begin_combat(9)
	for page in 2:
		field.advance(.2)
		check(field.visible_letters() == 6, "battle typing page " + str(page))
		var original: String = field.fight.message
		key(KEY_Z)
		check(
			field.fight.message == original and field.visible_letters() == -1,
			"first key reveals current speaker"
		)
		key(KEY_Z)
	field.advance(3.)
	check(
		field.fight.actor == {"id": 2, "side": 0} and field.fight.message.begins_with("关羽："), "battle speaker"
	)
	for lang in [Chinese.SIMPLIFIED, Chinese.TRADITIONAL]:
		chinese.select(lang)
		ui.refresh_language()
		await _shot("10_battle_" + lang)
		if shots:
			check(
				(
					field.paint._dialogue_rows.size() == 2
					and field.paint._dialogue_rows[0] == chinese.display("关羽：我与曹丞相有约，")
				),
				"localized battle"
			)
	for record in c.battle_dialogue:
		for page in c.battle_record(record, 14):
			for lang in [Chinese.SIMPLIFIED, Chinese.TRADITIONAL]:
				chinese.select(lang)
				for row in page.line.split("　"):
					var shown := chinese.display(row)
					var width := chinese.pixel_font().get_string_size(shown, 0, -1, GRID).x * 2.
					check(width <= Metrics.CONTENT_WIDTH, lang + " battle width " + row)


func run():
	shots = "--shots" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			out_folder = arg.trim_prefix("--output=")
		if arg.begins_with("--reference="):
			reference = arg.trim_prefix("--reference=")
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	var chinese: Chinese = field.chinese
	_compare(chinese)
	_pixel_layout(chinese)
	_wording(chinese)
	await _settings(chinese)
	await _archive(chinese)
	_reading_invariant(chinese)
	await _texts(chinese)
	print("CHINESE ", checks, " checks, ", failed, " failures")
	quit(int(failed > 0))
