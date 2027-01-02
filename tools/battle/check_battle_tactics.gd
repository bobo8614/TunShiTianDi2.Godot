extends SceneTree
## 在实际战斗画布验证计策命中及 F10。--output=目录 另存同帧的泛光开关对照。
var host
var ui
var stage
var b
var army
var checks := 0
var errors := 0
var output := ""


func _initialize():
	call_deferred("run")


func check(ok: bool, why: String):
	checks += 1
	if ok:
		return
	errors += 1
	printerr("FAIL ", why)


func draw():
	ui.queue_redraw()
	for i in 2:
		await RenderingServer.frame_post_draw


func setup(group := 123):
	army.reset()
	army.state.level = 50
	army.state.advisor = 8
	army.state.order = [8, 2, 3, 4, 5]
	for id in army.state.order:
		army.state.members[str(id)] = {"hp": army.maximum(id), "bag": []}
	ui.begin_combat(group)
	ui.pages.clear()
	ui.go("play", "", [], Callable())
	ui.clock = 1.25
	stage.light.set_shader_parameter("scenery_seconds", ui.clock)
	stage.light.set_shader_parameter("cloud_seconds", ui.clock)


func hdr():
	var event := InputEventKey.new()
	event.keycode = KEY_F10
	event.pressed = true
	host._input(event)


func original_frames():
	var fx = stage.tactics
	var verify = preload("res://tools/support/effect_reference.gd")
	var file := StreamPeerBuffer.new()
	file.data_array = verify.tactics(fx)
	check(verify.sha(file.data_array) == verify.TACTICS, "132 stamped and mirrored poses against cartridge")
	var feet := PackedVector2Array()
	feet.resize(10)
	feet.fill(Vector2(240, 240))
	var samples := 0
	while file.get_position() < file.get_size():
		var id := file.get_u8()
		var count := file.get_u8()
		var step := file.get_u8()
		var total := count * step - 1
		for side in 2:
			var anchor := Vector2(file.get_u8(), file.get_u8())
			var slot := 5 * side + 2
			var sprite = fx.sprites[slot]
			var raw: PackedByteArray = file.get_data(count * 4096)[1]
			var last := -1
			for tick in total:
				var t: float = 1. - ((total - tick) / 60.) / fx.seconds(id)
				fx.present(feet, 1 << slot, t, id)
				var frame: int = (tick + 1) / step
				check(
					sprite.visible and sprite.texture == fx.clips[id].frames[side][frame],
					"playback " + str([id, slot, tick])
				)
				samples += 1
				if last == frame:
					continue
				last = frame
				var shift: Vector2 = sprite.material.get_shader_parameter("shift")
				if sprite.flip_h:
					shift.x = -shift.x
				var img: Image = verify.pose(sprite.texture, sprite.offset + shift, sprite.flip_h)
				var match_frame := true
				for i in 4096:
					var pixel := img.get_pixel(i % 64, i / 64)
					var code := raw[frame * 4096 + i]
					if (
						(pixel.a > 0.) != (code != 0)
						or (code and pixel.to_rgba32() != fx.INK[id][code].to_rgba32())
					):
						match_frame = false
						break
				check(
					match_frame and sprite.position == feet[slot] + (Vector2(32, 32) - anchor) * 3.,
					"original frame " + str([id, slot, frame])
				)
	check(samples == 452, "every FC2 tick")
	fx.hide()


func advance_to_healing(age: int):
	# 先按实际战速走完出列，恢复光效仍须逐帧连续播放。
	var target: int = b.playback.effect_begin + age
	for frame in b.playback.ticks:
		if ui.playback_tick() >= target:
			break
		ui.advance(1. / 60.)
	check(ui.playback_tick() == target, "healing frame " + str(age))


func menu():
	army.state.tp = 200
	for fighter in b.sides[0]:
		b.set_hp(fighter, 1)
	ui.battle_root()
	ui.current.pos = 2
	ui.accept()
	check(ui.current.id == "spell", "strategy menu")
	ui.current.pos = ui.current.extra.spells.find(20)
	ui.accept()
	check(ui.current.id == "target", "choose all")
	ui.current.pos = ui.current.rows.size() - 1
	ui.accept()
	var planned: Dictionary = b.plans[0]
	check(planned.k == 20 and planned.target.all, "planned heal")
	b.queue = [{"unit": b.sides[0][0], "cmd": planned}]
	ui.pages.clear()
	ui.go("play", "", [], Callable())
	ui.timer = 0.
	ui.advance(.01)
	await draw()
	var fx = stage.tactics
	check(not fx.visible, "before the healing light")
	check(b.queue.is_empty() and b.tactic == 20 and b.changes.size() == 5, "one menu command for all five")
	check(army.state.spent == army.spell(20).cost, "pay once")
	advance_to_healing(4)
	await draw()
	check(
		fx.visible and fx.sprites.filter(func(s): return s.visible).size() == 5,
		"five simultaneous healing lights"
	)
	for slot in 5:
		check(b.changes.has(slot) and fx.sprites[slot].visible, "same healing frame " + str(slot))
	ui.advance(ui.timer)
	check(
		b.sides[0].all(func(u): return u.hp > 1) and army.state.spent == army.spell(20).cost,
		"five healed with one payment"
	)
	await draw()
	check(not fx.visible and ui.current.id == "battle", "automatic cleanup")


func mixed_healing():
	for full in [false, true]:
		setup(58)
		var healer: Dictionary = b.sides[0][0]
		for u in b.sides[0]:
			b.set_hp(u, 0 if u.slot == 2 else (1 if u.slot == 3 and not full else u.max_hp))
		b.queue = [{"unit": healer, "cmd": b.choice("spell", b.targets(0, "spell", 16).units.back(), 16)}]
		check(ui.play_action() and b.queue.is_empty(), "heal with empty and full slots")
		check(b.changes.keys() == ([] if full else [3]), "only wounded troops change")
		check(
			b.playback.pages.back()[2] == (0x2c if full else 0x27),
			"full report requires all survivors at maximum"
		)
		advance_to_healing(3)
		await draw()
		for slot in 10:
			check(
				stage.tactics.sprites[slot].visible == (slot in [0, 1, 3, 4]),
				"all surviving allies only " + str(slot)
			)


func compare(tag: String):
	var on: Image = root.get_texture().get_image()
	var timer: float = ui.timer
	hdr()
	await draw()
	var off: Image = root.get_texture().get_image()
	check(not host.hdr_enabled and not stage.tactics.light.get_shader_parameter("hdr"), "F10 off " + tag)
	check(on.get_data() != off.get_data(), "visible glow " + tag)
	var dock := Rect2i(0, int(on.get_height() * .75), on.get_width(), int(on.get_height() * .25))
	check(on.get_region(dock).get_data() == off.get_region(dock).get_data(), "unchanged UI " + tag)
	if not output.is_empty():
		check(on.save_png(output.path_join(tag + "-on.png")) == OK, "save " + tag)
		check(off.save_png(output.path_join(tag + "-off.png")) == OK, "save " + tag)
	hdr()
	await draw()
	check(
		host.hdr_enabled and ui.timer == timer and on.get_data() == root.get_texture().get_image().get_data(),
		"F10 restores frame " + tag
	)


func single(k: int, side: int):
	setup(0x1c if k <= 10 else (0x17 if k <= 15 else 123))
	var target_side := side if k >= 16 else 1 - side
	var slot := target_side * 5 + 2
	var target: Dictionary = b.sides[target_side][2]
	if k >= 16:
		b.set_hp(target, 0 if k == 52 else 1)
	b.changes.clear()
	b.actor = b.sides[side][0]
	b.victim = target
	b.message = b.magic(b.actor, target, k, true)
	var effect: int = 7 if k == 52 else [8, 8, 9, 9, 9, 3, 3, 6, 6, 6, 5, 5, 5, 5, 5][k - 6]
	var ticks: int = {3: 39, 5: 14, 6: 35, 7: 47, 8: 47, 9: 44}[effect]
	check(
		b.effect_id() == effect and is_equal_approx(ui.action_duration(), ticks / 60.),
		"clip and ticks " + str(k)
	)
	ui.timer = ui.action_duration() * (.34 if effect == 6 else .57)
	await draw()
	var fx = stage.tactics
	var sprite = fx.sprites[slot]
	check(fx.visible and not stage.fire.visible and sprite.visible, "target " + str([k, side]))
	check(fx.sprites.filter(func(s): return s.visible).size() == 1, "single target")
	var clip: Dictionary = fx.clips[effect]
	var frame: int = (int(ticks * (1. - ui.timer / ui.action_duration())) + 1) / int(clip.step)
	check(sprite.texture == clip.frames[target_side][frame], "direction " + str([k, side]))
	# 当前帧的站立或倒地贴图由显示兵力决定。落石取样点位于受击后退的六像素内。
	var foot: Vector2 = b.tactics_feet[slot]
	check(sprite.position == foot + clip.offset[target_side] * 3., "foot anchor " + str(k))
	if side == 0 and k in [6, 10, 12, 15, 20, 52]:
		await compare(str(k))
	if k == 52:
		check(stage.units[slot].material.get_shader_parameter("swing").x >= 0, "down before gain")
		ui.timer = .01
		await draw()
		check(stage.units[slot].material.get_shader_parameter("swing").x < 0, "standing on revival")
	ui.timer = 0.
	await draw()
	check(not fx.visible, "end of action")


func special_cases():
	setup(0x1c)
	var caster: Dictionary = b.sides[0][0]
	b.actor = caster
	b.message = b.magic(caster, {"side": 1, "all": true}, 10, true)
	ui.timer = ui.action_duration() * .4
	await draw()
	var fx = stage.tactics
	check(b.changes.size() > 1 and fx.visible, "multiple targets")
	for i in 10:
		check(fx.sprites[i].visible == b.changes.has(i), "hit mask " + str(i))
	check(fx.light.get_shader_parameter("gain") < fx.GAIN[9], "group attenuation")
	await compare("group")
	ui.rush = true
	check(is_equal_approx(ui.action_duration(), .25 / 2.), "twofold rush on normal")
	ui.fast = true
	check(is_equal_approx(ui.action_duration(), .13 / 4.), "fourfold fast rush")
	ui.rush = false
	check(is_equal_approx(ui.action_duration(), .13), "manual fast speed unchanged")
	ui.fast = false
	ui.battle_root()
	await draw()
	check(not fx.visible, "menu cleanup")
	setup()
	caster = b.sides[0][0]
	var other: Dictionary = b.sides[1][1]
	b.actor = caster
	b.victim = other
	other.status[46] = 1
	b.message = b.magic(caster, other, 10, true)
	ui.timer = ui.action_duration() * .5
	await draw()
	check(fx.visible and fx.sprites[0].visible and not fx.sprites[6].visible, "reflection")
	setup()
	for k in [31, 35, 47, 20]:
		b.changes.clear()
		b.magic(b.sides[0][0], b.sides[0][1] if k == 20 else b.sides[1][k % 5], k, true)
		check(b.effect_id() == 0, "no animation " + str(k))
	b.buffs[1][33] = 2
	b.queue = [{"unit": b.sides[0][0], "cmd": b.choice("spell", b.sides[1][0], 10)}]
	check(b.step() and b.changes.is_empty() and b.effect_id() == 0, "no hit")
	for item in [102, 103, 104, 84, 98]:
		setup(58)
		var target: Dictionary = b.sides[1 if item >= 102 else 0][2]
		if item >= 102:
			# 日版书从第一个健在的敌将开始逐人判定。这组固定为必中的锋箭阵高智力场景。
			b.set_form(0, 5)
			b.sides[0][0].iq = 255
			for foe in b.sides[1]:
				foe.iq = 1
			target = b.sides[0][0]
		if item < 102:
			b.set_hp(target, 0 if item == 98 else 1)
		army.bag(b.sides[0][0].id).append([item, 1, false])
		b.queue = [{"unit": b.sides[0][0], "cmd": b.choice("item", target, item)}]
		check(b.step() and b.effect_id() == {102: 2, 103: 9, 104: 6, 84: 5, 98: 7}[item], "item " + str(item))
		b.queue = [{"unit": b.sides[0][0], "cmd": b.choice("guard")}]
		check(b.step() and b.effect_id() == 0, "no carryover")


func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if not output.is_empty() and not await preload("res://tools/support/full_hd_capture.gd").prepare(root, output):
		quit(1)
		return
	host = load("res://game/main.tscn").instantiate()
	host.get_node("Music").settings_path = ""
	root.add_child(host)
	host.set_process(false)
	host.front.xuzhou()
	host.front.change(host.front.Mode.FIELD)
	ui = host.front.field
	stage = host.front.battlefield
	b = ui.fight
	army = ui.army
	army.rng.seed = 612
	for side in 2:
		for k in range(6, 21):
			await single(k, side)
		await single(52, side)
	await special_cases()
	setup()
	original_frames()
	await menu()
	await mixed_healing()
	print("BATTLE TACTICS ", checks, " checks, failures ", errors)
	host.queue_free()
	await process_frame
	await process_frame
	quit(1 if errors else 0)
