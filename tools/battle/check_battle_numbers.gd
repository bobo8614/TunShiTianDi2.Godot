extends SceneTree
## 从实际播放队列检查普通攻击、连击、总攻和群体补兵。--output=目录 另存实拍。
const Paint = preload("res://game/battle/battle_paint.gd")
var host
var ui
var b
var army
var stage
var output := ""
var failures := 0
var frame := 0


class Meter:
	extends "res://game/ui/field_paint.gd"
	var observed := {}
	var errors := []
	var columns := {}
	var nearest := {}

	func _draw_numbers(view: BattleFrame) -> void:
		columns.clear()
		nearest.clear()
		super._draw_numbers(view)
		for gap in nearest.values():
			if gap < 35 or gap > 42:
				errors.append(["too far from front target", gap])

	func _draw_damage_number(x: int, y: float, room: int, align: int, entry: BattleNumber, alpha: float):
		var stage = ui.ui.battlefield
		var slot := _battle_frame.numbers.find(entry)
		var row := slot % 5
		var left: Control = stage.units[row]
		var right: Control = stage.units[row + 5]
		var left_edge := left.position.x + left.pivot_offset.x + 24.
		var right_edge := right.position.x + right.pivot_offset.x - 24.
		var kind := entry.notice if entry.notice else ("heal" if entry.delta > 0 else "hit")
		var edge := x if align == 0 else x + room
		var gap := (edge - entry.center) * (1 if slot < 5 else -1)
		nearest[align] = mini(nearest.get(align, gap), gap)
		if columns.has(align):
			observed["column"] = true
			if columns[align] != edge:
				errors.append(["different columns", slot, columns[align], edge])
		columns[align] = edge
		if (left.visible and x < left_edge) or (right.visible and x + room > right_edge):
			errors.append([kind, slot, x, room, left_edge, right_edge])
		var middle: int = stage.row_y(row) + 24 - stage.head_extra / 2
		if align != (0 if slot < 5 else 2) or absf(y - middle) > (12. if entry.notice else 0.):
			errors.append([kind, slot, align, y])
		observed[kind] = true
		super._draw_damage_number(x, y, room, align, entry, alpha)


func _initialize():
	run.call_deferred()


func check(ok: bool, label: String):
	if not ok:
		printerr("FAIL ", label)
		failures += 1


func setup():
	army.reset()
	army.state.level = 50
	army.state.order = [1, 2, 3, 4, 5]
	army.state.advisor = 8
	army.state.tp = 200
	for id in army.state.order:
		army.state.members[str(id)] = {"hp": army.maximum(id), "bag": []}
	ui.begin_combat(123)
	b.set_form(1, 0)
	ui.pages.clear()
	ui.go("play", "", [], Callable())
	ui.fast = false
	ui.rush = false
	ui.stopping_rush = false


func action(healing: bool, twice: bool, rush: bool, capture: bool):
	setup()
	army.rng.seed = 690
	var actor: Dictionary = b.sides[0][0]
	var enemy: Dictionary = b.sides[1][0]
	if healing:
		for target in b.sides[0]:
			b.set_hp(target, 1)
		b.queue = [{"unit": actor, "cmd": b.choice("spell", b.targets(0, "spell", 20).units.back(), 20)}]
	else:
		actor.weaponId = 0x3b if twice else 0
		actor.ap = 1 if twice else 90
		b.queue = [{"unit": actor, "cmd": b.choice("hit", enemy)}]
	check(ui.play_action(), "real action")
	ui.rush = rush
	ui.timer = ui.action_duration()
	var changes: Dictionary = b.changes.duplicate()
	var before := []
	for side in b.sides:
		for unit in side:
			before.append(unit.hp)
	var hits := {}
	var healing_samples := 0
	var start := frame
	var first_tick: int = b.playback.change_at if healing else b.playback.swings[0][2]
	var steps := ceili(ui.timer * 60.)
	var duration: float = ui.timer
	var samples := 0
	var recording := capture and not output.is_empty()
	for step in steps:
		ui.timer = duration - step / 60.
		var tick: int = ui.playback_tick()
		ui.clock = step / 60.
		if not rush and (tick < first_tick - (30 if healing else 84) or tick > first_tick + 58) and not twice:
			continue
		# 截图时让场景光照跟随播放帧，便于不同机器和不同版本逐帧对照。
		if recording:
			stage.light.set_shader_parameter("scenery_seconds", ui.clock)
		ui.queue_redraw()
		await RenderingServer.frame_post_draw
		var strike = stage.strike
		if not healing and strike.damage > 0:
			if not hits.has(strike.index):
				hits[strike.index] = []
			hits[strike.index].append(strike.number_progress)
		if healing and tick >= first_tick and tick < first_tick + 30:
			healing_samples += 1
		if recording:
			var img := root.get_texture().get_image()
			check(img.save_png(output.path_join("frame-%03d.png" % frame)) == OK, "record")
			if tick == first_tick + (12 if healing else 8):
				img.save_png(output.path_join("healing.png" if healing else "damage.png"))
			frame += 1
		samples += 1
	if recording:
		stage.light.set_shader_parameter("scenery_seconds", -1.)
	var after := []
	for side in b.sides:
		for unit in side:
			after.append(unit.hp)
	check(before == after and changes == b.changes, "paint leaves HP and results unchanged")
	if healing:
		check(changes.size() == 5 and changes.values().all(func(n): return n > 0), "five recoveries")
		check(healing_samples > 0, "healing visible")
	else:
		check(hits.size() == (2 if twice else 1), "one animation per hit")
		for series: Array in hits.values():
			check(series.size() >= 2 and series.back() > series.front(), "damage visible over time")
	print(
		"NUMBERS heal=",
		healing,
		" double=",
		twice,
		" rush=",
		rush,
		" start=",
		start,
		" samples=",
		samples,
		" changes=",
		changes,
		" hits=",
		hits.size()
	)


# 在同一套实战队列里验证受击震屏。用日版 $AB33–$AB42 的实际位置作期望值。
func check_screen_shift(action_name: String, rush := false, quick := false, spell_id := 0):
	setup()
	army.rng.seed = 690
	var caster: Dictionary = b.sides[1][0]
	var target: Dictionary = b.sides[0][0]
	caster.ap = 55
	caster.iq = 255
	caster.sp = 255
	target.iq = 1
	var skill := spell_id
	match action_name:
		"double":
			b.buffs[1].form = 2
			b.buffs[0].form = 3
		"miss":
			b.fixed = 48
		"ward":
			b.buffs[0][32] = true
		"spell":
			if skill == 47:
				b.terrain = 0
		"reflected", "blocked":
			skill = 5
			if action_name == "reflected":
				target.status[46] = true
			else:
				b.buffs[0][33] = true
		"group", "group-full", "group-miss", "group-reflect":
			skill = 5
			if action_name == "group-miss":
				army.rng.seed = 2
				caster.iq = 1
			if action_name != "group":
				for ally in b.sides[0]:
					ally.iq = 255 if action_name == "group-miss" else 1
			if action_name == "group-reflect":
				b.sides[0][1].status[46] = true
			target = b.targets(0, "spell", skill).units.back()
		"heal":
			skill = 20
			target = caster
			b.set_hp(target, 1)
		"outgoing":
			caster = b.sides[0][0]
			target = b.sides[1][0]
	var command: Dictionary = b.choice("spell", target, skill) if skill else b.choice("hit", target)
	b.queue = [{"unit": caster, "cmd": command}]
	ui.rush = rush
	ui.fast = quick
	check(ui.play_action(), "action " + action_name)
	var duration: float = ui.action_duration()
	var state: int = army.rng.state
	var changes: Dictionary = b.changes.duplicate()
	var should_move := (
		skill != 35 and action_name not in ["outgoing", "miss", "ward", "blocked", "heal", "group-miss"]
	)
	var group := action_name.begins_with("group")
	if group:
		var victims := {"group": 3, "group-full": 5, "group-miss": 0, "group-reflect": 5}
		check(changes.size() == victims[action_name], "actual victims " + action_name)
		check((5 in changes) == (action_name == "group-reflect"), "actual recipient of reflection")
	var label := action_name + str(skill)
	var path := [Vector2i(-3, 0), Vector2i(-3, 3), Vector2i(0, 3), Vector2i.ZERO]
	var poses := 0
	var last := Vector2i.ZERO
	var first := -1
	var hold := 1 if quick else (2 if rush else 4)
	var base: Vector2 = stage.formation.position
	var touch: Transform2D = host.front.touch.transform
	var still := []
	for tick in ceili(duration * 60.):
		ui.timer = duration - tick / 60.
		var move: Vector2i = b.playback.screen_shift(ui.timer, duration, ui._pace_motion(), rush, quick)
		if group and should_move:
			var age: int = ui.playback_tick() - b.playback.spell_impact
			if age >= -1 and age < 8:
				ui.queue_redraw()
				await RenderingServer.frame_post_draw
				check(move == Vector2i.ZERO, "body before screen " + action_name)
				if age < 0:
					still = stage.units.map(func(unit): return unit.position.x)
				else:
					var dx := 0 if age == 7 else (6 if age % 2 == 0 else -6)
					for i in stage.units.size():
						var shift: float = stage.units[i].position.x - still[i]
						check(
							shift == (dx if i in changes else 0),
							"simultaneous recoil " + str([action_name, age, i])
						)
			elif age == 8:
				check(move == path[0], "one shared start " + action_name)
		if move == last:
			continue
		if poses % 8 == 0:
			first = tick
		check(move == path[poses % 4] and tick == first + poses % 8 * hold, "FC hit path " + label)
		if not ui.hit_shake or (action_name == "hit" or skill in [5, 10, 15, 47]) and not rush and not quick:
			ui.queue_redraw()
			await RenderingServer.frame_post_draw
			var scale: Vector2 = host.front.screen.scale
			var offset := (Vector2(move) * 3. * scale).round() if ui.hit_shake else Vector2.ZERO
			var sky: Vector2 = stage.light.get_shader_parameter("hit_uv") * stage.size
			check(
				sky.is_equal_approx(offset) and stage.formation.position == base + offset,
				"scenery and troops"
			)
			check(
				(ui.position * scale).is_equal_approx(offset) and host.front.touch.transform == touch,
				"HUD and touch"
			)
		last = move
		poses += 1
	var expected := 16 if action_name == "double" else 8
	check(
		poses in [expected - 1, expected] if should_move else poses == 0,
		"shock count " + label + " " + str(poses)
	)
	check(army.rng.state == state and b.changes == changes, "no second resolution " + action_name)
	ui.battle_root()
	await RenderingServer.frame_post_draw
	check(ui.position == Vector2.ZERO and stage.formation.position == base, "rest on command screen")


func check_rush_text(miss: bool):
	setup()
	army.rng.seed = 690
	var actor: Dictionary = b.sides[0][2]
	var target: Dictionary = b.sides[1][2]
	if miss:
		b.fixed = 48
		actor = b.sides[1][0]
		target = b.sides[0][0]
		actor.ap = 55
		actor.iq = 255
		actor.sp = 255
		target.iq = 1
	b.queue = [{"unit": actor, "cmd": b.choice("hit", target)}]
	ui.rush = true
	ui.fast = true
	check(ui.play_action(), "fast rush")
	var duration: float = ui.action_duration()
	var slot: int = target.side * 5 + target.slot
	var view = ui.paint._battle_frame
	var seen := false
	for step in ceili(duration * 60.):
		ui.timer = duration - step / 60.
		ui.clock += 1. / 60.
		ui.queue_redraw()
		await RenderingServer.frame_post_draw
		if view.fresh & (1 << slot):
			seen = true
			var entry = view.numbers[slot]
			check(entry.notice == "未命中" if miss else entry.delta < 0, "actual result on target")
			break
	check(seen, "quick rush text visible " + str(miss))
	# 直接读下一招开头，保留读数但不能阻塞新动作。
	ui.timer = duration
	for dt in [.1, .08]:
		ui.clock += dt
		ui.queue_redraw()
		await RenderingServer.frame_post_draw
		check(bool(view.visible_numbers & (1 << slot)) == (dt == .1), "rush hold and expiry")
	ui.battle_root()
	await RenderingServer.frame_post_draw
	check(view.visible_numbers == 0, "no old text after rush")


func run():
	for option in OS.get_cmdline_user_args():
		if option.begins_with("--output="):
			output = option.trim_prefix("--output=")
	if not output.is_empty() and not await preload("res://tools/support/full_hd_capture.gd").prepare(root, output):
		quit(1)
		return
	AudioServer.set_bus_mute(0, true)
	check(
		Paint.DAMAGE_INK.r > Paint.DAMAGE_INK.g and Paint.RECOVERY_INK.g > Paint.RECOVERY_INK.r,
		"red and green"
	)
	host = load("res://game/main.tscn").instantiate()
	host.get_node("Music").settings_path = ""
	root.add_child(host)
	host.set_process(false)
	host.front.xuzhou()
	host.front.change(host.front.Mode.FIELD)
	ui = host.front.field
	ui.paint = Meter.new()
	ui.paint.setup(ui)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://battle_motion/records"))
	ui.records.folder = "user://battle_motion/records"
	stage = host.front.battlefield
	b = ui.fight
	army = ui.army
	await action(false, false, false, true)
	await action(true, false, false, true)
	await action(false, true, false, false)
	await action(false, true, true, false)
	await check_rush_text(false)
	await check_rush_text(true)
	for kind in ["hit", "double", "outgoing", "miss", "ward", "reflected", "blocked", "group", "heal"]:
		await check_screen_shift(kind)
	for kind in ["group-full", "group-miss", "group-reflect"]:
		await check_screen_shift(kind)
	for skill in range(1, 16) + [47, 35]:
		await check_screen_shift("spell", false, false, skill)
	for speed in [[false, true], [true, false], [true, true]]:
		await check_screen_shift("hit", speed[0], speed[1])
		await check_screen_shift("spell", speed[0], speed[1], 5)
	# 仍校验原来的回放时点与单将抖动，关闭时背景、队列和面板的位移均为零。
	ui.hit_shake = false
	for speed in [[false, false], [false, true], [true, false], [true, true]]:
		await check_screen_shift("hit", speed[0], speed[1])
		await check_screen_shift("spell", speed[0], speed[1], 5)
	for kind in ["group", "double", "reflected", "miss", "outgoing"]:
		await check_screen_shift(kind)
	check(ui.paint.errors.is_empty(), "feedback placement " + str(ui.paint.errors.slice(0, 3)))
	for kind in ["hit", "heal", "未命中", "column"]:
		check(ui.paint.observed.has(kind), "render " + kind)
	print("BATTLE NUMBERS ", frame, " captured frames, ", failures, " failures")
	host.queue_free()
	await process_frame
	await process_frame
	quit(int(failures > 0))
