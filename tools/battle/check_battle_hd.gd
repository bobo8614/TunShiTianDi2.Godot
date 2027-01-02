extends SceneTree
## 实际战斗界面定格。只使用测试进程的状态，不写存档和设置。
const BattlePaint = preload("res://game/battle/battle_paint.gd")
var app
var ui
var field
var out_dir := "res://build/battle_hd/probe"
var errors := 0
var checks := 0


func _initialize():
	call_deferred("run")


func check(ok: bool, why: String):
	checks += 1
	if not ok:
		errors += 1
		printerr("FAILED ", why)


func key(code: Key):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	app._input(event)


func shot(label: String):
	for frame in 3:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(out_dir.path_join(label + ".png")) == OK, label)
	if label == "City" and image.get_height() == 1080:
		for card in ui.battlefield.units:
			if card.is_visible_in_tree():
				check_pixel_grid(card, image)


# 对照不透明的原画格，检查实际显示的每个像素块，半像素阵位不能交替占三列和五列。
func check_pixel_grid(card: ColorRect, image: Image):
	var mat: ShaderMaterial = card.material
	var source: Image = mat.get_shader_parameter("costume").get_image()
	var pose: int = mat.get_shader_parameter("pose")
	var flip: bool = mat.get_shader_parameter("facing") < 0.
	var heel := Vector2i((card.get_global_transform_with_canvas() * Vector2(84, 54)).round())
	var opaque := 0
	# 脚线与下方状态标记相邻，仅取身体内部的行。
	for y in 15:
		for x in 16:
			if source.get_pixel(18 * pose + 1 + (15 - x if flip else x), y + 1).a8 < 255:
				continue
			opaque += 1
			var at := heel + Vector2i(x - 8, y - 16) * 4
			var color := image.get_pixelv(at)
			for dy in 4:
				for dx in 4:
					if image.get_pixel(at.x + dx, at.y + dy) != color:
						check(false, "uneven 4x pixel at " + str(at) + " heel " + str(heel))
						return
	check(opaque > 0, "visible 4x frame " + str(heel))


func visible_slots() -> int:
	var n := 0
	for card in ui.battlefield.units:
		if card.is_visible_in_tree():
			n += 1
	return n


func check_source(stage):
	var file: String = stage.BACKGROUNDS[stage.kind].resource_path
	var art := Image.load_from_file(ProjectSettings.globalize_path(file))
	var copy: Image = stage.BACKGROUNDS[stage.kind].get_image()
	copy.clear_mipmaps()
	check(
		art.get_size() == copy.get_size() and art.get_data() == copy.get_data(),
		"unchanged panorama " + str(stage.kind)
	)
	if ui.mobile_battle:
		check(
			stage.get_child_count() == 0 and stage.formation.get_parent() == ui.mobile_battle.native,
			"mobile panorama and native units"
		)
	else:
		check(
			stage.get_child_count() == 1 and stage.get_child(0) == stage.formation, "panorama and units only"
		)
	check(
		stage.light.get_shader_parameter("panorama") == stage.BACKGROUNDS[stage.kind],
		"same source for ground and skyline"
	)


# 日版 $A0BF 和 $E3AE 的分档边界与图块填充。阵亡不改变本场共用的刻度。
func check_gauges():
	check(BattlePaint.GAUGE_MARKS == 64 and BattlePaint.GAUGE_WIDTH == 256, "64 FC marks at four pixels each")
	check(
		BattlePaint.GAUGE_LEFT == 312 and BattlePaint.GAUGE_GAP == 144,
		"preserve labels and separate both bars"
	)
	var at_cap := BattlePaint.gauge_tier([{"max_hp": 9999}])
	check(BattlePaint.gauge_steps(9999, at_cap) == 50, "9999 soldiers use 50 marks")
	check(
		BattlePaint.gauge_steps(9999, at_cap) * BattlePaint.GAUGE_WIDTH / BattlePaint.GAUGE_MARKS == 200,
		"9999 width"
	)
	check(BattlePaint.GAUGE_HEIGHT == 21 and BattlePaint.GAUGE_GAP > 6, "seven FC rows and separate outlines")
	for row in [
		[1, 0],
		[499, 0],
		[500, 1],
		[2000, 1],
		[2001, 2],
		[5000, 2],
		[5001, 3],
		[10000, 3],
		[10001, 4],
		[15000, 4],
		[15001, 5]
	]:
		var allies := [{"max_hp": 1, "hp": 1}, {"max_hp": row[0], "hp": 0}]
		check(BattlePaint.gauge_tier(allies) == row[1], "allied gauge tier " + str(row[0]))
	var steps := [10, 40, 100, 200, 300, 400]
	for tier in steps.size():
		var step: int = steps[tier]
		for n in 65:
			var hp := n * step
			check(BattlePaint.gauge_steps(hp, tier) == n, "exact troop mark " + str(hp))
			check(BattlePaint.gauge_steps(hp - 1, tier) == n, "round troop mark up " + str(hp - 1))
			check(
				BattlePaint.gauge_steps(hp + 1, tier) == mini(64, n + 1),
				"first pixel and saturation " + str(hp + 1)
			)


func check_field():
	var stage = ui.battlefield
	check(stage.is_visible_in_tree() and not app.is_visible_in_tree(), "only battle drawn")
	# 手机只把远景放进降采样视口。阵位和界面已经在同一块原生画布上。
	var projected: Transform2D = stage.formation.get_global_transform_with_canvas()
	if ui.mobile_battle:
		check(
			(
				stage.formation.get_viewport() == ui.screen.get_viewport()
				and stage.get_viewport() == ui.mobile_battle.buffer
			),
			"native battle interface"
		)
	var layout: Transform2D = ui.screen.get_global_transform_with_canvas()
	for point in [Vector2.ZERO, Vector2(640, 360), Vector2(1280, 720)]:
		check(
			(
				(projected * point).distance_to(layout * point) < 1.5
				if ui.mobile_battle
				else projected.is_equal_approx(layout)
			),
			"viewport align " + str(point)
		)
	check(visible_slots() == 8, "unit count " + str(stage.kind))
	check_source(stage)
	for card in stage.units:
		if card.visible:
			var tr: Transform2D = card.get_global_transform_with_canvas()
			var pixel: Vector2 = tr.get_scale() * card.size / Vector2(56, 32)
			check(pixel.is_equal_approx(Vector2.ONE * 4. * root.size.y / 1080.), "standing scale")
			check(
				(tr * Vector2(84, 54)).distance_to(projected * (card.position + Vector2(84, 54))) < .01,
				"standing heel"
			)
			var mat: ShaderMaterial = card.material
			var shade = mat.get_shader_parameter("silhouette")
			var costume = mat.get_shader_parameter("costume")
			check(
				shade != null and costume != null and shade.get_size() == costume.get_size(),
				"same frame bounds"
			)
			check(mat.get_shader_parameter("pose") == 4, "first pose")


func check_poses(pose: int):
	var stage = ui.battlefield
	for side in 2:
		for u in field.fight.sides[side]:
			var mat: ShaderMaterial = stage.units[side * 5 + u.slot].material
			var tex: Image = mat.get_shader_parameter("silhouette").get_image()
			var actual := tex.get_region(Rect2i(18 * pose + 1, 1, 16, 16))
			var raw: Image = field.army.figures.get_region(Rect2i(16 * pose, 16 * u.id, 16, 16))
			check(actual.get_data() == raw.get_data(), "full frame " + u.title + " " + str(pose))
			check(
				(
					mat.get_shader_parameter("pose") == pose
					and mat.get_shader_parameter("facing") == (-1. if side == 0 else 1.)
				),
				"pose and facing " + u.title
			)


func check_armor():
	var raw: Image = preload("res://assets/characters/walk/army.png")
	var colored: Image = field.army.figures
	check(raw.get_data() == colored.get_data(), "no second palette pass on any officer")
	var army_faces: Image = preload("res://assets/characters/portraits/army.png")
	var people = app.people
	var total := 0
	var plume := 0
	for id in [1, 0x7b, 0x46]:
		var strip := colored.get_region(Rect2i(0, id * 16, 96, 16))
		for frame in 6:
			var red := 0
			var silver := 0
			var dark := 0
			for y in 16:
				for x in 16:
					var c := strip.get_pixel(16 * frame + x, y)
					if c.a8 == 0:
						continue
					if c.r8 >= 150 and c.g8 < 130 and c.b8 < 110 and c.r8 > 2 * c.g8:
						if y < 5 and id == 1:
							plume += 1
						else:
							red += 1
					if y >= 5 and c.b8 >= 138 and c.b8 >= c.r8 and c.g8 >= 100:
						silver += 1
					if y in [2, 3] and x >= 3 and x <= 11 and c.r8 < 100 and c.b8 > c.r8:
						dark += 1
			if id == 1:
				check(red >= 18, "Liu Bei red armor frame " + str(frame))
				total += red
			elif id == 0x46:
				check(silver >= 20, "Huang Zhong silver armor frame " + str(frame))
			else:
				check(silver >= 20 and dark >= 6, "Ma Chao lacquer and silver frame " + str(frame))
		var who: int = people.by_name[field.army.who(id)]
		var slot: int = people.cast[who].sheet
		check(
			people.frame_set(slot).flat.get_image().get_data() == strip.get_data(),
			"NPC and army strip " + str(id)
		)
		var face: Image = field.army.face(id).get_image()
		check(
			people.portrait(who).get_image().get_data() == face.get_data(),
			"dialogue and battle portrait " + str(id)
		)
		check(
			army_faces.get_region(Rect2i(id % 16 * 96, id / 16 * 96, 96, 96)).get_data() == face.get_data(),
			"portrait unchanged at load"
		)
	check(
		(
			colored.get_region(Rect2i(0, 0x46 * 16, 96, 16)).get_data()
			== colored.get_region(Rect2i(0, 0x6a * 16, 96, 16)).get_data()
		),
		"same Huang Zhong before and after joining"
	)
	check(plume == 38, "Liu Bei remake plume")
	var after := colored.get_region(Rect2i(0, 16, 96, 16))
	var liu_biao: int = people.cast[206].sheet
	check(
		(
			people.cast[206].name == "刘表"
			and people.frame_set(liu_biao).flat.get_image().get_data() != after.get_data()
		),
		"Liu Biao separate palette"
	)
	field.update_walk()
	check(
		(
			app.party[0].texture
			== (app.paper.frames[0].outlined if app.paper.outlined else app.paper.frames[0].plain)
		),
		"flat march"
	)
	check(app.paper.frames[0].flat.get_image().get_data() == after.get_data(), "HD march")
	print("Liu Bei red armor and plume pixels ", total, " ", plume)


# 在屏幕实际绘制区域采样。不依赖传入绘制函数的翻转参数，分别对照原图和水平镜像。
func check_portrait(id: int, enemy: bool, at: Vector2, width: int):
	var screen: Image = root.get_texture().get_image()
	var source: Image = field.army.face(id).get_image()
	var transform: Transform2D = field.get_global_transform()
	if field.current.id == "inspect":
		var spacing := clampf(root.size.y / (transform.get_scale().y * 720.), 1., 1.5)
		at.y = 360. + (at.y + width * .5 - 360.) * spacing - width * .5
	var right := 0
	var left := 0
	for y in range(3, 45):
		for x in range(3, 45):
			var pt := Vector2i(transform * (at + Vector2(x + .5, y + .5) * width / 48.))
			var c := screen.get_pixelv(pt).to_rgba32()
			if c == source.get_pixel(x * 2, y * 2).to_rgba32():
				left += 1
			if c == source.get_pixel(95 - x * 2, y * 2).to_rgba32():
				right += 1
	var good := left if enemy else right
	check(
		good > 1600 and (left > right if enemy else right > left),
		"face " + str(id) + " matches L/R " + str([left, right])
	)
	print("Portrait ", field.army.who(id), " ", "left" if enemy else "right", " ", good, "/1764")


func verify_formation():
	var stage = ui.battlefield
	var army = field.army
	for id in [201, 240]:
		army.state.order.append(id)
		army.state.members[str(id)] = {"hp": army.maximum(id), "bag": army.db.bags[str(id)].duplicate(true)}
	field.fight.start(army, 0, 1)
	field.battle_root()
	stage.present(app, 2)
	for k in 10:
		field.fight.buffs[0].form = k
		field.fight.buffs[1].form = k
		field.queue_redraw()
		await RenderingServer.frame_post_draw
		var count := 0 if k == 8 else 10
		check(visible_slots() == count, "formation slots " + str(k))
		for shadow in stage.contacts:
			check(shadow.is_visible_in_tree() == (k != 8), "formation shadow " + str(k))
		for card in stage.units:
			var foot: Vector2 = card.position + Vector2(84, 54)
			check(foot.x > 350 and foot.x < 930 and foot.y <= 501, "formation inside " + str(k))
		if k == 3:
			await shot("formation")
			check_poses(5)
	field.fight.sides[1][2].hp = 0
	field.queue_redraw()
	await RenderingServer.frame_post_draw
	var down = stage.units[7]
	var defeated = field.fight.sides[1][2]
	check(visible_slots() == 10 and down.visible, "fallen unit stays in formation")
	check(
		down.material.get_shader_parameter("swing") == stage.strike.fallen_origin(defeated.id),
		"correct fallen sprite"
	)
	check(
		(
			down.material.get_shader_parameter("swing_outline")
			== preload("res://game/paper/actor_outline.gd").INK
		),
		"fallen outline"
	)
	field.fight.sides[1][2].hp = 1
	field.queue_redraw()
	await RenderingServer.frame_post_draw
	check(
		(
			visible_slots() == 10
			and down.visible
			and down.material.get_shader_parameter("swing").x == -1
			and down.size.y == 96
		),
		"revived"
	)
	field.fight.buffs[0].form = 0
	field.fight.buffs[1].form = 0
	field.current.pos = 1
	key(KEY_Z)
	# 首帧尚未踏出，攻击中的进步和受击后退另由 check_battle_attacks 验证。
	await shot("rush")
	for side in 2:
		for j in 5:
			check(
				stage.units[side * 5 + j].position.x + 84 == [560, 720][side],
				"rush text clearance " + str(side) + "/" + str(j)
			)
	stage.present(app, 3)
	for n in 24:
		field.advance(.31)
		if field.fight.changes.size() > 0:
			field.advance(.16)
			await shot("damage")
			break
	check(field.fight.changes.size() > 0, "damage")
	var seen := {}
	for n in 32:
		var who: Dictionary = field.fight.actor
		if who and not seen.has(who.side) and field.army.face(who.id):
			var enemy: bool = who.side == 1
			# $9D43 普通攻击前 15 帧尚未报招，头像与第一行战报同时出现。
			var play = field.fight.playback
			if play.ticks > 0 and play.text_at(field.playback_tick(), field.fight.message).is_empty():
				var first: int = 16 if field.fight.tactic else 15
				if field.playback_tick() < first:
					field.advance((first - field.playback_tick()) * field.playback_duration() / play.ticks)
				check(
					field.playback_tick() == first and is_same(who, field.fight.actor),
					"announcement frame " + str(first)
				)
			check(
				not play.text_at(field.playback_tick(), field.fight.message).is_empty(), "portrait has report"
			)
			await shot("enemy_turn" if enemy else "ally_turn")
			var box: Rect2 = field.paint.dialogue_rect
			check_portrait(
				who.id,
				enemy,
				Vector2(
					roundi(box.end.x + 24 if enemy else box.position.x - 180), roundi(box.get_center().y - 78)
				),
				156
			)
			seen[who.side] = true
			if seen.size() == 2:
				break
		field.advance(.29)
	check(seen.size() == 2, "both attack portraits")
	field.fight.ended = "escape"
	field.settle()
	key(KEY_Z)
	field.advance(63. / 60.)
	await shot("retreat_first")
	var living: Array = field.fight.live(0)
	for u in living:
		check(
			stage.units[u.slot].material.get_shader_parameter("facing") == (1. if u == living[0] else -1.),
			"first retreat turn"
		)
	field.advance((living.size() - 1) * 6. / 60.)
	await shot("retreat_all")
	for u in living:
		check(stage.units[u.slot].material.get_shader_parameter("facing") == 1., "all living face away")
	field.advance(9. / 60.)
	await RenderingServer.frame_post_draw
	check(not stage.visible and app.is_visible_in_tree() and visible_slots() == 0, "back on map")
	check(app.paper.visible or app.get_node("Landscape").visible, "landscape visible")
	await shot("return")


func run():
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--output="):
			out_dir = arg.trim_prefix("--output=")
	if not await preload("res://tools/support/full_hd_capture.gd").prepare(root, out_dir):
		quit(1)
		return
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	ui.field.records.folder = "user://qa_battle_hd"
	field = ui.field
	field.army.rng.seed = 20261222
	key(KEY_ENTER)
	key(KEY_ENTER)
	preload("res://tools/support/dialogue_steps.gd").opening(ui, true)
	field.army.reset()
	field.update_walk()
	check_armor()
	check_gauges()
	field.begin_combat(0)
	var stage = ui.battlefield
	stage.light.set_shader_parameter("scenery_seconds", 2.0)
	stage.light.set_shader_parameter("cloud_seconds", 2.0)
	for terrain in [1, 0, 2, 4, 7, 3, 5, 6]:
		stage.present(app, terrain)
		field.queue_redraw()
		await shot(stage.NAMES[terrain])
		check_field()
	check_poses(4)
	var left := maxi(163, roundi((1280. - root.size.x / stage.formation.scale.x) * .5) + 48)
	check_portrait(1, false, Vector2(left, 543), 156)
	if "--quick" not in args:
		stage.present(app, 1)
		field.clock = .23
		field.queue_redraw()
		await shot("stride")
		check_poses(5)
		check(stage.units[0].material.get_shader_parameter("pose") == 5, "second pose")
		app.paper.dof = false
		app.paper.set_outline(false)
		stage.present(app, 1)
		field.queue_redraw()
		await shot("clean")
		check(
			(
				stage.units[0].material.get_shader_parameter("costume") == field.army.sheet(1).plain
				and stage.light.get_shader_parameter("dof") == 0.
			),
			"no outline, no dof"
		)
		app.paper.dof = true
		app.paper.set_outline(true)
		stage.present(app, 1)
		field.current.pos = 3
		key(KEY_Z)
		await shot("inspect_pick")
		check(field.current.id == "target" and visible_slots() == 8, "inspect picks a unit on the field")
		key(KEY_Z)
		await shot("inspect")
		check(visible_slots() == 0, "hidden while inspecting")
		check(field.current.extra.units == field.fight.sides[1], "enemy detail cycles through enemy slots")
		check_portrait(field.fight.sides[1][0].id, true, Vector2(100, 64), 140)
		field.move_cursor(-1)
		await shot("inspect_enemy")
		check(
			is_same(field.current.extra.units[field.current.pos], field.fight.sides[1].back()),
			"wrap to last enemy"
		)
		field.move_cursor(1)
		check(field.current.pos == 0, "wrap to enemy leader")
		key(KEY_X)
		key(KEY_LEFT)
		key(KEY_DOWN)
		await shot("inspect_pick_ally")
		key(KEY_Z)
		await shot("inspect_ally")
		check(
			(
				field.current.id == "inspect"
				and is_same(field.current.extra.units[field.current.pos], field.fight.sides[0][1])
			),
			"ally selection"
		)
		check_portrait(2, false, Vector2(100, 64), 140)
		key(KEY_RIGHT)
		key(KEY_X)
		check(field.current.pos == 2, "retain selection after paging")
		await RenderingServer.frame_post_draw
		var tap_point := InputEventScreenTouch.new()

		tap_point.pressed = true
		# 点实际第四排敌将，确认不会改变目标。
		var card: ColorRect = stage.units[8]
		tap_point.position = card.get_global_transform_with_canvas() * (card.pivot_offset - Vector2(0, 24))
		app._input(tap_point)
		tap_point.pressed = false
		app._input(tap_point)
		check(field.current.id == "target" and field.current.pos == 2, "touching soldier cannot inspect")
		ui.touch_key(KEY_RIGHT, false)
		ui.touch_key(KEY_DOWN, false)
		ui.touch_key(KEY_ENTER, false)
		check(field.current.id == "inspect" and is_same(field.current.extra.units[field.current.pos], field.fight.sides[1][3]), "pad selects exact soldier")
		key(KEY_X)
		key(KEY_X)
		check(
			field.current.id == "battle" and field.current.pos == 3 and field.fight.plans.is_empty(),
			"inspection preserves orders"
		)
		field.current.pos = 0
		key(KEY_Z)
		await shot("target")
		check(visible_slots() == 8, "target visible")
		key(KEY_X)
		await verify_formation()
	print("HD battle captures: ", out_dir, " / checks ", checks, " / failures ", errors)
	app.queue_free()
	await process_frame
	await process_frame
	quit(1 if errors else 0)
