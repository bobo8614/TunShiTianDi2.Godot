extends SceneTree
var host
var ui
var bad := 0
var count := 0


func _initialize():
	call_deferred("test")


func expect(ok: bool, why: String):
	count += 1
	if not ok:
		bad += 1
		print("FAIL ", why)


func update():
	ui.queue_redraw()
	for i in 2:
		await RenderingServer.frame_post_draw


func seek_strike(tick: int):
	# 总攻和正常速度各有分段时钟，按实播进度查找原卡帧。
	if ui.on_front_line:
		var length: int = ui.fight.playback.ticks
		for frame in length + 1:
			ui.timer = ui.action_duration() * (1. - float(frame) / length)
			if ui.playback_tick() >= tick:
				break
	elif ui.fast:
		ui.timer = ui.action_duration() * (1. - float(tick) / ui.fight.playback.ticks)
	else:
		ui.timer = ui.action_duration()
		for frame in ui.fight.playback.ticks:
			if ui.playback_tick() >= tick:
				break
			ui.timer -= 1. / 60.
	expect(ui.playback_tick() == tick, "sampled strike frame " + str(tick))


func check_shadow(stage, slot: int, fallen := false):
	var body: ColorRect = stage.units[slot]
	var shadow: ColorRect = stage.contacts[slot]
	var anchor := Vector2(84, body.size.y - 42)
	var heel: Vector2 = stage.formation.get_global_transform_with_canvas() * (body.position + anchor)
	var pixel := Vector2.ONE * 4. * root.size.y / 1080.
	var tr := body.get_global_transform_with_canvas()
	var shade := shadow.get_global_transform_with_canvas()
	expect((tr * anchor).distance_to(heel) < .01, "attack heel")
	expect((tr.get_scale() * 3.).is_equal_approx(pixel), "attack scale")
	expect(shadow.visible and shadow.get_index() < stage.units[0].get_index(), "shadow below both sides")
	expect(
		(shade.get_scale() * shadow.size).is_equal_approx(
			(Vector2(26, 8) if fallen else Vector2(22, 10)) * pixel
		),
		"shadow extent"
	)
	expect(
		(shade * (shadow.size * .5)).distance_to(heel + Vector2(2.5, -.5) * pixel) < .01,
		"shadow stays at heel"
	)


func check_stroke(card, fx, enabled: bool, label: String):
	# 比对真实画面与出招原帧的透明通道。检查四周一圈含边缘的长兵器。
	# 取与 get_global_transform_with_canvas 相同的视口，避免在手机上混用窗口和战场坐标。
	var shot: Image = card.get_viewport().get_texture().get_image()
	var cut: Image = fx.texture.get_image().get_region(Rect2i(fx.origin, Vector2i(48, 32)))
	if fx.mirrored:
		cut.flip_x()
	var mask := Image.create_empty(50, 34, false, Image.FORMAT_RGBA8)
	mask.blit_rect(cut, Rect2i(0, 0, 48, 32), Vector2i.ONE)
	var ring := Image.create_empty(50, 34, false, Image.FORMAT_RGBA8)
	for y in 3:
		for x in 3:
			ring.blit_rect_mask(cut, cut, Rect2i(0, 0, 48, 32), Vector2i(x, y))
	var pixels := 0
	var hits := 0
	# 战场与阵位的缩放在窄屏上不同。沿实际阵位变换采样每个原像素的中心。
	var to_screen: Transform2D = card.get_global_transform_with_canvas()
	var ink := preload("res://game/paper/actor_outline.gd").INK
	for y in 34:
		for x in 50:
			if ring.get_pixel(x, y).a == 0 or mask.get_pixel(x, y).a != 0:
				continue
			var c := shot.get_pixelv(Vector2i(to_screen * (Vector2(10.5, 1.5) + Vector2(x, y) * 3.)))
			pixels += 1
			if abs(c.r8 - ink.r8) + abs(c.g8 - ink.g8) + abs(c.b8 - ink.b8) <= 3:
				hits += 1
	expect(
		pixels > 0 and (hits == pixels if enabled else hits == 0),
		"%s outline %s %d/%d" % [label, enabled, hits, pixels]
	)


func test():
	host = load("res://game/main.tscn").instantiate()
	host.get_node("Music").settings_path = ""
	root.add_child(host)
	host.set_process(false)
	host.front.xuzhou()
	host.front.change(host.front.Mode.FIELD)
	ui = host.front.field
	var stage = host.front.battlefield
	var b = ui.fight
	var army = ui.army
	army.rng.seed = 1205
	army.reset()
	army.state.order = [2, 70, 123, 138, 8]
	army.state.level = 25
	for id in army.state.order:
		army.state.members[str(id)] = {"hp": army.maximum(id), "bag": []}
	ui.begin_combat(23)
	var fx = stage.strike
	var counts := PackedInt32Array(fx.info.poses.slice(0, 256))
	expect(
		fx.info.poses.size() == 257 and fx.info.poses[256] == fx.info.poses[8],
		"Xu Shu borrows Kongming timing"
	)
	expect(fx.actor_frame(256, 0) != fx.source(256, 0), "Xu Shu leaves the hit effect intact")
	expect(counts.size() == 256 and counts.count(0) == 22, "unassigned IDs")
	expect(counts.count(2) == 224 and counts.count(3) == 10, "assigned attack lengths")
	expect(fx.info.reverse.size() == 6, "special reverse offsets")
	expect(fx.texture.get_size() == Vector2(1152, 1440), "atlas")
	# 两侧朝向、关羽两帧、黄忠三帧、马超刺枪和曹仁完整刀身镜像。
	for row in [[0, 0, 2], [0, 1, 3], [0, 2, 2], [0, 3, 2], [0, 4, 2], [1, 0, 2]]:
		var side: int = row[0]
		var slot: int = row[1]
		var u = b.sides[side][slot]
		var v = b.sides[1 - side][0]
		var card = stage.units[side * 5 + slot]
		b.actor = u
		b.victim = v
		b.strikes.clear()
		b.strikes.append(Vector2i(0x21 + side, 7))
		b.changes.clear()
		b.set_hp(v, v.hp - 7)
		b.cue = 0x21 + side
		b.message = "会心一击"
		ui.pages.clear()
		ui.go("play", "", [], Callable())
		var ticks: int = fx.ticks(b)
		expect(is_equal_approx(ui.action_duration(), ticks / 60.), "normal speed")
		for j in row[2]:
			ui.timer = (ticks - 9. - j * 9.) / 60.
			await update()
			var place: int = u.id
			expect(fx.origin == fx.source(place, j), "pose " + u.title + str(j))
			expect(card.material.get_shader_parameter("swing") == fx.origin, "shader")
			expect(card.size.y == 141 and card.visible, "raised weapon fully visible")
			expect(
				(card.material.get_shader_parameter("swing_facing") < 0) == (side == 0),
				"swing direction"
			)
			expect(not fx.visible and fx.pending_loss == 7 and fx.damage == 0, "no early hit")
			check_shadow(stage, side * 5 + slot)
			if side == 0 and slot == 0 and j == 1:
				capture_pose("swing")
			check_stroke(card, fx, true, u.title + str(j))
			if slot == 0 or u.id == 8:
				host.paper.set_outline(false)
				stage.present(host, stage.kind)
				await update()
				check_stroke(card, fx, false, u.title + str(j))
				host.paper.set_outline(true)
				stage.present(host, stage.kind)
				await update()
		for j in 3:
			ui.timer = (21. - j * 5.) / 60.
			await update()
			expect(fx.visible and fx.damage == 7 and fx.pending_loss == 0, "critical impact")
			expect(fx.region_rect.position == Vector2(fx.source(257, j)), "impact frame")
			expect(fx.flip_h == (side == 0), "impact direction")
			expect(not stage.fire.visible, "no stray fire")
		ui.timer = .001
		await update()
		expect(not fx.visible and fx.origin.x < 0 and card.size.y == 96, "standing after strike")
		ui.battle_root()
		await update()
		expect(not fx.active and not fx.visible, "cleanup")
	# 真正的两次攻击指令，后一次攻击不能抢先扣血。
	var u = b.sides[0][1]
	var v = b.sides[1][0]
	u.weaponId = 0x17
	u.ap = 1
	b.queue = [{"unit": u, "cmd": b.choice("hit", v)}]
	var before: int = v.hp
	b.step()
	expect(b.strikes.size() == 2, "double strike")
	expect(b.strikes[0].y + b.strikes[1].y == before - v.hp, "no duplicate damage")
	ui.pages.clear()
	ui.go("play", "", [], Callable())
	# 出列在第 64 帧，首轮出招在第 73 帧。第二击重新报招，不能按旧的紧邻帧取样。
	expect(b.playback.swings.size() == 2 and b.playback.swings[0][0] == 73, "first swing at FC frame 73")
	expect(b.playback.swings[1][0] > b.playback.swings[0][2], "second swing after damage")
	for j in 2:
		seek_strike(b.playback.swings[j][0] + 1)
		await update()
		expect(fx.index == j and fx.origin == fx.source(u.id, 0), "double pose")
		expect(fx.pending_loss == b.strikes[1].y + (b.strikes[0].y if j == 0 else 0), "deferred damage")
	# $A8AB 免击在会心判定后无声挡下。与 $9D82 的闪避有不同的演出。
	var dice := RandomNumberGenerator.new()
	for seed_value in range(1, 1000):
		dice.seed = seed_value
		if dice.randi() % 256 >= 12 and dice.randi() % 256 >= 12 and dice.randi() % 256 >= 12:
			army.rng.seed = seed_value
			break
	b.buffs[1][32] = 1
	b.queue = [{"unit": u, "cmd": b.choice("hit", v)}]
	b.step()
	expect(b.strikes.is_empty() and b.changes.is_empty() and b.cue == 0, "immune silent block")
	ui.timer = .4
	await update()
	expect(not fx.active and not fx.visible, "immune no impact")
	b.buffs[1].erase(32)
	b.buffs[1][50] = true
	for seed_value in range(1, 1000):
		dice.seed = seed_value
		if dice.randi() % 256 < 76 and dice.randi() % 256 < 76:
			army.rng.seed = seed_value
			break
	b.queue = [{"unit": u, "cmd": b.choice("hit", v)}]
	b.step()
	expect(b.strikes == [Vector2i(0x3d, 0), Vector2i(0x3d, 0)] and b.changes.is_empty(), "two dodges")
	for speed in range(3):
		ui.rush = speed > 0
		ui.fast = speed == 2
		seek_strike(73)
		await update()
		expect(fx.active and fx.origin.x >= 0, "dodge still has swing")
		seek_strike(b.playback.swings[0][1])
		await update()
		expect(not fx.visible and fx.recoil == 0, "dodge no impact")
	ui.rush = false
	ui.fast = false
	ui.play_round()
	await update()
	expect(b.strikes.is_empty() and not fx.active and not fx.visible, "round reset")
	await fallen_test(army, stage, b, fx)
	print("ATTACK TEST ", count, " checks, failures ", bad)
	host.queue_free()
	await process_frame
	await process_frame
	quit(bad)


func capture_pose(tag: String):
	if not OS.get_cmdline_user_args().has("--shots"):
		return
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--output="):
			continue
		var folder := arg.trim_prefix("--output=")
		DirAccess.make_dir_recursive_absolute(folder)
		root.get_texture().get_image().save_png(folder.path_join(tag + ".png"))


func fallen_test(army, stage, b, fx):
	ui.combat = false
	host.front.change(host.front.Mode.FIELD)
	army.reset()
	army.state.level = 5
	army.state.order = [1, 2, 3, 7]
	for id in army.state.order:
		army.state.members[str(id)] = {"hp": army.maximum(id), "bag": []}
	ui.begin_combat(4)
	var z = b.sides[0][2]
	var enemy = b.sides[1][1]
	var card = stage.units[2]
	b.actor = enemy
	b.victim = z
	b.cue = 0x1f
	b.strikes.append(Vector2i(0x1f, z.hp))
	ui.rush = true
	b.set_hp(z, 0)
	ui.pages.clear()
	ui.go("play", "", [], Callable())
	ui.timer = ui.action_duration() * .75
	await update()
	expect(
		card.visible and card.material.get_shader_parameter("swing").x == -1, "still standing until impact"
	)
	var rush_x: float = card.position.x
	var advance := roundi(16. * clampf(720. * root.size.x / root.size.y, 768., 1280.) / 256.)
	expect(rush_x == 640 - advance - 84, "lethal hit stays on front line")
	check_shadow(stage, 2)
	capture_pose("standing")
	ui.timer = .01
	await update()
	expect(
		card.visible and card.material.get_shader_parameter("swing") == fx.fallen_origin(3),
		"Zhang Fei at impact"
	)
	expect(card.position.x == rush_x, "falls in place")
	ui.rush = false
	check_shadow(stage, 2, true)
	capture_pose("impact")
	ui.battle_root()
	b.set_hp(enemy, 0)
	for enabled in [true, false, true]:
		host.paper.set_outline(enabled)
		stage.present(host, stage.kind)
		await update()
		expect(card.position.x == rush_x, "keeps fallen position after rush")
		for unit in [z, enemy]:
			check_shadow(stage, unit.slot + unit.side * 5, true)
			var body = stage.units[unit.slot + unit.side * 5]
			var origin: Vector2i = fx.fallen_origin(unit.id)
			expect(
				body.visible and body.material.get_shader_parameter("swing") == origin, "fallen on both sides"
			)
			expect(
				(body.material.get_shader_parameter("swing_facing") < 0.) == (unit.side == 0), "fallen facing"
			)
			check_stroke(
				body,
				{"texture": fx.texture, "origin": origin, "mirrored": unit.side == 0},
				enabled,
				"fallen " + unit.title
			)
		capture_pose("outlined" if enabled else "plain")
	expect(not b.live(0).has(z) and not b.live(1).has(enemy), "battle eligibility unchanged")
	ui.target("item", 98, 0)
	await update()
	expect(card.visible and ui.current.extra.units.has(z), "revive target visible")
	expect(card.position.x == rush_x, "revival targets fallen position")
	capture_pose("target")
	ui.pages.clear()
	b.strikes.clear()
	b.changes.clear()
	b.actor = b.sides[0][0]
	b.victim = z
	b.message = b.magic(b.actor, z, 52, true)
	ui.go("play", "", [], Callable())
	ui.timer = ui.action_duration() * .9
	await update()
	expect(card.material.get_shader_parameter("swing") == fx.fallen_origin(3), "still down before revival")
	ui.timer = .01
	await update()
	expect(not z.has("fallen_x"), "revive clears fallen position")
	expect(z.hp > 0 and card.visible and card.material.get_shader_parameter("swing").x == -1, "revived")
	expect(card.material.get_shader_parameter("costume") == army.sheet(3).outlined, "revived outline")
	check_shadow(stage, 2)
	capture_pose("revived")
	stage.show_units(0)
	expect(
		stage.contacts.all(func(node): return not node.visible), "no stray shadow after clearing formation"
	)
