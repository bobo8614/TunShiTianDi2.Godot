extends "res://tools/check_system.gd"
## 同一支队伍、同一种子。自动行动提前要求取消，结算应与走完一轮完全相同。
var b


func prepare(group := 7):
	party.state.level = 55
	party.state.advisor = 8
	party.state.tp = 240
	party.state.form = 0
	party.rest()
	b.start(party, group, 0)
	b.near_water = true
	field.battle_root()


func menus():
	prepare()
	choose(2)
	var top: Array = field.current.rows
	check(top == ["火神计", "水龙计", "激石计", "金仙计", "阵法", "计策"], "four systems and two books")
	await snap("arts")
	for tab in [4, 5]:
		if field.current.id != "spell":
			choose(2)
		choose(tab)
		var seen := []
		var expected: Array = b.tactics().filter(func(k): return k >= 21 and k <= 30 if tab == 4 else k >= 31)
		check(field.current.title == top[tab] and field.current.rows.size() == expected.size(), "book size")
		check("下一页" not in field.current.rows and field.list_page_size() == 6, "six real cells")
		for first in range(0, expected.size(), 6):
			check(field.current.pos == first, "direct page " + str(first))
			seen.append_array(field.current.extra.spells.slice(first, first + 6))
			if not first:
				await snap("formations" if tab == 4 else "tactics")
			for row in ceili(mini(6, expected.size() - first) / 2.):
				key(KEY_DOWN)
		check(seen == expected and field.current.pos == 0, "pages wrap " + str(tab))
		key(KEY_UP)
		check(field.current.pos == (expected.size() - 1) / 2 * 2, "up to final row")
		key(KEY_DOWN)
		check(field.current.pos == 0 and b.plans.is_empty(), "paging must not cast")
		key(KEY_X)
		check(field.current.id == "battle" and b.plans.is_empty(), "cancel book")
	choose(0)
	choose(0)
	choose(2)
	choose(4)
	for row in 3:
		key(KEY_DOWN)
	choose(field.current.extra.spells.find(30))
	check(field.current.id == "target", "gate")
	key(KEY_X)
	check(field.current.id == "action" and b.plans.size() == 1 and party.state.spent == 0, "gate cancelled")
	choose(2)
	choose(4)
	choose(1)
	check(
		b.plans[1].k == 22 and b.available_tp() == party.available() - party.spell(22).cost,
		"reserve formation cost"
	)
	var remaining: int = b.available_tp()
	choose(2)
	choose(4)
	choose(1)
	check(
		field.current.id == "spell" and b.plans.size() == 2 and b.available_tp() == remaining,
		"next officer cannot reserve the same formation"
	)
	key(KEY_X)
	key(KEY_X)
	check(b.plans.size() == 1 and b.available_tp() == party.available(), "undo last command")
	choose(2)
	choose(4)
	choose(1)
	check(b.plans.size() == 2 and b.available_tp() == remaining, "undo allows planning again")
	prepare()
	party.state.level = 1
	choose(2)
	check(field.current.rows.slice(1, 4) == ["", "", ""], "unlearned slots")
	choose(5)
	check(field.info == "尚未习得计策" and b.plans.is_empty(), "empty book")
	key(KEY_X)
	for group in [50, 82]:
		prepare(group)
		for i in [1, 2, 3, 5]:
			choose(i)
			check(field.current.id == "battle" and not field.rush and b.ended == "", "duel command")
		choose(0)
		check(field.current.id == "target", "duel attack")
	prepare()
	for g in [18, 24, 113, 29, 40, 4, 28, 112]:
		b.fixed = g
		var expected = (
			b.Opening.ENEMIES
			if g in [18, 24, 113]
			else (b.Opening.RUSH if g == 40 else (b.Opening.PURSUIT if g == 29 else b.Opening.NORMAL))
		)
		for roll in 64:
			check(b.opening(roll) == expected, "opening " + str(g))
	prepare()
	b.initiative_bonus = true
	b.turn()
	check(b.queue.all(func(r): return r.unit.side == 0) and not b.initiative_bonus, "free turn only once")
	b.turn()
	check(b.queue.any(func(r): return r.unit.side == 1), "enemy next turn")
	b.set_form(0, 7)
	b.initiative_bonus = true
	check(b.escape(), "free escape")
	prepare(41)
	b.sides[0][0].guard = true
	check(
		not b.escape() and not b.sides[0][0].guard and b.queue.all(func(r): return r.unit.side == 1),
		"failed escape clears guard"
	)
	b.round_no = 2
	check(b.escape(), "Fancheng second turn")
	prepare()
	b.queue = [{"unit": b.sides[0][0], "cmd": b.choice("guard")}]
	check(b.step() and b.cue == 0x24 and b.actor.guard, "guard sound and activation")


func repeated_formations():
	for k in range(21, 31):
		prepare()
		b.set_form(0, k - 21, 3)
		var before: Dictionary = b.buffs[0].duplicate()
		choose(2)
		choose(4)
		var slot: int = field.current.extra.spells.find(k)
		check(slot >= 0, "formation stays in its original slot " + str(k))
		if slot < 0:
			continue
		choose(slot)
		check(
			field.current.id == "spell" and b.plans.is_empty() and b.available_tp() == party.available(),
			"active formation cannot be ordered " + str(k)
		)
		# 即使重复指令已进入行动队列，也不能再次付费、改阵眼或刷新有效期。
		b.magic(b.sides[0][0], b.sides[0][1], k, false, true)
		check(
			not b.spell_success and b.buffs[0] == before and party.state.spent == 0,
			"repeated formation has no effect " + str(k)
		)


func rush_fixture():
	party.rng.seed = 0x888
	prepare(0)
	for team in b.sides:
		for u in team:
			u.hp = 12000
			u.max_hp = 12000
			u.ap = 1
			u.sp = 0
	party.rng.seed = 0x888


func snapshot() -> Array:
	return [
		b.round_no,
		b.live(0).map(func(u): return u.hp),
		b.live(1).map(func(u): return u.hp),
		party.rng.state,
		party.state.spent
	]


func rush_timing():
	for quick in [false, true]:
		rush_fixture()
		field.fast = quick
		choose(1)
		var duration := 0.
		for i in 10:
			var old_duration: float = b.playback.ticks / 60. * (.23 if quick else .36)
			var speed := 4. if quick else 2.
			check(
				old_duration > 0. and is_equal_approx(field.timer, old_duration / speed),
				"rush action " + str([quick, i])
			)
			duration += field.timer
			field.advance(field.timer)
		check(b.round_no == 2, "ten actions in timed round")
		var expected := snapshot()
		for fps in [30, 60, 120]:
			rush_fixture()
			choose(1)
			var frames := 0
			while b.round_no == 1 and frames < fps * 10:
				field.advance(1. / fps)
				frames += 1
			check(
				frames == ceili(duration * fps - .00001),
				"rush time within one frame " + str([quick, fps, frames, duration])
			)
			check(snapshot() == expected, "same rush resolution across frame rates " + str([quick, fps]))
	field.fast = false


func cancellation():
	rush_fixture()
	b.turn()
	while b.step() and not b.ended:
		pass
	var expected := snapshot()
	for mode in 4:
		rush_fixture()
		field.fast = mode % 2 == 1
		choose(1)
		check(field.rush and field.current.id == "play" and b.queue.size() == 9, "first action")
		for i in [0, 1, 5, 9][mode]:
			field.advance(3.)
		var queued: int = b.queue.size()
		var time: float = field.timer
		var duration: float = field.action_duration()
		if mode == 2:
			ui.touch_key(KEY_X, false)
		elif mode == 3:
			var pad := InputEventJoypadButton.new()
			pad.button_index = JOY_BUTTON_B
			pad.pressed = true
			app._input(pad)
		else:
			key(KEY_X)
		check(
			(
				not field.rush
				and field.stopping_rush
				and field.timer == time
				and field.action_duration() == duration
			),
			"latched " + str(mode)
		)
		check(b.queue.size() == queued and b.round_no == 1, "no extra action")
		if mode == 0:
			await snap("cancel")
		for i in 14:
			if field.current.id != "play":
				break
			field.advance(3.)
		check(field.current.id == "battle" and not field.on_front_line and b.round_no == 2, "no extra round")
		if snapshot() != expected:
			print("EXPECTED ", expected, " GOT ", snapshot())
		check(snapshot() == expected, "identical resolution " + str(mode))
		if mode == 0:
			await snap("manual")
	rush_fixture()
	choose(1)
	for i in 10:
		field.advance(3.)
	check(field.rush and b.round_no == 2 and not b.queue.is_empty(), "continue without B")


func run():
	shots = "--shots" in OS.get_cmdline_user_args()
	out_folder = "res://build/battle_fc_1736/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	party.reset()
	for id in [8, 7]:
		ui.campaign.roster.join(id)
	b = field.fight
	field.begin_combat(7)
	await menus()
	repeated_formations()
	rush_timing()
	await cancellation()
	print("FC COMMANDS ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
