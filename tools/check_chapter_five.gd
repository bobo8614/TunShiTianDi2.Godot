extends SceneTree
## 第五章「平定荆襄」以两条路线实走夷陵、襄阳、兵符与南郡决战、樊城吕布与
## 锦囊之计、四郡连克（零陵桂阳武陵长沙）、黄忠魏延入队、吕布叛亡、
## 新野会盟收束，覆盖兵符有无、临时队伍、团灭回程和旧存档。
const ChapterOne = preload("res://game/story/chapter_one.gd")
const Two = preload("res://game/story/chapter_two.gd")
const Three = preload("res://game/story/chapter_three.gd")
const Four = preload("res://game/story/chapter_four.gd")
const Five = preload("res://game/story/chapter_five.gd")
const Step = Five.Step
const DIRS = [Vector2i.DOWN, Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT]
var app
var ui
var c
var f
var army
var failures := 0
var checks := 0
var checked_lure := false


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


func warp(map_code: String, x: int, y: int):
	app.open_map(app.by_code[map_code])
	app.pos = Vector2(x, y) * 16 + Vector2(8, 8)
	app.form_up(Vector2.UP)
	c.arrived("", false)


func walk(d: Vector2i):
	app.gate_delay = 0.
	app.walk(Vector2(d), app.step_seconds(), 1)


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


func pages():
	for tick in 4000:
		if not ui.busy():
			return
		if ui.mode == ui.Mode.APPROACH:
			if app.people.cue == "lure_run" and not checked_lure:
				checked_lure = true
				var hero = app.people.by_role(2)
				check(
					(
						hero != null
						and hero.id == 367
						and hero.face == Vector2.DOWN
						and cast_at(367) == Vector2i(241, 230)
					),
					"Guan Yu already facing south at fade in"
				)
				check(
					hero != null and hero.sheet.plain == f.army.sheet(2).plain,
					"$ADEE uses Guan Yu's own walking frames"
				)
			if app.people.cue in ["ren_leaves", "ren_arrives"] and c.walk_scene.ticks == 0:
				var general = app.people.by_role(107)
				check(
					(
						general != null
						and general.id == 5
						and general.data.name == "曹仁"
						and general.sheet.plain == f.army.sheet(107).plain
					),
					"$A3B9/$A45B use Cao Ren in both shots"
				)
			ui.advance(1. / 60.)
			continue
		if ui.mode != ui.Mode.TALK:
			return
		key(KEY_Z)
		app._process(1. / 60.)
		f.advance(1. / 60.)
		ui.advance(1. / 60.)
	check(false, "dialogue loop")


func yes():
	if failures:
		return
	pages()
	check(f.current.get("id", "") == "confirm", "yes/no")
	key(KEY_Z)
	pages()


func no():
	if failures:
		return
	pages()
	check(f.current.get("id", "") == "confirm", "yes/no")
	key(KEY_DOWN)
	key(KEY_Z)
	pages()


func approach(x: int, y: int):
	if failures:
		return
	go(x, y, true)
	if failures:
		return
	key(KEY_Z)
	check(ui.busy(), "talk to " + str(Vector2i(x, y)))
	pages()


func greet(slot: int):
	if failures:
		return
	for a in app.people.active:
		if a.id == slot:
			var q := Vector2i(a.cell / 16)
			approach(q.x, q.y)
			return
	check(false, "missing speaker " + str(slot))


func sail(n: int):
	if failures:
		return
	var a: Vector2i = c.ferry.source(n)
	go(a.x, a.y)
	check(cell() == a, "ferry source " + str(n))
	walk(Vector2i(c.ferry.outward[a]))
	check(c.ferry.sailing and c.ferry.number == n, "depart " + str(n))
	for tick in 1800:
		if not c.ferry.sailing:
			break
		c.advance_ferry(1. / 60., c.ferry.ashore)
	check(cell() == c.ferry.destination(n) and not c.ferry.sailing, "landing " + str(n))


func leave_hall(x := 7):
	if failures:
		return
	go(x, 29)
	walk(Vector2i.DOWN)


func march_to(x: int, y: int, expected: String):
	if failures:
		return
	go(x, y)
	check(
		c.code == expected or (c.code in ["00", "01"] and expected in ["00", "01"]),
		"enter " + expected + " via " + str(Vector2i(x, y))
	)


func contact(x: int, y: int, group: int):
	if failures:
		return
	go(x, y)
	battle(group)


func begin(group: int):
	if failures:
		return
	army.rng.seed = 0xFC200 + group
	pages()
	check(ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == group, "encounter " + str(group))
	if failures:
		return
	key(KEY_Z)
	for i in 400:
		if f.combat and not ui.wipe.visible and f.current.get("id") != "siege":
			break
		ui.advance(1. / 60.)
	check(f.combat and f.fight.fixed == group, "battle " + str(group))
	if failures:
		return
	var expected: Array = army.db.battles[group].filter(func(id): return id != 0)
	check(f.fight.sides[1].map(func(u): return u.id) == expected, "enemy formation " + str(group))
	if group in [53, 54]:
		var first_line := "已经追上来了" if group == 53 else "还不死心"
		check(
			f.fight.message.contains(first_line),
			"first attack vs retry dialogue " + str(group) + " " + f.fight.message
		)
	for u in f.fight.sides[1]:
		u.sp = 0
	print("BATTLE ", group, " at ", c.code, cell(), " allies ", f.s.order, " enemy ", expected)


func combat_pages():
	if failures:
		return
	for tick in 80:
		if not f.combat or f.current.get("id", "") != "battle_text":
			return
		key(KEY_Z)
	check(false, "battle text loop")


func battle(group: int):
	if failures:
		return
	begin(group)
	if failures:
		return
	if group == 40:
		check(f.s.order == [67, 57, 58, 59, 61], "Lu Bu's attacking force")
	if group == 48:
		check(f.s.order == [8, 67] and f.fight.sides[0].size() == 2, "banquet rescue party")
	if group == 44:
		check(not f.fight.sides[0].any(func(u): return u.id == 2), "Guan Yu out luring Lu Bu")
	var old_hp: int = army.member(2).hp
	var old_money := [f.s.gold, f.s.xp]
	if group == 50:
		check(
			f.fight.sides[0].size() == 1 and f.fight.sides[0][0].hp == 100 and f.fight.sides[1][0].hp == 100,
			"100 soldier duel"
		)
	# 战斗按实际指令循环。降低敌方兵力、保住友军以单独核验旗位、编成和走位。
	for u in f.fight.sides[1]:
		if group != 50:
			u.hp = 1
	for tick in 6000:
		if not f.combat or f.current.id == "result":
			break
		for u in f.fight.sides[0]:
			u.hp = u.max_hp
		if f.current.id == "battle":
			f.current.pos = 0 if f.fight.duel() else 1
			key(KEY_Z)
			if f.current.id == "target":
				key(KEY_Z)
		elif f.current.id == "battle_text" or f.fight.reinforcement_page:
			key(KEY_Z)
		elif f.current.id == "confirm":
			check(false, "unexpected item prompt " + f.current.title)
			return
		f.advance(3.)
	if group in [34, 38, 40, 42, 44, 48, 49, 50]:
		check(
			not f.combat and f.fight.ended == "win" and [f.s.gold, f.s.xp] == old_money,
			"story victory " + str(group)
		)
	else:
		check(f.current.get("id", "") == "result" and f.fight.ended == "win", "victory " + str(group))
	if failures:
		return
	if group == 50:
		check(f.fight.round_no == 2 and army.member(2).hp == old_hp, "duel restores troops")
	if f.combat:
		preload("res://tools/support/result_pages.gd").read_all(f, key, check)
	pages()


func lose_battle(group: int):
	if failures:
		return
	begin(group)
	if failures:
		return
	combat_pages()
	if f.current.get("id", "") == "confirm":
		key(KEY_X)
	# 只控制战败这一结果，走实战结算及正常复归入口。
	for u in f.fight.sides[0]:
		f.fight.set_hp(u, 0)
	f.fight.ended = "lose"
	f.settle()
	check(f.fight.ended == "lose" and f.current.id == "result", "defeat " + str(group))
	key(KEY_Z)
	pages()


func withdraw_fan():
	if failures:
		return
	go(241, 230)
	begin(41)
	if failures:
		return
	combat_pages()
	# $9BBD 先打一轮才准撤退。首轮立即撤退失败时敌方行动。
	var spoke := false
	for tick in 600:
		if not f.combat:
			break
		if f.current.id == "battle":
			f.current.pos = 5
			key(KEY_Z)
		elif f.current.id == "battle_text":
			if f.fight.message.contains("吕布之勇"):
				spoke = true
				check(
					f.fight.actor.id == f.fight.live(0)[0].id,
					"Fan withdrawal speaker is first living fighter"
				)
			key(KEY_Z)
		f.advance(.3)
		ui.advance(1. / 60.)
	check(spoke and not f.combat and f.fight.ended == "escape", "first round warning and retreat")
	pages()
	check(c.step == Step.JINNANG and f.s.flags.get("done_41", false), "return to Nanjun")


func wait_for_orders():
	for i in 400:
		if f.current.id == "battle_text":
			key(KEY_Z)
		elif f.current.id in ["siege", "play"]:
			f.advance(.2)
		else:
			break
	check(f.current.id == "battle" and not ui.box.visible, "no automatic bag prompt " + f.current.id)


func open_stratagem():
	wait_for_orders()
	if failures:
		return
	var holder := 0
	for i in 5:
		if f.current.id not in ["battle", "action"]:
			break
		var id: int = f.chosen.id
		var index: int = army.bag_index(id, 0x77)
		if index < 0:
			if f.current.id == "battle":
				f.current.pos = 0
				key(KEY_Z)
				key(KEY_Z)
			else:
				f.current.pos = 4
				key(KEY_Z)
			continue
		holder = id
		f.current.pos = 4 if f.current.id == "battle" else 3
		key(KEY_Z)
		check(f.current.id == "consume" and f.current.extra.items == army.bag(id), "real bag items")
		if failures:
			return
		f.current.pos = index
		key(KEY_Z)
		check(
			army.bag_index(id, 0x77) == index and not f.fight.ended, "ordering does not spend the stratagem"
		)
	check(holder > 0 and f.current.id == "play", "bag carrier ordered")
	if failures:
		return
	for tick in 100:
		if f.current.id != "play":
			break
		f.advance(2.)
	check(
		f.current.id == "battle_text" and f.fight.message.begins_with(army.who(holder) + "打开锦囊"),
		"actual reader " + f.fight.message
	)


func lure():
	if failures:
		return
	go(241, 230)
	begin(42)
	if failures:
		return
	combat_pages()
	open_stratagem()
	if failures:
		return
	combat_pages()
	pages()
	var gold: int = f.s.gold
	check(
		checked_lure and cast_at(367) == Vector2i(241, 237) and cast_at(504) == Vector2i(241, 236),
		"Lu Bu one tile behind after pursuit"
	)
	begin(43)
	if failures:
		return
	combat_pages()
	pages()
	check(
		cast_at(367) == Vector2i(241, 237) and cast_at(504) == Vector2i(241, 231), "Lu Bu returns five tiles"
	)
	check(not f.combat and f.s.gold == gold and not f.s.flags.has("done_43"), "no fake kill/loot in pursuit")
	battle(44)
	check(c.step == Step.LINGLING and cell() == Vector2i(241, 231), "Fancheng gate and cave open")


func inject(ids: Array, level: int):
	f.army.reset(true)
	f.s.level = level
	# 默认注入第四章完结态（flow 用入房过渡开章）；defeat_flow 自行覆写 chapter=5。
	f.s.chapter = 4 if level > 3 else 5
	f.s.flags.chapter_one = ChapterOne.Step.COMPLETE
	f.s.flags.chapter_two = Two.Step.COMPLETE
	f.s.flags.chapter_two_view = "liu"
	f.s.flags.chapter_three = Three.Step.COMPLETE
	f.s.flags.chapter_four = Four.Step.COMPLETE
	for id in ids:
		if id in f.s.order:
			continue
		f.s.order.append(id)
		f.s.members[str(id)] = {"hp": f.army.maximum(id), "bag": []}


func topup():
	f.s.level = 99
	for id in f.s.order + f.s.reserve:
		f.army.member(id).hp = f.army.maximum(id)


func begin_five():
	inject([2, 3, 8, 9, 11, 12], 99)
	if "--rift" in OS.get_cmdline_user_args():
		f.s.flags.rift_letter = true
		for id in c.Rift.CHAISANG:
			c.roster.join(id)
			f.s.flags["rift_join_%d" % id] = true
	c.transfer_party(["50", Vector2i(23, 6), "38", Vector2i(14, 14), Vector2i(247, 202)])
	c.arrived("", false)
	pages()
	check(f.s.chapter == 5 and c.step == Step.TALLY and c.code == "50", "Jiangxia council")


func bowang(outbound := true):
	if failures:
		return
	if outbound:
		march_to(217, 161, "05")
		march_to(5, 60, "00")
	else:
		march_to(217, 162, "05")
		march_to(64, 9, "00")


func innkeeper_hint():
	leave_hall(23)
	check(c.code == "38" and cell() == Vector2i(14, 14), "Jiangxia street")
	greet(220)
	no()
	check(not f.s.flags.get("tally_hint", false), "decline hint")
	f.s.gold = 499
	greet(220)
	yes()
	check(f.s.gold == 499 and not c.roster.carries(0x76), "insufficient gold")
	f.s.gold = 500
	greet(220)
	yes()
	check(
		f.s.flags.get("tally_hint", false) and not c.roster.carries(0x76) and f.s.gold == 0,
		"paid for a clue only"
	)
	check(not app.people.active.any(func(a): return a.id == 220), "seller goes away")
	march_to(15, 29, "00")


func visit_yiji():
	march_to(233, 140, "3B")
	check(app.people.by_role(13) != null, "Yi Ji in Xinye")
	greet(243)
	no()
	check(not f.s.flags.get("yiji_done", false) and app.people.by_role(13) != null, "decline Yi Ji")
	greet(243)
	yes()
	check(
		not app.people.by_role(13) and 13 in f.s.order + f.s.reserve and f.s.flags.get("yiji_done", false),
		"Yi Ji joins"
	)
	march_to(15, 29, "00")


func get_tally():
	contact(237, 159, 37)
	march_to(237, 159, "1C")
	march_to(32, 7, "21")
	go(23, 6)
	if failures:
		return
	f.investigate()
	pages()
	check(c.roster.carries(0x76), "find tally in Jingzhou")
	leave_hall(23)
	march_to(31, 29, "00")


func inner_gates():
	bowang()
	go(203, 168)
	check(
		c.roster.carries(0x76) and f.s.flags.get("tally_shown", false),
		"tally checked without item prompt or step replay"
	)
	if failures:
		return
	check(c.code == "39" and ui.mode == ui.Mode.APPROACH, "Xiahou Dun comes out")
	battle(35)
	check(not app.people.by_role(108), "Xiahou Dun disappears")
	march_to(31, 14, "00")
	record(5)
	sail(14)
	march_to(189, 262, "41")
	battle(36)
	check(c.step == Step.NANJUN and not app.people.by_role(150), "Yiling and isolation")
	check(c.roster.carries(0x76) and f.s.flags.get("tally_shown", false), "show once across both cities")
	march_to(9, 29, "00")


func through_nan():
	if failures:
		return
	var saved: Array = f.s.order.duplicate()
	contact(247, 247, 38)
	battle(40)
	check(
		f.s.order == saved and not f.s.members.has("67") and cell() == Vector2i(247, 248),
		"return with original party"
	)
	march_to(247, 247, "42")
	check(
		not app.people.active.any(func(a): return a.id == 267) and f.s.flags.recovery == 13,
		"no early invitation"
	)
	march_to(17, 0, "00")
	withdraw_fan()
	march_to(247, 247, "42")
	go(25, 11)
	app.facing[0] = Vector2.UP
	key(KEY_Z)
	pages()
	if failures:
		return
	check(cast_at(267) == Vector2i(26, 7), "teacher's student clears door")
	record(5)
	check(cast_at(267) == Vector2i(26, 7) and app.people.cue == "pang_open", "student stays aside after load")
	march_to(25, 5, "R47-26")
	greet(79)
	check(c.roster.carries(0x77) and f.s.flags.get("jinnang_done", false), "receive stratagem")
	march_to(5, 14, "42")
	check(not app.people.active.any(func(a): return a.id == 267), "student leaves after gift")
	march_to(17, 0, "00")
	record(5)
	lure()


func cast_at(slot: int) -> Vector2i:
	for a in app.people.active:
		if a.id == slot:
			return Vector2i(a.cell / 16)
	return Vector2i(-1, -1)


func cave(east := true):
	if failures:
		return
	march_to(260 if east else 266, 233, "51")
	go(47 if east else 0, 17)
	walk(Vector2i.RIGHT if east else Vector2i.LEFT)
	check(c.code == "00" and cell() == Vector2i(266 if east else 260, 233), "cross south passage")


func ma_home(report := false):
	march_to(274, 229, "P49-9")
	march_to(23, 21, "R47-8")
	if failures:
		return
	check(not app.people.by_role(252), "messenger waits offscreen")
	record(5)
	check(
		cast_at(80) == Vector2i(8, 11) and cast_at(81) == Vector2i(9, 11),
		"both students wait before greeting"
	)
	greet(81)
	check(cast_at(80) == Vector2i(7, 11) and cast_at(81) == Vector2i(10, 11), "both students step aside")
	record(5)
	check(cast_at(80) == Vector2i(7, 11) and cast_at(81) == Vector2i(10, 11), "load before entering")
	go(8, 4)
	if not report:
		greet(82)
		check(
			f.s.flags.get("met_ma", false) and not f.s.flags.get("lv_rebel", false),
			"talk to Ma Liang before conquest"
		)
		greet(83)
	else:
		check(app.people.by_role(252) != null, "reporter at row four")
		pages()
		check(not app.people.by_role(252) and f.s.flags.get("lv_rebel", false), "reporter leaves")
	record(5)
	check(
		cast_at(80) == Vector2i(7, 11) and cast_at(81) == Vector2i(10, 11) and app.people.cue == "ma_open",
		"exit after indoor save"
	)
	var saved: Dictionary = f.records.snapshot()
	check(saved.get("students_aside") == true and f.records.valid(saved), "save open door")
	saved.students_aside = "invalid"
	check(not f.records.valid(saved), "reject malformed door state")
	saved.erase("students_aside")
	check(f.records.valid(saved), "accept legacy indoor save")
	go(9, 14)
	walk(Vector2i.DOWN)
	check(c.code == "P49-9", "leave house")
	march_to(23, 30, "00")


func guiyang():
	if failures:
		return
	go(297, 283, true)
	var before := cell()
	walk(Vector2i(app.facing[0]))
	check(cell() == before and not ui.busy(), "guard blocks Guiyang gate")
	key(KEY_Z)
	battle(47)
	if failures:
		return
	var order: Array = f.s.order.duplicate()
	march_to(297, 283, "46")
	check(ui.mode == ui.Mode.APPROACH, "welcome at the town gate")
	pages()
	check(c.code == "9E" and cell() == Vector2i(7, 22), "invited into hall")
	battle(48)
	if failures:
		return
	order.erase(8)
	order.append(8)
	check(
		(
			f.s.order == order
			and army.member(8).hp == army.maximum(8)
			and not f.s.members.has("67")
			and not f.s.flags.has("vanguard")
		),
		"Lv Bu stays, Kongming back at tail"
	)
	check(c.code == "9E" and cell() == Vector2i(7, 6) and app.people.by_role(278) != null, "Guiyang defender")
	if f.s.flags.get("rift_letter", false):
		greet(505)
		yes()
		check(f.s.members.has("67") and not app.people.by_role(278), "Guiyang letter after banquet")
		# 只换下可离队的武将，保留赴宴后位于队尾的诸葛亮。
		var next: Array = f.s.order.duplicate()
		next.erase(13)
		c.roster.arrange([67] + next)
		c.roster.sync_story()
		check(f.s.order.front() == 67 and 8 in f.s.order, "Lü Bu leads with story officers intact")
		f.update_walk()
	else:
		greet(505)
		check(not ui.busy() and not f.s.members.has("67"), "no extra recruitment")
	leave_hall()
	check(c.code == "46" and cell() == Vector2i(14, 17), "return to actual hall door")
	march_to(14, 29, "00")


func wuling():
	check(c.goal().contains("武陵西南海岸"), "Gong Zhi southwest of Wuling")
	march_to(240, 303, "V3D-16-25")
	greet(251)
	no()
	check(app.people.by_role(56) != null, "Gong stays when declined")
	greet(251)
	yes()
	check(not app.people.by_role(56), "Gong leaves shore")
	march_to(32, 5, "00")
	march_to(261, 294, "47")
	if failures:
		return
	check(app.people.active.size() == 1 and app.people.by_role(55) != null, "guarding Jin Xuan")
	check(not app.valid(Vector2(13.5, 25.5) * 16), "bridge up")
	go(13, 35)
	app.facing[0] = Vector2.UP
	key(KEY_Z)
	battle(49)
	check(
		f.s.flags.recovery == 17 and app.valid(Vector2(13.5, 25.5) * 16) and cell() == Vector2i(13, 29),
		"bridge lowered"
	)
	go(12, 22)
	check(cell() == Vector2i(12, 22), "can walk across drawbridge")
	check(
		(
			not app.people.by_role(55)
			and app.people.active.size() == 7
			and app.people.by_role(56).cell == Vector2(13.5, 23.5) * 16
		),
		"Gong Zhi and townsfolk move in"
	)
	if f.s.flags.get("rift_letter", false):
		march_to(20, 9, "5B")
		go(7, 6)
		app.facing[0] = Vector2.UP
		key(KEY_Z)
		yes()
		check(f.s.members.has("55"), "Wuling empty seat after bridge")
		leave_hall()
		check(c.code == "47", "back to Wuling")
	go(13, 44)
	walk(Vector2i.DOWN)
	check(c.code in ["00", "01"], "leave Wuling")


func changsha():
	if failures:
		return
	go(217, 288, true)
	var before := cell()
	walk(Vector2i(app.facing[0]))
	check(cell() == before and not ui.busy(), "guard blocks Changsha")
	key(KEY_Z)
	battle(50)
	check(not app.people.by_role(70), "Huang Zhong leaves gate")
	contact(217, 288, 51)
	march_to(217, 288, "45")
	greet(286)
	no()
	check(not f.s.members.has("69") and f.current.get("id", "") == "confirm", "Wei Yan repeats after refusal")
	yes()
	check(69 in f.s.order + f.s.reserve, "Wei Yan joins")
	march_to(23, 22, "R47-10")
	greet(207)
	check(
		f.s.flags.get("bow_requested", false) and not c.roster.carries(0x78) and not ui.busy(),
		"Yang You bow errand"
	)
	army.stash(0x46, 1)
	f.s.flags.bow_found = true
	greet(207)
	check(
		not ui.busy() and not f.s.members.has("70") and not c.roster.carries(0x78),
		"neither the equipable bow nor a stale flag recruits Huang Zhong"
	)
	f.s.flags.erase("bow_found")
	march_to(8, 14, "45")
	march_to(7, 29, "00")
	march_to(184, 281, "3E")
	march_to(4, 3, "V3E-20-107")
	march_to(22, 2, "3E")
	go(18, 4)
	if failures:
		return
	f.investigate()
	pages()
	check(c.roster.carries(0x78), "bow chest")
	march_to(20, 3, "V3E-20-107")
	march_to(2, 4, "3E")
	go(47, 3)
	walk(Vector2i.RIGHT)
	check(c.code in ["00", "01"], "bow cave exit")
	march_to(217, 288, "45")
	march_to(23, 22, "R47-10")
	greet(207)
	check(ui.words.text == "是否使用养由弓？", "bow prompt")
	no()
	check(c.roster.carries(0x78) and not f.s.members.has("70"), "keep bow")
	greet(207)
	yes()
	check((70 in f.s.order + f.s.reserve) and not c.roster.carries(0x78), "Huang Zhong joins")
	check(f.s.armory.has([0x46, 1, false]), "the quest bow never consumes the equipment bow")
	march_to(8, 14, "45")
	march_to(7, 29, "00")


func rebel():
	if failures:
		return
	check(c.step == Step.REBEL and not f.s.flags.get("lv_rebel", false), "ready to report")
	ma_home(true)
	if failures:
		return
	if f.s.flags.get("rift_letter", false):
		check(67 in f.s.reserve and not 67 in f.s.order, "no Lü Bu mirror match")
		record(5)
	contact(297, 283, 52)
	contact(291, 245, 53)
	contact(297, 256, 55)
	if f.s.flags.get("rift_letter", false):
		check(
			c.step == Step.ALLIANCE and 67 in f.s.reserve and not army.Deployment.stationed(f.s, 67),
			"Lü Bu released from reserve"
		)
	else:
		check(c.step == Step.ALLIANCE and not (67 in f.s.order + f.s.reserve), "Lv Bu defeated")
	var saved_code: String = c.code
	var saved_cell := cell()
	warp("R47-8", 8, 12)
	check(not app.people.by_slot(82) and not app.people.by_slot(83), "Ma brothers left home after battle 55")
	greet(80)
	check("\f".join(ui.pages) == c.text_for("59d"), "student reports departure for Xinye")
	warp(saved_code, saved_cell.x, saved_cell.y)
	cave(false)
	march_to(247, 247, "42")
	march_to(17, 29, "00")
	sail(15)
	bowang(false)
	march_to(233, 140, "3C")
	march_to(23, 11, "92")
	if failures:
		return
	approach(7, 5)
	greet(454)
	check(
		app.people.by_role(16) != null and not app.people.by_role(17) and not f.s.members.has("17"),
		"Ma Su waits off screen for Ma Liang"
	)
	greet(453)
	check(16 in f.s.order + f.s.reserve and 17 in f.s.order + f.s.reserve, "Ma Liang and Ma Su join")
	check(f.s.flags.get("alliance_done", false) and c.step == Step.COMPLETE, "chapter five complete")
	check(8 not in f.s.order, "Kongming stays in Jingzhou")
	if f.s.flags.get("rift_letter", false):
		for id in c.Rift.CHAISANG + [67, 55]:
			check((f.s.order + f.s.reserve).count(id) == 1, "alliance guest " + str(id))


func southern_route():
	if failures:
		return
	cave()
	ma_home()
	contact(291, 245, 45)
	contact(297, 256, 46)
	check(c.step == Step.GUIYANG, "Lingling falls")
	guiyang()
	check(c.step == Step.WULING, "Guiyang submits")
	record(5)
	wuling()
	check(c.step == Step.CHANGSHA, "Wuling pledges allegiance")
	changsha()
	record(5)
	rebel()


func flow():
	begin_five()
	innkeeper_hint()
	visit_yiji()
	get_tally()
	inner_gates()
	through_nan()
	southern_route()


func defeat_flow():
	if failures:
		return
	# 江夏直接出发，不买消息、不取兵符，先打城门重兵。不能重复触发城内战。
	begin_five()
	leave_hall(23)
	march_to(15, 29, "00")
	bowang()
	contact(203, 168, 39)
	march_to(203, 168, "39")
	check(not ui.busy() and not app.people.by_role(108), "no second battle in Xiangyang")
	march_to(31, 14, "00")
	sail(14)
	go(189, 262)
	lose_battle(33)
	check(
		c.code == "50" and cell() == Vector2i(23, 6) and c.ferry_route() == 14,
		"Yiling defeat returns to Jiangxia, northern boat"
	)
	if failures:
		return
	record(5)
	leave_hall(23)
	march_to(15, 29, "00")
	bowang()
	sail(14)
	contact(189, 262, 33)
	march_to(189, 262, "41")
	check(not ui.busy() and not app.people.by_role(150), "no second battle in Yiling")
	march_to(9, 29, "00")
	var original: Array = f.s.order.duplicate()
	contact(247, 247, 34)
	lose_battle(40)
	check(
		c.code == "50" and cell() == Vector2i(23, 6) and f.s.order == original and not f.s.members.has("67"),
		"vanguard loss restores party"
	)
	if failures:
		return
	record(5)
	leave_hall(23)
	march_to(15, 29, "00")
	bowang()
	sail(14)
	contact(247, 247, 34)
	battle(40)
	march_to(247, 247, "42")
	march_to(17, 0, "00")
	go(241, 230)
	lose_battle(41)
	check(
		c.code == "5B" and f.s.flags.recovery == 13 and not f.s.flags.has("done_41"),
		"no retreat credit on defeat"
	)
	if failures:
		return
	topup()
	leave_hall()
	march_to(17, 0, "00")
	withdraw_fan()
	# 没取锦囊也可再战，战败回南郡找庞统。
	go(241, 230)
	lose_battle(42)
	check(
		c.code == "5B" and f.s.flags.recovery == 13 and c.step == Step.JINNANG,
		"Fancheng retry without stratagem"
	)
	if failures:
		return
	topup()
	leave_hall()
	go(25, 11)
	app.facing[0] = Vector2.UP
	key(KEY_Z)
	pages()
	march_to(25, 5, "R47-26")
	greet(79)
	march_to(5, 14, "42")
	march_to(17, 0, "00")
	go(241, 230)
	begin(42)
	combat_pages()
	if failures:
		return
	wait_for_orders()
	if failures:
		return
	check(f.combat and not ui.box.visible and c.roster.carries(0x77), "can fight instead")
	for u in f.fight.sides[0]:
		f.fight.set_hp(u, 0)
	f.fight.ended = "lose"
	f.settle()
	key(KEY_Z)
	pages()
	check(c.code == "5B" and c.roster.carries(0x77), "keep item after defeat")
	topup()
	leave_hall()
	march_to(17, 0, "00")
	go(241, 230)
	begin(42)
	combat_pages()
	if failures:
		return
	open_stratagem()
	if failures:
		return
	combat_pages()
	pages()
	begin(43)
	combat_pages()
	pages()
	lose_battle(44)
	check(
		c.code == "5B" and c.roster.carries(0x77) and not f.s.flags.has("fan_taken"),
		"ambush failure permits second attempt"
	)
	if failures:
		return
	topup()
	record(5)
	leave_hall()
	march_to(17, 0, "00")
	lure()
	if failures:
		return
	# 未会伊籍也可先取四郡。零陵先入城登记复归点，再去桂阳上前交谈。
	cave()
	contact(291, 245, 45)
	contact(297, 256, 46)
	march_to(297, 256, "43")
	march_to(11, 29, "00")
	approach(297, 283)
	lose_battle(47)
	check(c.code == "5B" and f.s.flags.recovery == 15, "outside Guiyang, still Lingling")
	if failures:
		return
	topup()
	leave_hall()
	march_to(11, 29, "01")
	approach(297, 283)
	battle(47)
	go(297, 283)
	lose_battle(48)
	original.erase(8)
	original.append(8)
	check(
		c.code == "9E" and cell() == Vector2i(7, 6) and f.s.flags.recovery == 16,
		"banquet defeat returns to Guiyang hall"
	)
	check(
		f.s.order == original and not f.s.members.has("67") and not f.s.flags.has("vanguard"),
		"no guest or gear leak on defeat"
	)
	if failures:
		return
	topup()
	record(5)
	leave_hall()
	march_to(14, 29, "01")
	check(cell() == Vector2i(297, 283), "on town entrance after leaving")
	walk(Vector2i.DOWN)
	march_to(297, 283, "46")
	battle(48)
	check(
		f.s.flags.get("banquet_done", false) and f.s.order == original and c.step == Step.WULING,
		"successful banquet repeat"
	)
	if "--rift" in OS.get_cmdline_user_args():
		f.s.flags.rift_letter = true
		greet(505)
		yes()
		check(f.s.members.has("67") and c.Rift.recruited(f.s.flags, 67), "Lü Bu after lost banquet")
	leave_hall()
	march_to(14, 29, "01")
	# 先攻长沙，再回武陵，次序不应被主线目标锁死。
	changsha()
	check(c.step == Step.WULING and not f.s.flags.get("lv_rebel", false), "no early rebellion")
	wuling()
	check(c.step == Step.REBEL, "four cities in another order")
	ma_home(true)
	if failures:
		return
	contact(297, 283, 52)
	go(291, 245)
	lose_battle(53)
	check(
		c.code == "5B" and cell() == Vector2i(7, 6) and f.s.flags.recovery == 17,
		"ambush defeat returns to Wuling"
	)
	check(
		f.s.flags.get("ambush_retry", false) and not f.s.flags.get("done_53", false),
		"enemy forces retreat to second position"
	)
	if "--rift" in OS.get_cmdline_user_args():
		check(
			67 in f.s.reserve and 67 not in f.s.order and army.Deployment.stationed(f.s, 67),
			"guest stays back on failed ambush"
		)
	if failures:
		return
	topup()
	record(5)
	leave_hall()
	check(c.code == "47" and cell() == Vector2i(20, 9), "Wuling palace return tile")
	go(13, 44)
	walk(Vector2i.DOWN)
	check(cell() == Vector2i(261, 294), "back over the drawbridge")
	contact(291, 245, 54)
	contact(297, 256, 55)
	check(c.step == Step.ALLIANCE, "ambush retry reaches Xinye alliance")
	if "--rift" in OS.get_cmdline_user_args():
		check(
			(
				f.s.flags.get("done_54", false)
				and (f.s.order + f.s.reserve).count(67) == 1
				and not army.Deployment.stationed(f.s, 67)
			),
			"retry restores one Lü Bu"
		)


func record(slot: int):
	if failures:
		return
	var old: int = c.step
	var where := cell()
	var order: Array = f.s.order.duplicate()
	var reserve: Array = f.s.reserve.duplicate()
	var code: String = c.code
	check(f.records.write(slot), "save " + str(slot))
	f.army.reset()
	check(f.records.restore(slot), "load " + str(slot))
	check(
		(
			c.step == old
			and cell() == where
			and order == f.s.order
			and reserve == f.s.reserve
			and c.code == code
		),
		"restored state %s -> %s" % [[order, reserve], [f.s.order, f.s.reserve]]
	)


func run():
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
	f.records.folder = "user://chapter5_test_" + str(Time.get_unix_time_from_system())
	await process_frame
	key(KEY_ENTER)
	await process_frame
	key(KEY_ENTER)
	await process_frame
	preload("res://tools/support/dialogue_steps.gd").opening(ui)
	await process_frame
	pages()
	flow()
	defeat_flow()
	record(5)
	print("CHAPTER FIVE ", checks, " checks, ", failures, " failures")
	quit(1 if failures > 0 else 0)
