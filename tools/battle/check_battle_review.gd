extends "res://tools/battle/check_combat_scenes.gd"


## 日版行动进入 FieldUI 的真实播放队列。记录传给字体和兵力条的数值，仍由原画布绘制。
class DisplayProbe:
	extends "res://game/ui/field_paint.gd"
	var soldiers := []
	var bars_shown := []

	func battle_label(x: int, y: int, value, pt: int, ink: Color, align: int, room: int):
		if pt == 27:
			soldiers.append(int(value))
		super.battle_label(x, y, value, pt, ink, align, room)

	func gauge(rect: Rect2, fraction: float, ink: Color, enemy := false, edge := 0., marks := 0):
		if rect.size == Vector2(ui.ui.battlefield.gauge_width, GAUGE_HEIGHT) and marks == GAUGE_MARKS:
			bars_shown.append(roundi(64. * fraction))
		super.gauge(rect, fraction, ink, enemy, edge, marks)


var canvas: DisplayProbe
var examined := 0
var heard := 0
var changes_seen := 0
var biggest := 0
var exact_hp := 0
var clips := {}
var time_rows := {}
var verbose := false


func review(v: Dictionary):
	v = Probe.presentation(v)
	var group := Probe.group_command(v)
	initialize_battle()
	v = Probe.prepare_playback(v, ui, check)
	var sfx = host.sfx
	sfx.stop_all()
	var start: int = sfx._turn
	var elapsed := 0
	var changes := []
	var times := []
	var old: Array = v.hp
	var cues := []
	var chosen := [88, 151, 223]
	if v.ticks > 350:
		chosen.append(302)
	if v.ticks > 600:
		chosen.append(532)
	var label: String = v.name
	if verbose:
		print("SCREEN ", label)
	var state := 0
	var tier: int = canvas.gauge_tier(b.sides[0])
	var quantum: int = canvas.SCALE_STEPS[tier]
	for i in 7:
		if i and b.queue.is_empty():
			break
		if not ui.play_action():
			check(not i and v.kind == "expire" and v.pages.is_empty(), "silent expiry " + label)
			break
		var ticks: int = b.playback.ticks
		check(ticks > 0, "missing playback " + label)
		var fx: int = b.effect_id()
		var first: int = b.playback.effect_begin
		var last: int = b.playback.effect_end
		var change: int = b.playback.change_at
		if group:
			check(not i and b.queue.is_empty(), "one playback " + label)
		var scheduled := 0
		var points := [0, 15, 16, ticks - 1, change - 1, change, change + 1]
		if first >= 0:
			points.append_array([first - 1, first, first + 1, last - 1, last])
		for hit in b.playback.swings:
			points.append_array([hit[1], hit[2] - 1, hit[2], hit[2] + 1])
		for edge in v.hp_frames:
			for dt in range(-4, 5):
				points.append(edge - elapsed + dt)
		for tick in ticks:
			if tick:
				ui.advance(1. / 60.)
			var now := tick + elapsed
			while scheduled < b.playback.sounds.size() and b.playback.sounds[scheduled][0] <= tick:
				var beat: int = b.playback.sounds[scheduled][1]
				var pos: int = (start + cues.size()) % sfx.VOICES
				check(sfx.players[pos].stream == sfx.clip(beat), "mixer " + str([label, now, beat]))
				cues.append([now, beat])
				scheduled += 1
			check(sfx._turn == (start + cues.size()) % sfx.VOICES, "duplicate audio " + str([label, now]))
			if not every and tick not in points and now + 1 not in chosen:
				continue
			canvas.soldiers = []
			canvas.bars_shown = []
			ui.queue_redraw()
			await RenderingServer.frame_post_draw
			visual_count += 1
			check(
				ui.playback_tick() == tick,
				(
					"timing "
					+ str(
						[
							label,
							tick,
							now,
							ui.playback_tick(),
							ticks,
							b.playback.ticks,
							ui.timer,
							ui.clock,
							ui.current.id,
							ui.fast,
							ui.on_front_line,
							ui.combat,
							ui.thunder.phase,
							ui.inn.active
						]
					)
				)
			)
			if errors > 8:
				return
			var hp: Array = canvas.soldiers
			check(
				hp.size() == 10 and canvas.bars_shown.size() == 10,
				"hud " + str([label, now, hp, canvas.bars_shown])
			)
			if hp.size() != 10 or canvas.bars_shown.size() != 10:
				return
			for slot in 10:
				var size: int = mini(64, (int(hp[slot]) + quantum - 1) / quantum)
				check(
					canvas.bars_shown[slot] == size,
					"gauge " + str([label, now, slot, size, canvas.bars_shown[slot]])
				)
			if old != hp:
				times.append(now)
				changes.append(hp)
				old = hp
			var active: int = fx if first >= 0 and tick >= first and tick < last else 0
			if active:
				clips[active] = true
			picture_effect(active, tick - first, v)
			if not v.shown.is_empty():
				while state + 1 < v.shown.size() and v.shown[state + 1][0] <= now:
					state += 1
				var mask: int = v.shown[state][1]
				for n in 10:
					var flag: bool = bool(mask & (1 << n))
					check(
						stage.units[n].visible == flag and stage.contacts[n].visible == flag,
						"silhouette " + str([label, now, n])
					)
			if now + 1 in chosen and now < v.ticks:
				capture_frame(label, now)
		check(scheduled == b.playback.sounds.size(), "all sounds " + label)
		elapsed += ticks
	check(b.inputs.is_empty() and b.errors.is_empty(), "all draws " + str([label, b.errors, b.inputs]))
	check((b.sides[0] + b.sides[1]).map(func(u): return u.hp) == v.expected_hp, "final " + label)
	var expected: Array = [v.expected_hp] if group and not v.history.is_empty() else v.history
	check(changes == expected, "displayed soldiers " + str([label, times, v.hp_frames, changes, expected]))
	if group:
		check(times == v.hp_frames, "simultaneous health " + str([label, times, v.hp_frames]))
		check(absi(elapsed - v.ticks) <= 5, "group playback length " + label)
	check(cues.map(func(x): return x[1]) == v.sounds.map(func(x): return x[1]), "mixer sequence " + label)
	var skew := 0
	for j in mini(times.size(), v.hp_frames.size()):
		var offset := absi(times[j] - v.hp_frames[j])
		if offset == 0:
			exact_hp += 1
		skew = maxi(skew, offset)
	if skew and verbose:
		print("HP ", label, " ", times, " vs ", v.hp_frames)
	time_rows[label] = [elapsed, v.ticks, times, v.hp_frames, cues, v.sounds]
	biggest = maxi(biggest, skew)
	check(skew <= 5, "health delay " + str([label, times, v.hp_frames]))
	changes_seen += changes.size()
	heard += cues.size()
	examined += 1


func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
		if arg == "--every":
			every = true
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var cases: Dictionary = Army.integers(
		JSON.parse_string(FileAccess.get_file_as_string("res://tools/fixtures/combat-scenes.json"))
	)
	for v in cases.cases:
		observed[v.name] = v
	host = load("res://game/main.tscn").instantiate()
	host.get_node("Music").settings_path = ""
	root.add_child(host)
	host.set_process(false)
	# 逐帧驱动下只接收样例输入。系统确认键会正常跳过当前战报，不能混入回放。
	host.set_process_input(false)
	host.front.xuzhou()
	host.front.change(host.front.Mode.FIELD)
	ui = host.front.field
	stage = host.front.battlefield
	ui.fight = Probe.ProbeBattle.new()
	b = ui.fight
	b.jp_orders = true
	army = Probe.ProbeArmy.new()
	army.setup()
	army.state = ui.army.state
	ui.army = army
	army.rng.seed = 612
	ui.pixel = false
	canvas = DisplayProbe.new()
	ui.paint = canvas
	canvas.setup(ui)
	verbose = "--verbose" in OS.get_cmdline_user_args()
	# 先让窗口完成初次布局和重绘，防止把启动时的额外重绘计入第 0 帧。
	await RenderingServer.frame_post_draw
	var only_groups: bool = "--groups-only" in OS.get_cmdline_user_args()
	for v in cases.cases:
		if only_groups and not Probe.group_command(v):
			continue
		await review(v)
		if errors > 8:
			break
	if not output.is_empty():
		var log := FileAccess.open(output.path_join("timeline.json"), FileAccess.WRITE)
		log.store_string(JSON.stringify(time_rows))
		log.close()
	print(
		"JP SCREEN checks=",
		checks,
		" failures=",
		errors,
		" routes=",
		examined,
		" frames=",
		visual_count,
		" sounds=",
		heard,
		" changes=",
		changes_seen,
		" hp_exact=",
		exact_hp,
		" max_hp_delay=",
		biggest,
		" captures=",
		saved,
		" clips=",
		clips.keys()
	)
	host.queue_free()
	await process_frame
	await process_frame
	quit(int(errors > 0))
