extends SceneTree
## Godot --path . --script res://tools/benchmarks/benchmark_loads.gd
## 用程序生成的存档走真实的标题和读档入口。CPU 耗时与首帧绘制耗时分开记录。

const ROUTE := [
	"02", "00", "02", "0D", "02", "0D", "00", "01", "0B", "09", "12", "55", "65", "05", "0C", "02", "0D"
]
var game
var ui
var field
var render := false
var results: Array[Dictionary] = []
var failures := 0


func _initialize():
	call_deferred("run")


func key(code: Key):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	game._input(event)


func verify(ok: bool, label: String):
	if not ok:
		failures += 1
		printerr("FAILED ", label)


func record(label: String, start: int):
	var end := Time.get_ticks_usec()
	if render:
		await RenderingServer.frame_post_draw
	var row := {
		"phase": label,
		"cpu_ms": (end - start) / 1000.,
		"frame_ms": (Time.get_ticks_usec() - start) / 1000.,
		"ram_mb": roundi(OS.get_static_memory_usage() / 1048576.),
		"textures_mb": roundi(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.),
		"nodes": get_node_count(),
	}
	results.append(row)
	print("LOAD ", JSON.stringify(row))
	if render:
		await process_frame


# --idle-ms=3000 以相同的停留时间比较两个版本；--preload 等待所有后台任务并记录峰值。
func title_wait():
	var rest := 0
	var until_ready: bool = "--preload" in OS.get_cmdline_user_args() and "map_library" in game
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--idle-ms="):
			rest = int(arg.get_slice("=", 1))
	var start := Time.get_ticks_msec()
	var peak := 0
	var frames := 0
	while true:
		var elapsed := Time.get_ticks_msec() - start
		var state := Vector2i.ZERO
		if "map_library" in game:
			state = game.map_library.progress()
		if elapsed >= rest and (not until_ready or state.x == state.y):
			print(
				"PRELOAD ",
				state.x,
				"/",
				state.y,
				" in ",
				elapsed,
				" ms, ",
				frames,
				" frames, longest ",
				peak,
				" ms, RAM ",
				roundi(OS.get_static_memory_usage() / 1048576.),
				" MiB"
			)
			break
		if elapsed > 60000:
			verify(false, "preload timed out")
			break
		var tick := Time.get_ticks_msec()
		if render:
			await process_frame
		else:
			OS.delay_msec(5)
		peak = maxi(peak, Time.get_ticks_msec() - tick)
		frames += 1


func run():
	render = DisplayServer.get_name() != "headless"
	AudioServer.set_bus_mute(0, true)
	var started := Time.get_ticks_usec()
	var scene := load("res://game/main.tscn") as PackedScene
	var loaded := Time.get_ticks_usec()
	game = scene.instantiate()
	game.get_node("Music").settings_path = ""
	var instanced := Time.get_ticks_usec()
	root.add_child(game)
	game.set_process(false)
	ui = game.front
	field = ui.field
	field.records.folder = "user://benchmark_%d_%d" % [OS.get_process_id(), started]
	print(
		"INIT ",
		JSON.stringify(
			{
				"load_ms": (loaded - started) / 1000.,
				"instantiate_ms": (instanced - loaded) / 1000.,
				"ready_ms": (Time.get_ticks_usec() - instanced) / 1000.
			}
		)
	)
	await record("title", started)
	verify(ui.mode == ui.Mode.TITLE, "title")
	await title_wait()
	ui.advance(2.)
	verify(ui.mode == ui.Mode.MENU, "menu after sword")
	started = Time.get_ticks_usec()
	key(KEY_ENTER)
	verify(ui.title_screen.difficulty_cursor == 0, "difficulty")
	key(KEY_ENTER)
	await record("prologue", started)
	verify(ui.mode == ui.Mode.PROLOGUE, "opening")
	started = Time.get_ticks_usec()
	ui.title_screen.opening.finish()  # 只计入最后一页结束到进入大殿的耗时。
	await record("new_game", started)
	verify(ui.mode == ui.Mode.TALK and ui.portrait.accessibility_name == "皇帝", "palace audience")
	preload("res://tools/support/dialogue_steps.gd").talk(ui)
	verify(
		ui.mode == ui.Mode.FIELD and game.maps[game.index].code == "0D" and game.history.size() == 2,
		"palace and return route"
	)
	verify(field.records.write(1), "save palace")
	for cycle in 2:
		for i in ROUTE.size():
			var code: String = ROUTE[i]
			started = Time.get_ticks_usec()
			game.open_map(game.by_code[code])
			await record("map/%d/%02d/%s" % [cycle, i, code], started)
			verify(game.maps[game.index].code == code, code)
			if cycle == 0 and i < 2:
				verify(field.records.write(i + 2), "save " + code)
	for slot in range(4, 16):
		verify(field.records.write(slot), "write slot %d" % slot)
	for slot in [1, 2, 3, 1, 2, 3]:
		ui.home()
		started = Time.get_ticks_usec()
		key(KEY_L)
		await record("list/%d" % slot, started)
		verify(field.current.id == "slots", "load panel")
		field.current.pos = slot - 1
		key(KEY_Z)
		verify(field.current.id == "confirm", "load confirmation")
		key(KEY_DOWN)
		started = Time.get_ticks_usec()
		key(KEY_Z)
		await record("restore/%d" % slot, started)
		verify(
			ui.mode == ui.Mode.FIELD and game.maps[game.index].code == ["0D", "02", "00"][slot - 1],
			"restored %d" % slot
		)
	started = Time.get_ticks_usec()
	for i in 120:
		game.refresh()
	await record("refresh_120", started)
	for slot in range(1, 16):
		verify(field.records.erase(slot), "clean test slot")
	if "map_library" in game:
		print(
			"CACHE ",
			game.map_library.hits,
			" hits, ",
			game.map_library.misses,
			" misses, big textures ",
			roundi(game.map_library.textures.bytes / 1048576.),
			" MiB"
		)
	game.queue_free()
	await process_frame
	await process_frame
	print("LOAD CHECKS ", results.size(), " rows, ", failures, " failures")
	quit(int(failures > 0))
