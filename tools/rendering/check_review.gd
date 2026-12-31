extends "res://tools/check_chapter_four.gd"
## 检查真实输入、重复对白和满编存档，并在复用原事件链的情况下截取过场。
var output := "res://build/review_render/"


func shot(tag: String):
	if DisplayServer.get_name() == "headless":
		return
	for i in 6:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output + tag + ".png") == OK, tag)


func run():
	AudioServer.set_bus_mute(0, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	c = ui.campaign
	f = ui.field
	army = f.army
	f.records.folder = "user://review_" + str(OS.get_process_id())
	await process_frame
	c.new_game()
	f.encounters = false
	f.fast_text = true
	warp("00", 304, 218)
	app.gate_delay = 0.
	app.walk(Vector2.DOWN, 5. / 60., 1)
	key(KEY_X)
	check(not ui.busy() and ui.pending_field_key != 0, "buffered final three ticks")
	app.walk(Vector2.ZERO, 3. / 60., 1)
	check(
		ui.mode == ui.Mode.COMMAND and f.current.id == "root" and ui.pending_field_key == 0,
		"single buffered menu"
	)
	f.close()
	c.say(c.text_for("102"))
	check(ui.words.visible_characters == ui.words.text.length(), "instant text still works")
	var first_page: String = ui.pages[0]
	var fields_before: Array = f.s.keys()
	pages()
	check(f.s.keys() == fields_before, "no state added by dialogue")
	f.fast_text = false
	c.say(c.text_for("102"))
	check(
		ui.pages[0] == first_page and ui.words.visible_characters == 0,
		"repeated dialogue starts at first character"
	)
	ui.advance(.06)
	check(ui.words.visible_characters == 1 and ui.words.text.length() > 1, "repeated dialogue types normally")
	key(KEY_Z)
	check(
		ui.page == 0 and ui.words.visible_characters == ui.words.text.length(),
		"confirm still reveals current page"
	)
	pages()
	var expected: Dictionary = f.records.snapshot().state.duplicate(true)
	check(f.records.write(2) and f.records.restore(2), "round trip before repeat")
	check(f.s.steps == expected.steps, "loading a save does not restart the encounter grace period")
	c.say(c.text_for("102"))
	check(ui.pages[0] == first_page and ui.words.visible_characters == 0, "repeat after load starts at zero")
	pages()
	check(f.records.write(3), "save repeated dialogue")
	var actual: Dictionary = f.records.read(3).state
	check(actual == expected, "no history or flag added by repeat")
	f.open_commands()
	f.current.pos = f.current.rows.find("设置")
	key(KEY_Z)
	check(
		f.current.id == "config" and f.current.rows == ["常用设置", "画面设置", "游戏辅助", "按键映射", "游戏难度", "返回标题界面"],
		"field settings"
	)
	check(f.CONFIG_HELP.size() == f.current.rows.size(), "one hint per group")
	key(KEY_UP)
	check(f.current.pos == 5, "wrap from first to last")
	key(KEY_DOWN)
	check(f.current.pos == 0, "wrap from last to first")
	await shot("settings")
	f.close()
	f.fast_text = true
	inject([2, 3, 7, 8, 9, 11, 12], 30)
	f.s.chapter = 4
	f.s.flags.chapter_four = Step.WIND
	warp("01", 304, 218)
	f.update_walk()
	f.open_commands()
	await shot("overview")
	f.close()
	check(f.records.write(1) and f.records.write(1), "eight officers")
	var file := FileAccess.open(f.records.path(1), FileAccess.WRITE)
	file.store_string("corrupt")
	file.close()
	check(f.records.read(1).get("from_backup", false), "backup label")
	f.start()
	f.record_panel(false)
	await shot("records_full")
	f.close()
	check(f.records.restore(1), "restore backup")
	f.s.flags.chapter_four = Step.HUARONG
	f.s.flags.chain_done = true
	c.roster.deploy_wu()
	c.roster.temporary_party([3])
	c.run(c.Four.after_battle(c.step, 31, "win"))
	var seen := {}
	for i in 160:
		if ui.mode == ui.Mode.APPROACH:
			approach()
		if ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == 32:
			ui.advance(66. / 60.)
			ui.advance(69. / 60.)
			await shot("intercept")
			for talk_index in 18:
				check(f.combat and f.current.id == "battle_text", "Huarong battle dialogue")
				key(KEY_Z)
			continue
		if ui.mode != ui.Mode.TALK:
			break
		check(ui.words.get_line_count() <= 3, "dialogue fits in three rows")
		var tag: String = app.people.cue
		if tag == "trial" and ui.pages[0].begins_with("诸葛亮忙"):
			tag = "trial_close"
		if tag and not seen.has(tag):
			seen[tag] = true
			await shot(tag)
			if tag == "trial":
				for pixel in [true, false]:
					f.pixel = pixel
					ui.box.layout()
					var panel: Rect2 = ui.box.text_rect()
					var inner: Vector2 = panel.size / ui.box.scale
					check(
						inner.is_equal_approx(
							ui.box.Metrics.snap(
								Vector2(496, 152), ui.box.get_global_transform().get_scale().x
							)
						),
						"fixed dialogue"
					)
					check(
						ui.box.body.position.is_equal_approx((inner - ui.box.body.size) * .5), "four insets"
					)
					if pixel:
						await shot("trial_pixel")
		key(KEY_Z)
	check(f.s.chapter == 5 and c.code == "50" and f.s.flags.law_done, "trial finished")
	check(not ui.busy() and app.people.cue == "" and app.party_member_visible(0), "party restored")
	await shot("after_trial")
	app.backtrack()
	check(c.code == "38" and app.valid(app.pos), "exit Jiangxia hall")
	app.backtrack()
	check(c.code in ["00", "01"] and app.valid(app.pos), "exit Jiangxia town")
	print("REVIEW ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
