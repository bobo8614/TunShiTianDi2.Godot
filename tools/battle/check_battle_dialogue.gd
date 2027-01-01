extends SceneTree
## 所有战前与战后文本逐页检查，按关羽第一关的实际翻页流程验证头像、换人和归还指令。
const DIR := "res://build/npc-rom-audit/battle-dialogue/"
const Two = preload("res://game/story/chapter_two.gd")
const Metrics = preload("res://game/ui/dialogue_metrics.gd")
var app
var ui
var f
var c
var checks := 0
var failures := 0
var shots := false
var widest := 0.


func _initialize():
	call_deferred("run")


func check(value: bool, label: String):
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL ", label)


func press():
	var ev := InputEventKey.new()
	ev.keycode = KEY_Z
	ev.pressed = true
	app._input(ev)


func shot(name: String):
	if not shots:
		return
	f.queue_redraw()
	for i in 3:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(DIR + name + ".png") == OK, "capture " + name)


func widths(label: String, line: String):
	var rows := line.split("　")
	check(
		rows.size() in [1, 2, 3] and not line.contains("{") and not line.contains("\n"),
		label + " lines " + line
	)
	for row in rows:
		var w: float = f.get_theme_default_font().get_string_size(row, 0, -1, 30).x
		var pixel: float = (
			f.chinese.pixel_font().get_string_size(f.chinese.display(row), 0, -1, f.chinese.GRID).x
			* f.paint.TEXT_SCALE
		)
		widest = maxf(widest, maxf(w, pixel))
		check(row != "" and maxf(w, pixel) <= Metrics.CONTENT_WIDTH, label + " width " + row)


# 白色笔画至框外缘。扫描整页并排除原版边角与底部光标。
func margins(box: Rect2, label: String):
	var img := root.get_texture().get_image()
	var field_box := label.begins_with("field_")
	var scale: float = ui.box.get_global_transform().get_scale().x if field_box else ui.screen.scale.x
	var start: Vector2i = Vector2i((ui.screen.position + box.position * ui.screen.scale.x).round())
	var end: Vector2i = Vector2i((ui.screen.position + box.end * ui.screen.scale.x).round())
	var expected := Vector2i((Vector2(496, 152 if field_box else 156) * scale).round())
	var margin := roundi(24. * scale)
	check(end - start == expected, label + " fixed frame " + str(end - start))
	if field_box:
		var inset := Vector2i((ui.box.body.position * scale).round())
		var contents := Vector2i((ui.box.body.size * scale).round())
		check(
			inset == Vector2i.ONE * margin and expected - contents - inset == inset,
			label + " four equal insets"
		)
	else:
		check(start.y == roundi(ui.screen.position.y + 543. * scale), label + " portrait top")
	var rect := Rect2i(start, end - start).grow(-roundi(19 * scale))
	var lt := end
	var rb := start
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var color := img.get_pixel(x, y)
			if color.r < .65 or color.g < .65 or color.b < .65:
				continue
			lt = lt.min(Vector2i(x, y))
			rb = rb.max(Vector2i(x, y))
	var pad := [lt.x - start.x, lt.y - start.y, end.x - 1 - rb.x, end.y - 1 - rb.y]
	print(label, " LTRB=", pad)
	check(lt.x < rb.x and lt.y < rb.y, label + " visible")
	check(pad[0] == margin and pad[1] == margin, label + " top left " + str(pad))
	for value in pad:
		check(value >= margin, label + " outside text area " + str(pad))


func check_rows(pixel: bool, battle: bool):
	var tag := ("battle" if battle else "field") + ("_pixel" if pixel else "_standard")
	var frame := Rect2()
	for n in range(1, 4):
		var rows := PackedStringArray()
		for i in n:
			rows.append("颜良 施展炼火计")
		if battle:
			if not shots:
				return
			f.fight.message = "　".join(rows)
		else:
			ui.box.present("\n".join(rows), "", null)
			var full: Rect2 = ui.box.text_rect()
			if n == 1:
				frame = full
			check(full == frame, tag + " same frame for one to three lines")
			check(
				(
					ui.words.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT
					and ui.words.vertical_alignment == VERTICAL_ALIGNMENT_TOP
				),
				tag + " top-left text"
			)
			ui.words.visible_characters = 1
			ui.box.layout()
			ui.box.reveal()
			var ratio := minf(root.size.x / 768., root.size.y / 720.)
			check(
				(
					ui.box.text_rect() == full
					and (full.size * ui.screen.scale).is_equal_approx((Vector2(496, 152) * ratio).round())
				),
				"stable page size " + tag
			)
			check(
				not ui.portrait.visible and not ui.box.portrait_frame.visible,
				tag + " narration without portrait"
			)
		if not shots:
			continue
		await shot(tag + str(n))
		margins(f.paint.dialogue_rect if battle else ui.box.text_rect(), tag + str(n))
	if battle:
		return
	for speaker_line in ["军师请留步", "军师请留步\n前方有人来报", "军师请留步\n前方有人来报\n请听我一言"]:
		# 从剧情入口解析说话人、头像、换行和翻页，覆盖关羽的短句。
		ui.talking = -1
		ui.open_pages("关羽：" + speaker_line)
		check(
			(
				ui.pages.size() == 1
				and ui.words.text == speaker_line
				and ui.portrait.accessibility_name == "关羽"
				and ui.box.portrait.visible
			),
			"Guan Yu portrait and text"
		)
		var speaking: Rect2 = ui.box.text_rect()
		check(
			speaking.size == frame.size and speaking.position.y == frame.position.y,
			tag + " same size and bottom with face"
		)
		check(
			(
				ui.portrait.position.y == 0
				and (ui.portrait.size * ui.box.scale).is_equal_approx(Vector2.ONE * frame.size.y)
			),
			tag + " portrait flush with text panel"
		)
		var border = ui.box.portrait_frame
		check(
			(
				border.visible
				and border.position == ui.portrait.position
				and (border.size * border.scale).is_equal_approx(ui.portrait.size)
			),
			tag + " outer frame flush with portrait"
		)
		check(
			ui.box.find_children("*", "Label", true, false) == [ui.words],
			tag + " no second label below portrait"
		)
		for progress in [0, 1, speaker_line.length() - 1]:
			ui.words.visible_characters = progress
			ui.box.layout()
			check(
				(
					ui.box.text_rect() == speaking
					and ui.box.body.get_rect().is_equal_approx(
						Metrics.content(ui.box.get_global_transform().get_scale().x)
					)
				),
				"stable frame while typing"
			)
		ui.box.reveal()
		var suffix := tag + "_guan" + str(1 + speaker_line.count("\n"))
		check(ui.box.text_rect() == speaking, "Guan Yu same fixed rect")
		check(
			(
				ui.words.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT
				and ui.words.vertical_alignment == VERTICAL_ALIGNMENT_TOP
			),
			"Guan Yu stays top left"
		)
		if not shots:
			continue
		print(suffix, " fixed=", ui.box.text_rect(), " area=", ui.box.body.get_rect())
		await shot(suffix)
		margins(ui.box.text_rect(), suffix)
	if not shots:
		return
	for mode in ["inn", "teacher", "speaker", "price", "one"]:
		var msg: String = {
			"inn": "馆驿周围起火\n四周变成火海",
			"teacher": "诸葛亮学会了\n八卦阵",
			"speaker": "军师请留步",
			"price": "是否使用家书？",
			"one": "晚安"
		}[mode]
		ui.box.present(msg, "关羽" if mode == "speaker" else "", f.army.face(2) if mode == "speaker" else null)
		check(
			frame.size == ui.box.text_rect().size and frame.position.y == ui.box.text_rect().position.y,
			tag + " same bottom panel for " + mode
		)
		ui.box.reveal()
		await shot(tag + "_" + mode)
		margins(ui.box.text_rect(), tag + "_" + mode)
	# 非卡带的长提示按列折行分页，任何一页都不可越界或撑大底框。
	var long_line := "兵马未动粮草先行".repeat(11)
	ui.open_pages(long_line)
	check(ui.pages.size() == 3, tag + " long line pages")
	var joined := ""
	for i in ui.pages.size():
		ui.page = i
		ui.show_page()
		ui.box.reveal()
		check(ui.box.text_rect() == frame and ui.words.get_line_count() <= 3, tag + " stable continuation")
		for row in ui.words.text.split("\n"):
			joined += row
			check(row.length() <= 14, tag + " long line width")
	check(joined == long_line, tag + " no dropped character")


func run():
	shots = "--shots" in OS.get_cmdline_user_args()
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.front.field.records.folder = "user://qa_battle_dialogue"
	app.set_process(false)
	app.set_process_input(false)  # 测试只接收 press() 注入的翻页键。
	ui = app.front
	f = ui.field
	c = ui.campaign
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	f.army.reset(true)
	f.s.level = 8
	c.roster.join(7)
	c.init_chapter_two()
	c.swap_parties()
	c.set_stage(Two.Step.SLUICE)
	c.roster.join(Two.LADY)
	f.update_walk()
	app.open_map(app.by_code["00"])
	app.place_test(255, 102)
	var count := 0
	for key in c.battle_dialogue:
		for p in c.battle_record(key, 14):
			count += 1
			widths(key, p.line)
			if p.actor:
				check(
					p.actor.side in [0, 1] and p.actor.id > 0 and p.actor.id < f.army.db.generals.size(),
					key + " portrait"
				)
	check(c.battle_dialogue["156"].size() == 2, "two inn fire warnings")
	var valley: Array = c.battle_dialogue["720"]
	check(
		valley.size() == 5
		and valley[1][2].contains("放箭")
		and valley[2][2].contains("万箭齐发")
		and valley[3][2].contains("一片火海"),
		"Hulu Valley opening cues"
	)
	check(count == 346, "all localized battle pages")
	for pair in [
		["149", [157, 2, 157]],
		["15a", [160, 2, 2, 160]],
		["309", [67, 67, 2, 2, 67, 67]],
		["6bc", [18, 8, 8, 18, 18, 18]],
		["473", [0, 0, 15, 15, 3, 3]],
		["476", [0, 8, 2]],
		["170", [3, 2, 3, 2, 3, 3, 2]],
		["171", [3, 2]],
		["15e", [0, 171, 171, 136]],
		["741", [177, 177, 187, 177, 177, 187]],
		["76a", [8, 177, 2, 2, 2, 177, 177]],
		["7a1", [177, 177, 177, 177, 177, 177]]
	]:
		var ids: Array = c.battle_record(pair[0], pair[1][0]).map(func(row): return row.actor.get("id", 0))
		check(ids == pair[1], pair[0] + " multi-speaker " + str(ids))
	var expected := [
		"孔秀：有曹丞相的公文吗？",
		"没有公文，恕难放行。",
		"关羽：我与曹丞相有约，　想哪日走便哪日走。",
		"孔秀：我等从未听过　这样的约定。",
		"关羽：既然如此，　关某只好硬闯了！",
		"孔秀：哼，若吃你这一吓，　还怎么守关？",
		"来人，给我拿下！"
	]
	for pixel in [false, true]:
		f.pixel = pixel
		ui.change(ui.Mode.TALK)
		await check_rows(pixel, false)
		# 固定普通开局，避免孔秀随机抢先行动影响末页后菜单检查。
		f.army.rng.seed = 0x901
		f.begin_combat(9)
		var original: String = f.fight.message
		f.advance(4.)
		await check_rows(pixel, true)
		f.fight.message = original
		for i in expected.size():
			check(f.current.id == "battle_text" and f.fight.story_page, "page " + str(i))
			check(f.fight.message == expected[i], "Kong Xiu " + str(i) + " " + f.fight.message)
			var side := 0 if i in [2, 4] else 1
			check(f.fight.actor == {"id": 156 if side else 2, "side": side}, "portrait " + str(i))
			var tag := ("pixel" if pixel else "standard") + str(i + 1)
			f.advance(4.)
			await shot(tag)
			if shots:
				margins(f.paint.dialogue_rect, tag)
			press()
		check(
			f.current.id == "battle" and not f.fight.story_page and f.fight.actor.is_empty(),
			"command menu after page seven"
		)
	print(
		"BATTLE DIALOGUE ",
		count,
		" pages, max width ",
		widest,
		"/",
		Metrics.CONTENT_WIDTH,
		", ",
		checks,
		" checks, ",
		failures,
		" failures"
	)
	quit(int(failures > 0))
