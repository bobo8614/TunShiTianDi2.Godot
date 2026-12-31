extends SceneTree
## 以真实入口验证从首帧到主菜单、序章及首个场景的交接。使用隔离的用户目录。
var started := 0
var output := ""
var frames := {}
var publisher_frames := {}
var sword := false
var menu := false
var attached := false
var music: AudioStreamPlayer
var flags := OS.get_cmdline_user_args()


func _initialize() -> void:
	run.call_deferred()


func key(node: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	node._input(event)


func snap(label: String) -> void:
	if not output.is_empty():
		root.get_texture().get_image().save_png(output.path_join(label + ".png"))


func inspect_startup(boot, elapsed: float) -> bool:
	if "--fast" in flags and boot.touch and not menu:
		menu = true
		music = boot.bgm
		for code in [KEY_ENTER, KEY_ENTER, KEY_ENTER, KEY_ESCAPE]:
			key(boot, code)
		return true
	if boot._publisher:
		if boot.art.visible or (boot.bgm and boot.bgm.playing):
			printerr("Title or menu music started over the publisher card")
			quit(1)
			return false
		var tick: float = boot._publisher_ticks
		var stage := "begin"
		if tick >= boot.PUBLISHER_DARK:
			stage = "dark"
		elif tick >= (boot.PUBLISHER_DIM + boot.PUBLISHER_DARK) * .5:
			stage = "out"
		elif tick >= boot.PUBLISHER_FULL:
			stage = "full"
		elif tick >= boot.PUBLISHER_FULL * .5:
			stage = "in"
		if not publisher_frames.has(stage):
			publisher_frames[stage] = tick
			print("PUBLISHER ", stage, " ", tick, " ticks, ", elapsed, " ms")
			snap("publisher-" + stage)
		if "--close-publisher" in flags and boot.touch:
			print("CLOSE DURING PUBLISHER")
			quit()
			return false
		return true
	if boot.phase == boot.Phase.INTRO:
		if not publisher_frames.has_all(["in", "full", "out"]) or not boot.art.visible:
			printerr("Missing publisher fade or title ", publisher_frames)
			quit(1)
			return false
		# 跟踪四个显色节点和每个飞剑逻辑帧，不依赖纹理的存储方式。
		var tick := floori(boot.art.ticks)
		var frame: int = (
			mini(3, floori(tick / 10.)) if tick < boot.art.DRAW_TICK else 4 + tick - boot.art.DRAW_TICK
		)
		if not frames.has(frame):
			frames[frame] = true
			if frame < 4:
				print("REVEAL ", frame, " ", elapsed, " ms")
			snap("title-%02d" % frame)
		if frame == 1 and "--close-reveal" in flags:
			print("CLOSE DURING REVEAL")
			quit()
			return false
		if frame == 12 and "--close-sword" in flags:
			print("CLOSE DURING SWORD")
			quit()
			return false
		if frame == 40 and not sword:
			sword = frames.size() == 41 and boot.sfx._turn == 1 and not boot.bgm.playing
			print("SWORD ", frames.size(), " frames, ", elapsed, " ms")
		return true
	if not menu:
		if not sword or boot.phase != boot.Phase.MENU or boot.bgm.current_track != 0:
			printerr("Missing sword frame, cue or menu music ", frames.keys())
			quit(1)
			return false
		menu = true
		music = boot.bgm
		print("MENU_MS ", elapsed)
		snap("first-menu")
		if "--play" in flags:
			key(boot, KEY_ENTER)
			key(boot, KEY_ENTER)
		elif "--settings" in flags:
			key(boot, KEY_UP)
			key(boot, KEY_UP)
			key(boot, KEY_ENTER)
		elif "--load" in flags:
			key(boot, KEY_DOWN)
			key(boot, KEY_ENTER)
		elif "--cancel-load" in flags:
			key(boot, KEY_DOWN)
			key(boot, KEY_ENTER)
			key(boot, KEY_X)
			key(boot, KEY_UP)
			key(boot, KEY_ENTER)
			key(boot, KEY_ENTER)
		elif "--cursor" in flags:
			key(boot, KEY_DOWN)
	return true


func verify_action(game) -> bool:
	var ui = game.front
	if "--fast" in flags:
		return (
			ui.mode == ui.Mode.PROLOGUE
			and ui.title_screen.opening.row == 0
			and game.bgm.current_track == 0x0e
		)
	if "--play" in flags or "--cancel-load" in flags:
		return (
			ui.mode == ui.Mode.PROLOGUE
			and game.bgm.current_track == 0x0e
			and not ui.title_screen.opening.on_finish.is_null()
		)
	if "--settings" in flags:
		return (
			ui.mode == ui.Mode.COMMAND
			and ui.field.home_load
			and ui.field.current.rows == ["常用设置", "画面设置", "按键映射", "游戏难度"]
		)
	if "--load" in flags:
		return ui.mode == ui.Mode.COMMAND and ui.field.current.id == "slots"
	return (
		ui.mode == ui.Mode.MENU
		and ui.title_screen.visible
		and not ui.art.visible
		and ui.title_screen.cursor == int("--cursor" in flags)
	)


func run() -> void:
	AudioServer.set_bus_mute(0, true)
	for option in flags:
		if option.begins_with("--output="):
			output = option.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	started = Time.get_ticks_usec()
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	var render := DisplayServer.get_name() != "headless"
	while Time.get_ticks_usec() - started < 90_000_000:
		await process_frame
		if render:
			await RenderingServer.frame_post_draw
		if current_scene == null:
			continue
		var ms := (Time.get_ticks_usec() - started) / 1000.
		if current_scene.name == &"Startup":
			if frames.is_empty() and publisher_frames.is_empty() and not menu:
				print("STARTUP Startup ", ms, " ms")
			if not inspect_startup(current_scene, ms):
				return
			continue
		var game = current_scene
		if not "front" in game:
			printerr("Unexpected scene ", game.name)
			quit(1)
			return
		if not attached:
			attached = true
			print("STARTUP Adventure ", ms, " ms")
			if render and (not menu or game.bgm != music or not verify_action(game)):
				printerr("Handoff failed ", flags, " mode ", game.front.mode)
				quit(1)
				return
			if "--fast" in flags:
				print("FAST PROLOGUE ", game.front.title_screen.opening.row)
			snap("handoff")
		if not render and game.front.mode == game.front.Mode.TITLE:
			continue
		if "--full" in flags:
			var progress: Vector2i = game.map_library.progress()
			if progress.y != game.maps.size() - 1:
				printerr("Missing background jobs ", progress)
				quit(1)
				return
			if progress.x != progress.y:
				continue
		if "--battle" in flags:
			var stage = game.front.battlefield
			if (
				stage.BACKGROUNDS.size() != 8
				or stage.tactics.clips.size() != 6
				or stage.fire.frames.size() != 26
				or not stage.strike.texture
			):
				continue
			print(
				"BATTLE READY ",
				stage.BACKGROUNDS.size(),
				" ",
				stage.tactics.clips.size(),
				" ",
				stage.fire.frames.size()
			)
		snap("title")
		print(
			"BOOT OK ",
			ProjectSettings.get_setting("application/config/version"),
			" ",
			game.get_window().title,
			" maps ",
			game.map_library.progress()
		)
		game.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		await process_frame
		quit()
		return
	printerr("Startup timed out ", flags)
	quit(1)
