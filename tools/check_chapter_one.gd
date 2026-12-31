extends SceneTree
## 从标题按键开始。对每张图在通行网格上寻路，然后逐格交给实际行军代码。
const Chapter = preload("res://game/story/chapter_one.gd")
const Step = Chapter.Step
const DIRS = [Vector2i.DOWN, Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT]
var app
var ui
var c
var f
var army
var failures := 0
var checks := 0
var walks := 0
var shots := false
var output := "res://build/chapter1/"
var retried := false


func _initialize():
	call_deferred("run")


func check(value: bool, label: String):
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL ", label, " ", c.code, " ", cell(), " stage=", c.step, " mode=", ui.mode)


func cell() -> Vector2i:
	return Vector2i(app.pos / 16)


func key(code: Key):
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	app._input(ev)


func snap(name: String):
	if not shots:
		return
	app.refresh()
	if not f.combat:
		var actor: Sprite2D = c.ferry if c.ferry.sailing else app.paper.actors[0]
		var center := actor.position + actor.offset * actor.scale
		check(center.distance_to(root.get_visible_rect().get_center()) < .02, "centered leader " + name)
	for i in 4:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(name + ".png")) == OK, name)


func walk(d: Vector2i):
	app.gate_delay = 0.
	app.walk(Vector2(d), app.step_seconds(), 1)
	walks += 1


func route(to: Vector2i, beside := false) -> Array:
	var start := cell()
	var queue := [start]
	var prev := {start: start}
	var head := 0
	var origin := Vector2i(app.people.origin)
	while head < queue.size():
		var p: Vector2i = queue[head]
		head += 1
		if (p == to and not beside) or (beside and p.distance_squared_to(to) == 1):
			var out := []
			while p != start:
				out.push_front(p - prev[p])
				p = prev[p]
			return out
		for d: Vector2i in DIRS:
			var q := p + d
			if prev.has(q):
				continue
			if q != to or beside:
				var point := Vector2(q) * 16 + Vector2(8, 8)
				if not app.valid(point) or app.people.occupied(point):
					continue
				if app.grid.get_pixelv(q).g8 >= 8 or app.doors.has(q + origin):
					continue
			prev[q] = p
			queue.append(q)
	check(false, "no route " + str(to))
	return []


func go(x: int, y: int, beside := false):
	if failures:
		return
	var dest := Vector2i(x, y)
	var code: String = c.code
	for d in route(dest, beside):
		if ui.busy():
			break
		var before := cell()
		walk(d)
		if code != c.code or ui.busy():
			break
		if before == cell():
			check(false, "blocked " + str(d) + " toward " + str(dest))
			break
	if beside and not ui.busy():
		check(cell().distance_squared_to(dest) == 1, "stand beside " + str(dest))
		app.facing[0] = Vector2(dest - cell())


func talk(x: int, y: int):
	if failures:
		return
	go(x, y, true)
	key(KEY_Z)
	check(ui.mode == ui.Mode.TALK, "talk " + str(Vector2i(x, y)))


func approach():
	for tick in 480:
		if ui.mode != ui.Mode.APPROACH:
			return
		ui.advance(1. / 60.)
	check(false, "actor approached")


func pages():
	approach()
	for i in 40:
		if ui.mode == ui.Mode.APPROACH:
			approach()
		if ui.mode != ui.Mode.TALK:
			return
		if ui.page_delay > 0:
			check(ui.page == 3 and ui.page_delay == 120 and not ui.box.arrow.visible, "$AA0D letter wait")
			key(KEY_Z)
			ui.advance(119. / 60.)
			check(
				ui.page == 3 and ui.page_delay == 1. and not c.roster.carries(Chapter.LETTER), "still writing"
			)
			ui.advance(1. / 60.)
			check(ui.page == 4 and ui.words.text.contains("好了") and ui.page_delay == 0., "letter is ready")
		var rect: Rect2 = ui.box.get_global_rect()
		var size: Vector2 = root.get_visible_rect().size
		var center := rect.get_center().x
		if ui.portrait.visible and size.x * 3 < size.y * 4:
			var face: Rect2 = ui.portrait.get_global_rect()
			var combined := rect.merge(face)
			check(
				not rect.intersects(face) and Rect2(Vector2.ZERO, size).encloses(combined),
				"speaker and text on screen"
			)
			center = lerpf(
				center, combined.get_center().x, smoothstep(0., 192., 960. - 720. * size.x / size.y)
			)
		check(
			rect.position.y > size.y * .70 and rect.end.y <= size.y and absf(center - size.x * .5) < 1.1,
			"fixed lower dialogue"
		)
		check(ui.words.get_line_count() <= 3, "dialogue fits in three rows")
		key(KEY_Z)
	check(false, "dialogue loop")


func yes():
	if failures:
		return
	pages()
	check(f.current.get("id", "") == "confirm", "yes/no")
	key(KEY_Z)
	pages()


func record(slot: int):
	if failures:
		return
	var old: int = c.step
	var where := cell()
	var order: Array = f.s.order.duplicate()
	check(f.records.write(slot), "save " + str(slot))
	f.army.reset()
	check(f.records.restore(slot), "load " + str(slot))
	check(c.step == old and cell() == where and order == f.s.order, "restored state")
	check(app.spots.count(app.pos) == 3, "stack after load")


func transition(group: int):
	check(
		ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == group and not app.bgm.playing,
		"transition " + str(group)
	)
	if failures:
		return
	key(KEY_Z)
	key(KEY_ESCAPE)
	check(ui.mode == ui.Mode.ENCOUNTER and not ui.battlefield.visible, "input locked")
	ui.advance(2. / 60.)
	check(ui.wipe.hide_actors and not app.party_member_visible(0), "sprites hidden")
	ui.advance(9. / 60.)
	check(ui.wipe.frame >= 60 and not f.combat, "last compressed erase frame")
	ui.advance(1. / 60.)
	check(
		(
			not ui.wipe.visible
			and f.combat
			and ui.battlefield.visible
			and not app.bgm.playing
			and ui.siege.empty_field
		),
		"battle opens after erase"
	)


func battle(group: int):
	if failures:
		return
	var opponent = app.people.speaker
	var toward: Vector2 = -app.facing[0]
	check(opponent != null and opponent.face == toward, "opponent faces party " + str(group))
	pages()
	check(opponent in app.people.active and opponent.face == toward, "facing at encounter " + str(group))
	transition(group)
	check(opponent.face == toward, "no turn during wipe " + str(group))
	check(f.combat and f.fight.fixed == group, "battle " + str(group))
	if failures:
		return
	var expected: Array = army.db.battles[group].filter(func(id): return id != 0)
	check(f.fight.sides[1].map(func(u): return u.id) == expected, "enemy formation")
	print(
		"BATTLE ",
		group,
		" at ",
		c.code,
		cell(),
		" level ",
		f.s.level,
		" allies ",
		f.s.order,
		" enemy ",
		expected
	)
	for i in 5000:
		if f.current.id in ["battle", "action"]:
			# 袁胤、袁术部队能互相治疗。逐将下达攻击指令，先除掉兵少的治疗者，再集火主将。
			if group != 0:
				f.current.pos = 0
				key(KEY_Z)
				check(f.current.id == "target", "attack targets")
				if failures:
					return
				var targets: Array = f.current.extra.units
				var healers := targets.filter(func(u): return 16 in u.enemyMagic)
				if not healers.is_empty():
					var weakest = healers.reduce(func(a, v): return v if v.hp < a.hp else a)
					f.current.pos = targets.find(weakest)
			else:
				f.current.pos = 1
			key(KEY_Z)
		if f.current.id == "battle_text":
			check(group == 0 and f.fight.message.contains("杀出条血路"), "Ji Ling last words")
			key(KEY_Z)
		if f.current.id == "result":
			break
		f.advance(3.)
	if f.fight.ended == "lose" and group == 2 and not retried:
		key(KEY_Z)
		check(
			c.code == "0D" and cell() == Vector2i(7, 6) and c.step == Step.YUAN_SHU,
			"defeat returns to palace and preserves stage"
		)
		retried = true
		go(7, 29)
		walk(Vector2i.DOWN)
		if f.s.order.any(func(id): return army.member(id).hp == 0):
			rest_in_xuzhou(true)
		go(21, 29)
		go(356, 93)
		talk(16, 18)
		battle(2)
		return
	check(f.current.id == "result" and f.fight.ended == "win", "fight victory " + str(group))
	print("RESULT ", f.fight.result)
	if f.current.id == "result":
		preload("res://tools/support/result_pages.gd").read_all(f, key, check)
	pages()
	check(not ui.busy(), "return to field")


func siege():
	var scene = ui.siege
	check(ui.mode == ui.Mode.SIEGE and c.code == "02", "leaving Xu Zhou")
	key(KEY_Z)
	ui.advance(82. / 60.)
	check(c.code == "00" and cell() == Vector2i(321, 118) and scene.frame == 82, "city gate")
	check(
		app.party_member_visible(0) and not app.party_member_visible(1) and app.spots.count(app.pos) == 3,
		"stacked on gate"
	)
	await snap("05-siege")
	ui.advance(26. / 60.)
	transition(4)
	if failures:
		return
	check(f.fight.fixed == 4 and ui.battlefield.kind == 4, "FC terrain 6")
	check(f.fight.sides[1].map(func(u): return u.id) == [135, 175, 151, 171, 140], "Cao Cao formation")
	ui.advance(scene.REVEAL / 60.)
	key(KEY_ESCAPE)
	check(scene.empty_field and f.current.id == "siege" and not scene.visible, "empty field before 125")
	await snap("05a-empty")
	ui.advance(1. / 60.)
	for i in 5:
		check(
			(
				f.current.id == "battle_text"
				and f.fight.actor.get("id") == [135, 135, 7, 7, 7][i]
				and not app.bgm.playing
			),
			"125 dialogue before BGM"
		)
		await snap("05b-talk%d" % i)
		if shots:
			check(ui.battlefield.units.all(func(card): return not card.visible), "no army behind 125")
		key(KEY_Z)
	check(f.current.id == "siege" and scene.empty_field, "125 then muster")
	key(KEY_X)
	ui.advance(12. / 60.)
	check(not app.bgm.playing, "no premature music")
	ui.advance(1. / 60.)
	check(app.bgm.current_track == 5 and app.bgm.playing and not scene.visible, "battle music at 13")
	var appear := ["曹操出现", "许褚出现", "典韦出现", "张辽出现", "荀彧出现"]
	for i in 5:
		ui.advance(([18, 67, 116, 184, 233][i] - scene.frame) / 60.)
		check(Array(scene.lines()) == appear.slice(0 if i < 3 else 3, i + 1), "030 " + str(i))
		if i == 2 or i == 4:
			await snap("05c-enemy%d" % i)
		key(KEY_Z)
	ui.advance((326. - scene.frame) / 60.)
	check(
		f.fight.round_no == 1 and f.current.id == "battle" and f.fight.plans.is_empty(),
		"dialogue preserves first turn"
	)
	if failures:
		return
	await snap("05d-first-turn")
	f.current.pos = 5
	key(KEY_Z)
	check(f.fight.ended == "escape" and f.current.id == "siege", "Cao Cao retreat without result screen")
	var alive: Array = f.fight.live(0)
	ui.advance(62. / 60.)
	check(scene.lines() == PackedStringArray(["刘备军撤退"]) and not scene.turned(alive[0].slot), "02E")
	for i in alive.size():
		key(KEY_Z)
		ui.advance(1. / 60. if i == 0 else 6. / 60.)
		check(scene.frame == 63 + i * 6 and app.bgm.current_track == 5, "retreat frame " + str(i))
		await snap("05e-turn%d" % i)
		for u in f.fight.sides[0]:
			var turned: bool = u.hp > 0 and alive.find(u) <= i
			check(scene.turned(u.slot) == turned, "alive slots turn in sequence")
			if shots:
				check(
					(
						ui.battlefield.units[u.slot].material.get_shader_parameter("facing")
						== (1. if turned else -1.)
					),
					"facing in rendered battle"
				)
	ui.advance(16. / 60.)
	check(
		(
			ui.mode == ui.Mode.SIEGE
			and scene.visible
			and not ui.battlefield.visible
			and app.bgm.current_track == app.bgm.field_track()
		),
		"map music after cut"
	)
	ui.advance(34. / 60.)
	check(
		(
			ui.mode == ui.Mode.APPROACH
			and c.motion.looking
			and app.spots.count(app.pos) == 3
			and f.s.order == [1, 7]
		),
		"F245"
	)
	key(KEY_Z)
	ui.advance(59. / 60.)
	check(app.facing[0] == Vector2.DOWN and not app.party_member_visible(1), "hold at city")
	await snap("05f-gate")
	for i in 3:
		key(KEY_Z)
		key(KEY_ESCAPE)
		ui.advance(1. / 60. if i == 0 else 10. / 60.)
		check(app.facing[0] == [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN][i], "look direction " + str(i))
		await snap(["05g-left", "05h-right", "05i-separated"][i])
		if i < 2:
			check(ui.mode == ui.Mode.APPROACH and not ui.box.visible, "unskippable turn")
	check(
		(
			ui.mode == ui.Mode.TALK
			and ui.words.text == "战乱中\n桃园三兄弟失散\n刘备去投奔袁绍"
			and ui.pages.size() == 1
			and c.step == Step.SIEGE
		),
		"126 at frame 211"
	)
	pages()
	check(not ui.busy() and c.step == Step.LETTER, "return to field after 126")
	print("SIEGE 125 / 030 x5 / 02E / turns ", scene.turns, " / F245 / 126")


func rest_in_xuzhou(in_town := false):
	f.encounters = false
	if not in_town:
		go(321, 118)
	go(25, 24)
	check(c.code == "S41-6", "enter inn")
	go(10, 5)
	app.facing[0] = Vector2.UP
	key(KEY_Z)
	pages()
	check(f.current.get("id") == "inn" and f.current.rows == ["是", "否"], "inn offer")
	if failures:
		return
	key(KEY_Z)
	ui.advance(5.3)
	key(KEY_Z)
	ui.advance(.5)
	check(
		army.active().all(func(id): return army.member(id).hp == army.maximum(id)),
		"paid rest (living officers)"
	)
	go(10, 10)
	if c.code == "S41-6":
		walk(Vector2i.DOWN)
	check(c.code == "02", "leave inn")
	if not in_town and f.s.level >= 5 and not c.has_escorts():
		# 三人路线使用练兵所得，在徐州购置当地出售的皮帽、皮盾。
		for id in [2, 3, 1]:
			for k in [45, 50]:
				if k not in army.gear(id) and f.s.gold >= army.item(k).price + 75:
					check(k in army.db.shops[0] and army.buy(id, k).begins_with("购得"), "buy protection")
			army.equip_set(id, true)
	if in_town:
		return
	go(21, 29)
	check(c.code == "00", "leave town after rest")
	f.encounters = true


func train():
	# 让行军系统产生真实野外遭遇，使用总攻。保留原有经济、经验和兵力。
	f.encounters = true
	var n := 0
	for i in 1500:
		if f.s.level >= 6 or failures:
			break
		walk(Vector2i.DOWN if cell().y <= 119 else Vector2i.UP)
		if ui.mode == ui.Mode.ENCOUNTER:
			transition(-1)
		if not f.combat:
			continue
		n += 1
		f.current.pos = 1
		key(KEY_Z)
		for tick in 3000:
			if f.current.id == "result":
				break
			if f.current.id == "battle_text":
				check(f.current.extra.event == "initiative", "wild preemptive strike")
				key(KEY_Z)
			if f.current.id == "battle":
				f.current.pos = 1
				key(KEY_Z)
			f.advance(2.)
		check(f.fight.ended == "win", "wild victory")
		preload("res://tools/support/result_pages.gd").read_all(f, key, check)
		if failures:
			break
		# 敌军会持续集中攻击。旅店只补充存活者，在兵力过低时就近回城。
		var wounded: bool = f.s.order.any(func(id): return army.member(id).hp * 2 < army.maximum(id))
		if wounded or (not c.has_escorts() and (n % 4 == 0 or f.s.level >= 5)):
			rest_in_xuzhou()
	f.encounters = false
	print("TRAIN ", n, " wild battles, level ", f.s.level, " gold ", f.s.gold, " pos ", cell())


func get_map():
	if failures:
		return
	go(348, 89)
	check(c.code == "03", "map cave")
	go(27, 2)
	var before: Dictionary = f.s.members.duplicate(true)
	key(KEY_Z)
	pages()
	check(
		f.s.members == before and not ui.busy() and f.s.key_items.count(Chapter.MAP) == 1,
		"map does not take a personal slot"
	)
	check(c.roster.carries(Chapter.MAP) and app.bgm.current_track == 0x18, "map collected and celebrated")
	check(app.grid.get_pixel(27, 2).r8 == 1, "map box is open")
	var music = app.bgm.get_stream_playback()
	key(KEY_Z)
	pages()
	check(music == app.bgm.get_stream_playback(), "repeated investigation does not restart reward music")
	go(0, 7)
	walk(Vector2i.LEFT)
	check(c.code == "00", "leave map cave")


func teacher():
	if failures:
		return
	go(346, 83)
	check(c.code == "0A", "village")
	go(21, 21)
	check(c.code == "1E", "home of Zheng Xuan")
	talk(8, 3)
	if c.has_map() and c.step == Step.LETTER:
		check(ui.pages[0] == c.text_for("123").get_slice("\f", 0), "Zheng Xuan writes the letter directly")
	pages()


func leave_teacher():
	if failures:
		return
	go(8, 14)
	walk(Vector2i.DOWN)
	go(25, 30)
	check(c.code == "00", "leave village")


func run():
	shots = "--shots" in OS.get_cmdline_user_args()
	for opt in OS.get_cmdline_user_args():
		if opt.begins_with("--output="):
			output = opt.trim_prefix("--output=")
		if shots and opt.begins_with("--capture-size="):
			# Windows 会从初始窗口高度中扣掉标题栏，明确指定截图的有效渲染区域。
			var dims := opt.trim_prefix("--capture-size=").split("x")
			var target := Vector2i(int(dims[0]), int(dims[1]))
			root.borderless = true
			root.size = target
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_size() == Vector2(target), "capture size " + str(target))
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	c = ui.campaign
	f = ui.field
	army = f.army
	f.fast_text = true
	f.encounters = false
	f.records.folder = "user://chapter_test_" + str(OS.get_process_id())
	army.rng.seed = 20261222
	key(KEY_ENTER)
	key(KEY_ENTER)
	preload("res://tools/support/dialogue_steps.gd").opening(ui)
	check(c.code == "0D" and c.step == Step.AUDIENCE and f.s.order == [1], "new game")
	check(
		ui.mode == ui.Mode.TALK and ui.page == 0 and ui.portrait.accessibility_name == "皇帝",
		"automatic audience"
	)
	await snap("01a-emperor")
	pages()
	check(ui.mode == ui.Mode.FIELD and not ui.box.visible, "audience returns control")
	check(app.tilted and app.paper.FIELD_PIXEL_SCALE == 4 and is_equal_approx(app.paper.k, .0124), "4x low")
	key(KEY_PAGEDOWN)
	key(KEY_HOME)
	check(c.code == "0D" and cell() == Vector2i(7, 6), "camera reset and protected location")
	await snap("01-palace")
	var args := OS.get_cmdline_user_args()
	var late: bool = "--late-cao" in args
	var escorted: bool = not ("--decline" in args or "--skip-cao" in args or late)
	if "--skip-cao" not in args and not late:
		talk(8, 5)
		var cao = app.people.speaker
		var gaze: Vector2 = -app.facing[0]
		await snap("02-cao")
		pages()
		check(cao.face == gaze, "Cao Cao keeps facing through choice")
		if not escorted:
			key(KEY_X)
			pages()
			check(c.step == Step.AUDIENCE and f.s.order == [1] and app.bgm.current_track != 0x18, "decline")
			f.s.flags.cao_declined = true  # 旧档中的拒绝标记不能锁死重谈。
			record(1)
			key(KEY_Z)
			pages()
			check(f.current.get("id") == "confirm", "Cao Cao offers again after decline and reload")
			if "--reconsider" in args:
				yes()
				escorted = true
				check(f.s.order == [1, 201, 240], "reconsider accepted")
			else:
				key(KEY_X)
				pages()
				check(not ui.busy(), "second refusal remains optional")
		else:
			yes()
			check(cao in app.people.active and cao.face == gaze, "Cao Cao keeps facing after recruitment")
			check(
				(
					f.s.order == [1, 201, 240]
					and app.people.active.size() == 2
					and app.bgm.current_track == 0x18
				),
				"Cao Cao entourage"
			)
	if not escorted:
		record(1)
	var party := [1, 201, 240] if escorted else [1]
	go(7, 28)
	check(ui.mode == ui.Mode.APPROACH, "Guan Yu starts walking on row 28")
	approach()
	check(
		(
			app.people.by_role(2) != null
			and app.people.by_role(2).cell == app.pos + (Vector2.RIGHT if cell().x < 8 else Vector2.LEFT) * 16
		),
		"Guan Yu beside Liu Bei"
	)
	check(
		ui.portrait.accessibility_name == "关羽" and ui.words.text.begins_with(f.chinese.display("兄长")),
		"Guan Yu addresses his elder brother"
	)
	check(
		ui.pages.size() == 1 and ui.pages[0] == "关羽：兄长\n讨伐袁术……吾愿为\n先锋……当开先路",
		"vanguard question stays beside yes/no"
	)
	await snap("02b-guan")
	pages()
	check(ui.box.visible and f.current.get("rows", []) == ["是", "否"], "question remains in dialogue box")
	var panel: Rect2 = ui.box.text_rect()
	var choices: Rect2 = ui.box.choice_bounds()
	var beside := (
		choices.position.x > panel.end.x
		and is_equal_approx(choices.position.y, panel.position.y)
		and is_equal_approx(choices.end.y, panel.end.y)
	)
	var above := (
		choices.end.y < panel.position.y
		and is_equal_approx(choices.end.x, panel.end.x)
		and is_equal_approx(choices.size.y, panel.size.y)
	)
	check(
		beside or (root.size.x * 3 < root.size.y * 4 and above),
		"choice frame beside dialogue or clear above on square screens"
	)
	var choice_at: Vector2 = app.pos
	var choice_time: float = app.elapsed
	for tick in 20:
		app._process(1. / 60.)
	check(
		(
			app.elapsed > choice_time + .3
			and app.pos == choice_at
			and ui.box.visible
			and f.current.id == "confirm"
		),
		"choice keeps map moving"
	)
	await snap("02b-choice")
	key(KEY_X)
	check(
		ui.mode == ui.Mode.TALK and ui.words.text == f.chinese.display("别那样说！"),
		"Guan Yu renews his request after refusal"
	)
	pages()
	key(KEY_Z)
	check(ui.words.text == f.chinese.display("谢谢\n又加上一个"), "Guan Yu joins")
	await snap("02b-joined")
	pages()
	check(f.s.order == party + [2] and app.bgm.current_track == 0x18, "Guan Yu")
	if not escorted:
		check(app.people.by_role(201) != null and app.people.by_role(240) != null, "escorts remain")
		record(1)
	party.append(2)
	if late:
		talk(8, 5)
		yes()
		party.append_array([201, 240])
		check(f.s.order == party and c.step == Step.CITY, "late escorts preserve Guan Yu")
		escorted = true
		record(1)
	go(7, 29)
	walk(Vector2i.DOWN)
	check(c.code == "02", "exit palace")
	go(10, 19)
	approach()
	check(app.people.look(app, app.pos, app.facing[0]) == app.people.by_role(3), "Zhang Fei approaches")
	check(ui.pages[0] == "张飞：让俺与兄长同\n去讨伐袁术吧", "Zhang Fei asks")
	await snap("02c-zhang")
	pages()
	check(f.current.get("id", "") == "confirm", "Zhang Fei choice")
	key(KEY_X)
	check(ui.words.text == f.chinese.display("别那样说"), "Zhang Fei renews his request")
	pages()
	key(KEY_Z)
	check(ui.pages[0] == "不然……我要憋死了", "Zhang Fei replies")
	await snap("02c-reply")
	key(KEY_Z)
	check(ui.words.text == f.chinese.display("于是\n张飞也加入队列"), "Zhang Fei joins")
	await snap("02c-joined")
	pages()
	check(f.s.order == party + [3] and app.bgm.current_track == 0x18, "Zhang Fei")
	talk(22, 12)
	check(ui.pages.size() == 3 and ui.pages[2] == "董承：请多加小心", "Dong Cheng")
	pages()
	for id in f.s.order:
		army.equip_set(id, true)
	record(1)
	go(21, 29)
	check(c.code == "00", "exit city")
	train()
	if escorted:
		rest_in_xuzhou()
		f.encounters = false
	if "--early" in OS.get_cmdline_user_args():
		get_map()
		if not failures and escorted:
			check(army.transfer(f.s.key_items, 0, army.bag(240)) == "重要物品不能转交", "cannot hand map to Lu Zhao")
			check(
				not army.bag(240).has([Chapter.MAP, 1, false]) and c.roster.carries(Chapter.MAP),
				"shared before envoys leave"
			)
	talk(340, 143)
	await snap("03-ji-ling")
	battle(0)
	record(2)
	talk(356, 101)
	battle(1)
	if not failures:
		rest_in_xuzhou()
		f.encounters = false
	go(356, 93)
	check(c.code == "04", "enter Xuzhou cave")
	talk(16, 18)
	battle(2)
	check(c.step == Step.RETURN, "return after Yuan Shu")
	record(3)
	go(13, 89)
	if not failures:
		walk(Vector2i.DOWN)
	check(c.code == "00", "leave cave south")
	go(321, 118)
	check((ui.mode == ui.Mode.TALK) == escorted, "farewell only if recruited")
	if escorted:
		check(c.code == "00" and cell() == Vector2i(321, 118), "farewell precedes entry")
		check(ui.pages.size() == 4, "JP #118 farewell")
		for i in 4:
			key(KEY_Z)
		var gate: Vector2 = app.pos
		for role in [0x102, 0x103]:
			var envoy = app.people.by_role(role)
			check(
				ui.mode == ui.Mode.APPROACH and envoy != null and envoy.at == gate,
				"one envoy at gate " + str(role)
			)
			if not envoy:
				break
			check(app.people.by_role(0x103 if role == 0x102 else 0x102) == null, "single envoy")
			var body = envoy.body
			key(KEY_Z)
			key(KEY_ENTER)
			check(c.motion.actor == envoy and envoy.at == gate and c.code == "00", "no input skip")
			var last: int = c.motion.exit_hide_frame
			check(last >= 72 and c.motion.exit_end_frame == last + 8, "minimum FC distance and final pause")
			for frame in range(1, last + 1):
				ui.advance(1. / 60.)
				if frame < last:
					check(
						envoy.at == gate + Vector2.DOWN * frame * 2 and app.pos == gate,
						"farewell frame " + str(frame)
					)
					check(envoy.face == Vector2.DOWN, "both leave due south " + str(frame))
				if frame == 16:
					await snap("03a-farewell" if role == 0x102 else "03b-luzhao")
				if frame == 40:
					await snap("03a-road" if role == 0x102 else "03b-road")
			check(not is_instance_valid(body) and app.people.by_role(role) == null, "clear departed actor")
			ui.advance(7. / 60.)
			check(
				c.code == "00" and ui.mode == ui.Mode.APPROACH and c.motion.actor == null,
				"hold through the last step"
			)
			ui.advance(1. / 60.)
	pages()
	check(f.s.flags.has("left_gear") == escorted, "no phantom bags")
	check(c.code == "02" and c.step == Step.CHE_ZHOU and f.s.order == [1, 2, 3], "envoys leave")
	if "--early" in OS.get_cmdline_user_args():
		check(c.roster.carries(Chapter.MAP), "map remains after departure")
	record(4)
	if not failures:
		rest_in_xuzhou(true)
	talk(20, 27)
	if not failures:
		check(ui.words.text.contains("车胄"), "warning")
	pages()
	talk(22, 10)
	battle(3)
	if not failures:
		var book: Array = f.EnemyBook.units(army)
		check(
			book.size() == 11 and book[0].id == 241 and book[2].id == 105 and book[2].wins == 2,
			"only defeated officers, both Ji Ling battles"
		)
		if shots:
			ui.home()
			f.open_enemy_book()
			key(KEY_RIGHT)
			check(
				f.current.extra.positions.size() >= (16 if escorted else 14) and f.current.rows[17] == "？？？",
				"locked after Che Zhou"
			)
			await snap("04-enemy-book")
			for i in 3:
				key(KEY_DOWN)
			await snap("04-uncollected")
			f.close()
			ui.resume_game()
	talk(20, 27)
	await snap("04-chen")
	yes()
	check(f.s.order == [1, 2, 3, 7] and app.bgm.current_track == 0x18, "Chen Deng")
	if not failures:
		check(
			(
				army.gear(7)[0] == 8
				if escorted
				else (army.bag(7) == army.db.bags["201"] and not army.loadout(7))
			),
			"Chen Deng uses slot 2"
		)
	record(5)
	go(21, 29)
	if not failures:
		await siege()
	check(c.step == Step.LETTER and f.s.order == [1, 7], "brothers separated")
	check(f.s.get("enemy_book", []).size() == 11, "no siege unlocks")
	await snap("06-after-siege")
	record(6)
	teacher()
	if not c.has_map() and not failures:
		check(c.step == Step.LETTER and f.s.flags.get("asked_map", false), "no map hint")
		leave_teacher()
		get_map()
		teacher()
	check(f.s.key_items.count(Chapter.LETTER) == 1 and not ui.busy(), "one letter, no exchange required")
	check(
		c.step == Step.FERRY and c.roster.carries(Chapter.LETTER) and app.bgm.current_track == 0x18,
		"letter and celebration"
	)
	record(7)
	leave_teacher()
	go(356, 93)
	go(22, 18)
	check(c.code == "00" and cell() == Vector2i(355, 86), "exit north")
	go(358, 78)
	check(not ui.busy(), "pier waits for north input")
	walk(Vector2i.UP)
	check(ui.mode == ui.Mode.SAIL, "board")
	check(c.ferry.embarking and app.bgm.current_track != 0x12, "land track while boarding")
	if not failures:
		for i in 700:
			if ui.mode != ui.Mode.SAIL or c.ferry.waiting:
				break
			ui.advance(1. / 60.)
			if i == 21:
				await snap("07-gather")
			if i == 47:
				check(app.bgm.current_track == 0x12 and app.bgm.playing, "ship track after gathering")
			if i == 90:
				await snap("07-ferry")
			if i >= 15 and ui.mode == ui.Mode.SAIL:
				check(app.grid.get_pixelv(cell()).g8 == 10, "sail on water")
		check(c.ferry.waiting and cell() == Vector2i(286, 73), "wait for Up at north berth")
		check(app.bgm.current_track == 0x12, "ship track until landing")
		check(not app.get_node("Overlay/Caption").visible, "no boarding HUD")
		Input.action_press("ui_up")
		for i in 28:
			ui.advance(1. / 60.)
		Input.action_release("ui_up")
	check(cell() == Vector2i(286, 72) and f.s.chapter == 1 and c.step == Step.COMPLETE, "land in Hebei")
	check(app.bgm.current_track == 1, "land restores field music")
	record(8)
	await snap("08-hebei")
	if not failures:
		go(320, 29)
		check(c.code == "09", "Guan Ding village")
		go(5, 15)
		check(c.code == "00" and cell() == Vector2i(320, 29), "Guan Ding gate")
		go(319, 20)
		check(c.code == "10" and c.step == Step.COMPLETE, "Jizhou city without starting chapter 2")
		check(app.people.active.size() == 4, "Jizhou only permanent residents")
		record(8)
		check(app.people.active.size() == 4, "Jizhou only permanent residents after reload")
		await snap("09-jizhou")
	for slot in range(1, 9):
		f.records.erase(slot)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(f.records.folder))
	print("CHAPTER ONE ", checks, " checks, ", walks, " steps, ", failures, " failures")
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(failures > 0))
