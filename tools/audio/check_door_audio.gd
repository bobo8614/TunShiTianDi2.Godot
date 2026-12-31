extends "res://tools/check_chapter_one.gd"


## 在启动、读盘和复归过程中检查实际入队的音频流。音效版本切换后重跑。
func count_doors(since: int) -> int:
	var fx = app.sfx
	var count := 0
	while since != fx._turn:
		if fx.players[since].stream == fx.clip(fx.TRAVEL):
			count += 1
		since = (since + 1) % fx.VOICES
	return count


func game(enhanced: bool):
	var fx = app.sfx
	app.bgm.set_versions(false, enhanced)
	ui.home()
	var slot: int = fx._turn
	if enhanced:
		key(KEY_Z)
		check(f.current.id == "confirm" and f.current.title == "重新开始游戏？", "restart confirmation")
		key(KEY_DOWN)
		key(KEY_Z)
	else:
		key(KEY_Z)
	check(ui.title_screen.difficulty_cursor == 0, "easy selected")
	key(KEY_Z)
	check(ui.mode == ui.Mode.PROLOGUE and app.sfx.stereo == enhanced, "direct opening keeps sound effects")
	slot = fx._turn
	preload("res://tools/support/dialogue_steps.gd").opening(ui)
	check(ui.mode == ui.Mode.TALK and ui.portrait.accessibility_name == "皇帝", "start with audience")
	preload("res://tools/support/dialogue_steps.gd").talk(ui)
	check(c.code == "0D" and ui.mode == ui.Mode.FIELD and cell() == Vector2i(7, 6), "new game")
	check(count_doors(slot) == 0, "new game no door")
	if failures:
		return
	check(app.history.size() == 2, "initial return stack " + str(app.history))
	var saved := bool(f.records.write(1))
	check(saved, "save initial hall " + f.records.save_error + " dest " + str(app.dest))
	# 大殿南墙为返回格。试走出、重入同一扇门。
	app.place_test(7, 29)
	slot = fx._turn
	app.walk(Vector2.DOWN, app.step_seconds(), 1)
	check(c.code == "02" and count_doors(slot) == 1, "one exit")
	if failures:
		return
	app.place_test(10, 15)
	slot = fx._turn
	app.walk(Vector2.UP, app.step_seconds(), 1)
	check(c.code == "0D" and count_doors(slot) == 1, "one entry")
	ui.home()
	slot = fx._turn
	key(KEY_X)
	check(ui.mode == ui.Mode.FIELD and count_doors(slot) == 0, "back from title")
	for home in [true, false]:
		if home:
			ui.home()
			key(KEY_DOWN)
			key(KEY_Z)
		else:
			f.start()
			f.record_panel(false, false)
		check(f.current.id == "slots", "choose save")
		f.current.pos = 0
		key(KEY_Z)
		check(f.current.id == "confirm", "confirm load")
		key(KEY_DOWN)
		slot = fx._turn
		key(KEY_Z)
		check(count_doors(slot) == 0, "no door when loading")
		check(
			fx._turn == (slot + 1) % fx.VOICES and fx.players[slot].stream == fx.clip(fx.CONFIRM),
			"menu confirmation retained"
		)
		check(
			(
				ui.mode == ui.Mode.FIELD
				and c.code == "0D"
				and cell() == Vector2i(7, 6)
				and app.history.size() == 2
			),
			"restored hall"
		)
	slot = fx._turn
	c.return_after_defeat()
	check(c.code == "0D" and count_doors(slot) == 0, "respawn")
	c.transfer_party(["50", Vector2i(23, 6), "38", Vector2i(14, 14), Vector2i(247, 202)])
	check(c.code == "50" and count_doors(slot) == 0, "scripted transfer")
	ui.title()
	check(count_doors(slot) == 0, "title")
	print("DOOR SFX enhanced=", enhanced, " confirmations retained, entries=1 exits=1")


func run():
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	c = ui.campaign
	f = ui.field
	army = f.army
	f.prefs = "user://audio_door.cfg"
	f.records.folder = "user://audio_door_" + str(Time.get_unix_time_from_system())
	f.encounters = false
	await process_frame
	game(false)
	if not failures:
		game(true)
	print("DOOR AUDIO ", checks, " checks, ", failures, " failures")
	app.queue_free()
	await process_frame
	quit(int(failures > 0))
