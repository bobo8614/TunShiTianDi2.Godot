extends "res://tools/check_system.gd"
## 日版 $A240 取 120 帧，$A246 每帧另加 3，按第 7 位同步切换两张正面原帧。
var rendered := false

func pose(side: int) -> int:
	field.paint.p = field.current
	return field.paint._victory_pose(side)


func inspect_cards(winner: int, frame: int, at_front: bool):
	if not rendered:
		return
	field.queue_redraw()
	await RenderingServer.frame_post_draw
	var stage = ui.battlefield
	for side in 2:
		for member in field.fight.sides[side]:
			var index: int = member.slot + 5 * side
			var card = stage.units[index]
			var material = card.material
			var active: bool = side == winner and member.hp > 0
			var pic: int = material.get_shader_parameter("pose")
			var swing: Vector2 = material.get_shader_parameter("swing")
			var flipped: float = material.get_shader_parameter("facing")
			check(card.visible, "fielded on results")
			if active:
				check(pic == frame and flipped > 0. and swing.x < 0., "forward %d frame %d" % [index, frame])
				if at_front:
					var center: float = card.position.x + card.pivot_offset.x
					check(absf(center - 640.) == 80., "rush position " + str(center))
			else:
				check(pic >= 4 and (swing.x >= 0.) == (member.hp == 0), "fallen slot %d" % index)


func victory_case(winner: int, rush: bool, instant: bool, hz: int, tag: String):
	party.reset()
	field.fast_text = instant
	field.fast = rush
	field.xp_mult = 2
	field.begin_combat(9)
	var battle = field.fight
	field.rush = rush
	battle.set_hp(battle.sides[winner][1], 0)
	for member in battle.sides[1 - winner]:
		battle.set_hp(member, 0)
	battle._check_defeat()
	check(battle.ended == ("win" if winner == 0 else "lose"), "record actual outcome")
	field.settle()
	check(field.current.id == "result", "result opened")
	var receipt := [party.state.gold, party.state.xp, party.state.armory.duplicate(true), battle.result]
	if not instant:
		check(pose(winner) == -1, "wait for first line")
		field.advance(.04)
		key(KEY_Z)
		check(field.current.id == "result", "read first line")
	check(pose(winner) == 0, "front first frame")
	var begin_clock: float = field.clock
	for i in range(2 * hz + 1):
		if i > 0:
			field.advance(1. / hz)
		var tick: int = (i * 60) / hz
		var frame := (tick % 16) / 8
		check(pose(winner) == frame, tag + " phase " + str(tick))
		check(pose(1 - winner) == -1, "defeated side")
		if i == 0 or i == ceili(hz * 8. / 60.) or i == 2 * hz:
			await inspect_cards(winner, frame, rush)
			if tag != "":
				await snap("%s_%03d" % [tag, tick])
	check(is_equal_approx(field.clock - begin_clock, 2.), "duration")
	field.advance(.8)
	check(pose(winner) == 1, "hold final pose without looping")
	key(KEY_X)
	check(field.current.id == "result" and pose(winner) == 1, "B does not confirm")
	check(receipt == [party.state.gold, party.state.xp, party.state.armory, battle.result], "single settlement")
	key(KEY_Z)
	if winner == 0:
		check(field.current.extra.get("code") == 0x3d and pose(winner) == 1, "reward keeps final pose")
		await inspect_cards(winner, 1, rush)
		for step in 50:
			if not field.combat: break
			key(KEY_Z)
	check(not field.combat, "return to map after reading")


func run():
	rendered = DisplayServer.get_name() != "headless"
	for opt in OS.get_cmdline_user_args():
		if opt.begins_with("--output=") and rendered:
			shots = true
			out_folder = opt.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	await victory_case(0, false, true, 60, "win")
	await victory_case(0, true, false, 60, "rush")
	await victory_case(1, false, false, 60, "loss")
	await victory_case(1, true, true, 60, "loss_rush")
	for hz in [30, 120, 144]:
		await victory_case(0, false, true, hz, "")
	party.reset()
	field.fast_text = true
	field.begin_combat(9)
	check(not field.result_at_front and pose(0) == -1, "no residual poses")
	var b = field.fight
	for enemy in b.sides[1]:
		b.set_hp(enemy, 0)
	b._check_defeat()
	field.settle()
	field.advance(3. / 60.)
	ui.touch_key(KEY_ENTER, false)
	check(field.current.extra.get("code") == 0x3d and pose(0) == 1, "skip to reward")
	var reward := [party.state.xp, party.state.gold]
	for j in 48:
		if not field.combat: break
		key(KEY_Z)
	check(not field.combat and reward == [party.state.xp, party.state.gold], "single reward after skip")
	for exit in ["escape", "pursuit", "passage", "petition", "baima", "recall"]:
		party.reset()
		field.begin_combat(9)
		b.ended = "win" if exit in ["recall", "pursuit"] else exit
		b.timed_exit = exit
		if exit == "recall": b.fixed = 50
		b.finish()
		field.open_result()
		check(pose(0) == -1 and pose(1) == -1, "no celebration " + exit)
		field.end_combat()
	print("VICTORY POSES ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
