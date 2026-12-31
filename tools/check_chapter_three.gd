extends SceneTree
## 第三章「荆州三顾与博望」规则层回归：三寨连战、赠新野、夜袭密道、
## 三顾茅庐、博望火战、孔明留守与复归表。地图连通由 warp+arrived 注入。
const ChapterOne = preload("res://game/story/chapter_one.gd")
const Two = preload("res://game/story/chapter_two.gd")
const Three = preload("res://game/story/chapter_three.gd")
const Step = Three.Step
const DIRS = [Vector2i.DOWN, Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT]
var app
var ui
var c
var f
var army
var heard := PackedStringArray()
var failures := 0
var checks := 0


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


func talk(x: int, y: int):
	if failures:
		return
	# 直接贴到武将邻格朝向交谈：室内通路连通已由第一章回归覆盖。
	var target := Vector2i(x, y)
	var placed := false
	for d in DIRS:
		var q: Vector2i = target + Vector2i(d)
		var point := Vector2(q) * 16 + Vector2(8, 8)
		if app.valid(point) and not app.people.occupied(point):
			app.pos = point
			app.form_up(-Vector2(d), true)
			# 玩家落在 target+d，朝向取反对准武将。
			app.facing[0] = -Vector2(d)
			placed = true
			break
	check(placed, "stand beside npc " + str(target))
	if failures:
		return
	key(KEY_Z)
	# 首条指令是 ask 时直接进 COMMAND 选择框。
	check(ui.mode in [ui.Mode.TALK, ui.Mode.COMMAND], "talk " + c.code + " " + str(Vector2i(x, y)))
	if ui.mode == ui.Mode.TALK:
		pages()


func approach():
	for tick in 480:
		if ui.mode != ui.Mode.APPROACH:
			return
		ui.advance(1. / 60.)
	check(false, "actor approached")


func pages():
	approach()
	for i in 60:
		if ui.mode == ui.Mode.APPROACH:
			approach()
		if ui.mode != ui.Mode.TALK:
			return
		heard.append(ui.pages[ui.page])
		key(KEY_Z)
	check(false, "dialogue loop")


func yes():
	if failures:
		return
	pages()
	check(f.current.get("id", "") == "confirm", "yes/no")
	key(KEY_Z)
	pages()


func battle(group: int):
	if failures:
		return
	pages()
	check(ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == group, "encounter " + str(group))
	if failures:
		return
	key(KEY_Z)
	for i in 400:
		if f.combat and not ui.wipe.visible and f.current.get("id", "") in ["battle", "battle_text"]:
			break
		ui.advance(1. / 60.)
	check(f.combat and f.fight.fixed == group, "battle " + str(group))
	if failures:
		return
	var expected: Array = army.db.battles[group].filter(func(id): return id != 0)
	check(f.fight.sides[1].map(func(u): return u.id) == expected, "enemy formation " + str(group))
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
	f.current.pos = 1
	key(KEY_Z)
	for tick in 900:
		if f.current.id != "battle_text":
			break
		key(KEY_Z)
		f.advance(1. / 60.)
	f.current.pos = 1
	key(KEY_Z)
	# 剧情战压 1 兵速决，胜负由剧情决定（同第二章）。
	for u in f.fight.sides[1]:
		u.hp = 1
	for i in 8000:
		if f.current.id == "result":
			break
		if f.current.get("id", "") == "battle":
			f.current.pos = 0 if f.fight.duel() else 1
			key(KEY_Z)
			if f.current.id == "target":
				key(KEY_Z)
		if f.fight.reinforcement_page or f.current.id == "battle_text":
			key(KEY_Z)
		f.advance(3.)
	if f.fight.ended != "win":
		print(
			"Combat result ",
			f.fight.ended,
			" msg=",
			f.fight.message,
			" round=",
			f.fight.round_no,
			" allies=",
			f.fight.sides[0].map(func(u): return [u.id, u.max_hp, u.hp, u.ac]),
			" state=",
			f.current.id
		)
	check(f.current.id == "result" and f.fight.ended == "win", "fight victory " + str(group))
	if group == 21:
		check(
			not f.fight.result.contains("的卢") and not f.s.flags.has("dilu_received"),
			"no mount on result screen"
		)
		check(not f.s.armory.any(func(row): return row[0] == army.DILU), "no mount before dialogue")
	if f.current.id == "result":
		preload("res://tools/support/result_pages.gd").read_all(f, key, check)
	if group == 21:
		check(
			ui.mode == ui.Mode.TALK and c.dialogue and ui.words.text.contains("白额马"),
			"camp dialogue starts automatically"
		)
		check(f.s.flags.done_21 and not f.s.flags.has("dilu_received"), "camp cleared before gift")
		key(KEY_Z)
		check(ui.portrait.accessibility_name == "刘备" and ui.words.text.contains("随我"), "Liu Bei accepts Dilu")
		check(not f.s.armory.any(func(row): return row[0] == army.DILU), "wait for Liu Bei")
		key(KEY_Z)
		check(
			ui.mode == ui.Mode.TALK and ui.words.text.contains("获得的卢马") and ui.words.text.contains("辎重"),
			"story receipt"
		)
		check(f.s.flags.dilu_received and f.s.armory.has([army.DILU, 1, false]), "gift in stock on receipt")
	pages()
	check(not ui.busy(), "return to field after " + str(group))


func lose_battle(group: int):
	if failures:
		return
	pages()
	key(KEY_Z)
	for i in 400:
		if f.combat and not ui.wipe.visible and f.current.get("id", "") in ["battle", "battle_text"]:
			break
		ui.advance(1. / 60.)
	check(f.combat and f.fight.fixed == group, "battle " + str(group))
	for tick in 900:
		if f.current.get("id", "") != "battle_text":
			break
		key(KEY_Z)
		f.advance(1. / 60.)
	for i in 8000:
		if f.current.get("id", "") == "battle":
			f.current.pos = 0 if f.fight.duel() else 1
			key(KEY_Z)
			if f.current.id == "target":
				key(KEY_Z)
		if f.current.id == "result":
			break
		if f.fight.reinforcement_page:
			key(KEY_Z)
		f.advance(3.)
	check(f.fight.ended == "lose", "defeat " + str(group))
	if f.current.id == "result":
		key(KEY_Z)
	pages()


func inject(ids: Array, level: int):
	f.army.reset(true)
	f.s.level = level
	f.s.chapter = 2
	f.s.flags.chapter_one = ChapterOne.Step.COMPLETE
	f.s.flags.chapter_two = Two.Step.COMPLETE
	f.s.flags.chapter_two_view = "liu"
	for id in ids:
		if id in f.s.order:
			continue
		f.s.order.append(id)
		f.s.members[str(id)] = {"hp": f.army.maximum(id), "bag": []}


func same_outline(src: Image, dst: Image, label: String):
	var changed := 0
	var outline := true
	for x in src.get_width():
		for y in src.get_height():
			var a := src.get_pixel(x, y)
			var b := dst.get_pixel(x, y)
			if a.a8 != b.a8:
				outline = false
			if a != b:
				changed += 1
	check(outline and changed > 0, "same silhouette, changed colors " + label)


func xu_art():
	var walk: Image = preload("res://assets/characters/walk/army.png").get_region(Rect2i(0, 128, 96, 16))
	var variant: Image = army.XuShu.recolor(walk.duplicate())
	for i in 6:
		var frame := Rect2i(i * 16, 0, 16, 16)
		same_outline(walk.get_region(frame), variant.get_region(frame), "walk " + str(i))
	var strike = ui.battlefield.strike
	strike.prepare()
	var src: Image = preload("res://assets/characters/attack.png")
	var atlas: Image = strike.extended_atlas(src)
	for i in 2:
		var shape := Vector2i(48, 32)
		same_outline(
			src.get_region(Rect2i(strike.source(8, i), shape)),
			atlas.get_region(Rect2i(strike.actor_frame(256, i), shape)),
			"swing " + str(i)
		)
	same_outline(
		src.get_region(Rect2i(strike.fallen_origin(8), Vector2i(48, 32))),
		atlas.get_region(Rect2i(strike.fallen_origin(256), Vector2i(48, 32))),
		"fallen"
	)
	var effects := Rect2i(strike.source(256, 0), Vector2i(288, 32))
	check(src.get_region(effects).get_data() == atlas.get_region(effects).get_data(), "hit frames unmodified")


# 有无领马标记都应得到同样的战果，取马只走第三章胜利后的剧情。
func check_dilu_story():
	var team := preload("res://game/state/army.gd").new()
	var b := preload("res://game/battle/battle.gd").new()
	team.db = army.db
	var saw_drop := false
	for seed_value in 16:
		team.reset()
		team.state.chapter = 3
		team.rng.seed = seed_value
		b.start(team, 21, 0)
		var start: Dictionary = team.state.duplicate(true)
		var initial := team.rng.state
		b.ended = "win"
		b.finish()
		var expected: Dictionary = team.state.duplicate(true)
		var after := team.rng.state
		var line := b.result
		if line.contains("获得"):
			saw_drop = true
		check(not line.contains("的卢") and not expected.flags.has("dilu_received"), "battle never grants Dilu")
		team.state = start
		team.state.flags.dilu_received = true
		team.rng.state = initial
		b.done = false
		b.finish()
		b.finish()
		check(b.result == line and team.rng.state == after, "camp drop is independent of story gift")
		team.state.flags.erase("dilu_received")
		check(team.state == expected, "no other reward changes")
	check(saw_drop, "ordinary loot still possible")
	for step in [Step.REBELS, Step.HE_YI, Step.GONG_DU]:
		var commands := Three.after_battle(step, 21, "win", {"done_21": true})
		check(
			(
				commands[0] == ["line", Three.DILU_MEETING]
				and commands[1][0] == "give_item"
				and commands[1][1] == team.DILU
			),
			"camp order " + str(step)
		)
		check(
			commands.back() == ["stage", Step.XINYE if step == Step.GONG_DU else step],
			"next camp " + str(step)
		)
		var again := Three.after_battle(step, 21, "win", {"done_21": true, "dilu_received": true})
		check(again == [commands.back()], "legacy story reward not repeated")
	for outcome in ["lose", "escape"]:
		check(Three.after_battle(Step.GONG_DU, 21, outcome).is_empty(), "no reward dialogue on " + outcome)
		team.reset()
		team.state.chapter = 3
		b.start(team, 21, 0)
		b.ended = outcome
		b.finish()
		check(not team.state.armory.has([team.DILU, 1, false]), "no Dilu on " + outcome)


func bridge(open: bool):
	for x in [230, 231]:
		var tile := Vector2i(x, 160)
		var point := Vector2(tile) * 16 + Vector2(8, 8)
		check(app.valid(point) == open, "Tanxi walkable " + str(open))
		for grid in [app.grid, app.visual_grid]:
			var texel: Color = grid.get_pixelv(tile)
			check(
				texel.r8 == (64 if open else 68 + x - 230) and texel.g8 == (0 if open else 10),
				"Tanxi water or bridge " + str(tile)
			)


# 从赠新野前同一个记录切换出征队形。每种走两次真实谈话和存读，
# 中间跳到战后，二吕和曹仁的完整触发另由 flow 和 play_story 覆盖。
func xinye_lineups():
	if failures:
		return
	check(f.records.write(9), "save before Chen departs")
	var normal := [1, 2, 3, 9, 12, 7, 11]
	for test in [
		[normal, 1, 0, 0, false],
		[normal, 7, 1, 0, false],
		[[11, 7, 3, 2, 9, 12, 1], 7, 0, 11, true],
		[[1, 2, 3, 12, 7, 11], 0, 1, 0, false],
		[[1, 2, 3, 9, 12, 11], 1, 0, 0, false],
		[[1, 2, 3, 7, 11], 11, 1, 0, true]
	]:
		if failures:
			return
		check(f.records.restore(9), "restore Xinye before the grant")
		var first: Array = test[0].duplicate()
		var advisor: int = test[1]
		var move_xu: bool = test[4]
		c.roster.arrange(first, false)
		f.s.advisor = advisor
		f.s.form = 2
		army.stash(39)
		army.equip_stock(7, 39)
		army.give(army.bag(7), 88)
		army.set_troops(7, 321)
		var chen: Dictionary = army.member(7).duplicate(true)
		var original: Array = first.duplicate()
		var slot := original.find(7)
		if slot < 0:
			slot = original.size()
		original.erase(7)
		talk(23, 5)
		check(
			f.s.order == first and not army.Deployment.stationed(f.s, 7),
			"keep pre-grant formation until the pledge"
		)
		check(f.s.advisor == advisor, "adviser remains available through the escape")
		record(10)
		check(
			army.member(7) == chen and f.s.order == first and f.s.advisor == advisor,
			"Chen keeps gear, HP and appointment on reload"
		)
		talk(23, 5)
		check(f.s.order == first and f.s.advisor == advisor, "repeat Liu Biao does not change lineup")
		if test[3]:
			army.Deployment.appoint(army, test[3])
			check(f.s.advisor == test[3], "player appointed another adviser")
		c.set_stage(Step.SHAN_FU)
		warp("1D", 15, 27)
		talk(Three.Xu.STREET.x, Three.Xu.STREET.y)
		check(
			f.current.get("title", "") == Three.Xu.HORSE_QUESTION and 256 not in f.s.order,
			"only horse decision"
		)
		check(
			f.s.order == first and f.s.advisor == (test[3] if test[3] else advisor),
			"Chen stays while Shan Fu tests Liu Bei"
		)
		if failures:
			return
		var chen_adviser: bool = f.s.advisor == 7
		heard.clear()
		f.current.pos = test[2]
		key(KEY_Z)
		pages()
		var handover := "".join(heard)
		var promise := handover.find("愿为使君效犬马之劳")
		var wall := handover.find("督修城墙")
		check(
			promise >= 0 and wall > promise and handover.find("徐庶加入了队伍") > wall,
			"Chen requests construction after the pledge"
		)
		check(handover.contains("另择贤能") == chen_adviser, "Chen relinquishes appointment only if he held it")
		check(f.s.form == 2, "Chen to Xu keeps formation")
		var with_xu: Array = original.duplicate()
		with_xu.insert(slot, 256)
		var during: int = test[3] if test[3] else (0 if advisor == 7 else advisor)
		record(11)
		check(
			(
				f.s.order == with_xu
				and f.s.reserve.count(7) == 1
				and 256 not in f.s.reserve
				and f.s.order.size() <= 7
			),
			"Xu takes Chen's free place only"
		)
		check(
			f.s.advisor == during and army.Deployment.stationed(f.s, 7) and not f.s.flags.has("xinye_slot"),
			"adviser during Xu's stay"
		)
		check(
			c.roster.carries(army.DILU) and army.member(7) == chen and not app.people.by_role(256),
			"no duplicate guest or Dilu loss"
		)
		if advisor == 7 and not test[3]:
			check(f.s.advisor == 0 and army.available() == 0, "no automatic appointment on Chen's departure")
			army.Deployment.appoint(army, 256)
			check(f.s.advisor == 256, "player may appoint Xu after the handover")
		if move_xu:
			with_xu.erase(256)
			with_xu.append(256)
			slot = with_xu.size() - 1
			c.roster.arrange(with_xu, false)
		f.s.flags.done_22 = true
		warp("22", 7, 14)
		var xu_adviser: bool = f.s.advisor == 256
		heard.clear()
		talk(8, 6)
		check("".join(heard).contains("另选军师") == xu_adviser, "farewell matches actual appointment")
		record(12)
		check(f.s.form == 2, "formation after farewell and restore")
		check(
			f.s.order == original and army.Deployment.stationed(f.s, 7) and f.s.reserve.count(7) == 1,
			"Chen stays away after the recommendation"
		)
		check(
			(
				not f.s.members.has("256")
				and not f.s.reserve.has(256)
				and f.s.flags.get("xu_recommended", false)
			),
			"no Xu after farewell"
		)
		check(f.s.advisor == during, "adviser after farewell, no replacement or reinstatement")
		c.run([["join", 8]])
		var next: Array = original.duplicate()
		next.insert(slot, 8)
		check(
			f.s.order == next and not f.s.flags.has("xinye_slot") and not f.s.reserve.has(8),
			"Kongming takes Xu's latest position"
		)
		check(
			f.s.advisor == during and f.s.form == 2,
			"Kongming keeps formation and does not inherit the appointment"
		)
		check(army.member(7) == chen and f.s.reserve.count(7) == 1, "construction keeps all of Chen's items")
		print(
			"XINYE ",
			first,
			" -> ",
			original,
			" -> ",
			with_xu,
			" -> ",
			original,
			" -> ",
			f.s.order,
			" advisor=",
			advisor,
			"/",
			during,
			"/",
			f.s.advisor,
			" answer=",
			test[2]
		)
	check(f.records.restore(9), "resume before Xinye grant")


func flow():
	# —— 开局注入：第二章完结，全军随刘备南下 ——
	inject([2, 3, 7, 9, 11, 12], 99)
	# —— 进荆州城开启第三章（4823 过渡旁白）——
	warp("1C", 31, 28)
	check(f.s.chapter == 3, "chapter three begins")
	check(c.step == Step.REBELS, "stage REBELS")
	check(c.view == "liu", "view stays liu")
	# $88A5 分别查各寨敌将。按倒序进军，未去过的寨仍然有效。
	warp("25", 23, 29)
	check(ui.mode == ui.Mode.APPROACH and c.walk_scene.end_tick == 62, "Gong Du and Liu Pi start marching")
	approach()
	check(
		(
			app.people.by_role(244).cell == Vector2(22.5, 29.5) * 16
			and app.people.by_role(245).cell == Vector2(24.5, 29.5) * 16
		),
		"flank hero"
	)
	battle(21)
	check(c.step == Step.REBELS and not app.people.by_role(245), "first camp still open")
	check(f.s.armory.has([army.DILU, 1, false]) and not f.fight.result.contains("的卢"), "Dilu from story only")
	record(7)
	check(f.s.flags.get("dilu_received", false) and f.s.armory.has([army.DILU, 1, false]), "mount saved once")
	warp("25", 23, 29)
	check(
		not ui.busy() and not app.people.by_role(244) and f.s.armory.has([army.DILU, 1, false]),
		"no repeat at cleared camp"
	)
	warp("24", 21, 44)
	battle(20)
	check(c.step == Step.REBELS, "He Yi defeated second")
	warp("24", 21, 44)
	check(not ui.busy() and not app.people.by_role(243), "cleared camp remains cleared")
	warp("23", 21, 29)
	battle(19)
	check(c.step == Step.XINYE, "Gong Du done")
	# —— 刘表赠新野 ——
	warp("21", 23, 29)
	pages()
	xinye_lineups()
	var slot_chen: int = f.s.order.find(7)
	talk(23, 5)
	check(f.s.flags.get("xinye_given", false), "Xinye given")
	check(
		slot_chen >= 0 and f.s.order.find(7) == slot_chen and not army.Deployment.stationed(f.s, 7),
		"Chen stays after Xinye grant"
	)
	# —— 刘琦新野门外急召 ——
	warp("01", 233, 141)
	check(app.people.by_role(45) != null and not ui.busy(), "Liu Qi waits off the gate")
	walk(Vector2i.UP)
	check(ui.mode == ui.Mode.APPROACH, "Liu Qi walks in")
	approach()
	check(
		c.code == "01" and ui.busy() and app.people.by_role(45).cell == Vector2(234.5, 140.5) * 16,
		"Liu Qi intercepts before entry"
	)
	pages()
	check(c.code == "1D" and app.people.cue.is_empty(), "enter Xinye after summons")
	check(f.s.flags.get("liu_qi_summon", false), "Liu Qi summons")
	warp("00", 233, 141)
	check(not app.people.by_role(45), "Liu Qi withdraws")
	walk(Vector2i.UP)
	check(c.code == "1D" and not ui.busy(), "no repeated summons")
	# —— 回荆州托孤 → 夜袭示警 → 密道出逃 ——
	warp("21", 23, 29)
	check(
		(
			not app.people.at_cell(Vector2(23.5, 5.5) * 16)
			and app.people.by_role(266).cell == Vector2(10.5, 4.5) * 16
		),
		"summoned to bedside, throne vacated"
	)
	go(10, 4, true)
	key(KEY_Z)
	pages()
	check(c.step == Step.RAID, "orphan entrusted")
	check(not ui.busy(), "Yi Ji waits for the right row")
	go(23, 18)
	approach()
	check(app.people.by_role(13) != null, "Yi Ji arrives from behind")
	pages()
	check(not app.people.by_role(13) and f.s.flags.get("raid_warned", false), "night raid warning")
	# 先锋卡通中文版 $1BF 是旁白，托孤、示警后与殿门旁的蔡瑁交谈。
	var cai = app.people.by_role(40)
	check(cai != null, "Cai Mao at palace gate")
	if cai:
		var tile := Vector2i(cai.cell / 16.)
		go(tile.x, tile.y, true)
		key(KEY_Z)
		check(ui.mode == ui.Mode.TALK and ui.pages.size() == 1 and ui.pages[0] == "蔡瑁暗喜", "Cai Mao narration")
		pages()
		check(c.step == Step.RAID, "the aside does not advance the plot")
	go(23, 29)
	walk(Vector2i.DOWN)
	check(c.code == "21" and cell() == Vector2i(23, 29), "south exit is guarded")
	go(5, 3)
	check(c.code == "21" and cell() == Vector2i(5, 3), "no teleport before wall")
	walk(Vector2i.LEFT)
	walk(Vector2i.LEFT)
	check(c.code == "11" and cell() == Vector2i(78, 20) and not ui.busy(), "enter passage without narration")
	go(49, 17)
	check(c.code == "12", "passage level two")
	go(24, 19)
	check(c.code == "11", "upper passage")
	record(9)
	go(1, 17)
	check(
		c.code == "00" and cell() == Three.TUNNEL_EXIT and c.step == Step.RAID and app.history.is_empty(),
		"emerge outside Jingzhou"
	)
	check(
		ui.mode == ui.Mode.APPROACH and c.walk_scene.end_tick == 32 and f.s.flags.get("raid_escaped", false),
		"Tanxi starts on exit"
	)
	bridge(false)
	for i in 32:
		ui.advance(1. / 60.)
	check(cell() == Three.TANXI_BANK and app.facing[0] == Vector2.LEFT, "arrive at Tanxi facing water")
	bridge(false)
	var story := Three.TANXI.split("\f")
	check(ui.mode == ui.Mode.TALK and ui.pages == story.slice(0, 6), "first six pages on the east bank")
	check(not ui.portrait.visible and ui.pages[0].contains("密道"), "narration at bank")
	for i in 5:
		key(KEY_Z)
	check(
		ui.portrait.accessibility_name == "刘备" and ui.portrait.visible and ui.words.text.contains("的卢"),
		"Liu Bei addresses Dilu"
	)
	key(KEY_Z)
	check(ui.mode == ui.Mode.APPROACH and c.walk_scene.end_tick == 24 and app.walk_count == 1, "Dilu leaps")
	var start: Vector2 = app.pos
	for i in 12:
		ui.advance(1. / 60.)
	check(
		app.pos == start + Vector2(-24, 0) and app.spots[0] == app.pos + Vector2.UP * 12,
		"mid-leap above water"
	)
	for i in 12:
		ui.advance(1. / 60.)
	check(
		cell() == Three.TANXI_LANDING and app.pos == app.dest and app.spots[0] == app.pos, "land on west bank"
	)
	check(ui.mode == ui.Mode.TALK and ui.pages == story.slice(6), "last four pages west of the stream")
	for i in 3:
		key(KEY_Z)
	check(ui.page == 3 and c.step == Step.RAID, "bridge waits for the last page")
	bridge(false)
	key(KEY_Z)
	check(
		c.step == Step.SIMA1 and cell() == Three.TANXI_LANDING and app.walk_count == 3,
		"bridge appears after landing"
	)
	bridge(true)
	check(not ui.busy() and f.s.armory.has([army.DILU, 1, false]), "no mount required or consumed")
	record(8)
	check(not ui.busy() and c.step == Step.SIMA1 and not c.arrived("00", false), "no replay on reload")
	bridge(true)
	go(232, 160)
	check(not ui.busy() and cell() == Three.TANXI_BANK, "no repeat on returning to bank")
	go(226, 160)
	go(9, 21)
	check(c.code == "33", "walk to Sima Hui house")
	talk(12, 3)
	check(
		c.step == Step.SIMA2 and cell() == Vector2i(3, 6) and not app.people.by_role(268),
		"wake at Sima Hui's house"
	)
	check(
		not Three.WATER_MIRROR.contains("孔明") and not Three.MORNING.contains("卧龙"),
		"Sima Hui does not recommend Zhuge Liang"
	)
	talk(12, 3)
	check(c.step == Step.SHAN_FU and c.goal().contains("新野"), "Sima Hui sends Liu Bei home")
	talk(12, 3)
	check(c.step == Step.SHAN_FU and not "".join(ui.pages).contains("孔明"), "repeat Sima Hui conversation")
	warp("S45-6", 4, 13)
	check(not app.people.by_role(269) and not app.people.by_role(8), "early cottage has neither brother")
	warp("05", 5, 59)
	check(not app.people.by_role(183), "no vanguard before meeting Shan Fu")
	warp("22", 7, 14)
	check(app.people.by_role(13) != null and not app.people.by_role(269), "Yi Ji offers a hint")
	talk(8, 6)
	check(
		(
			not ui.busy()
			and c.step == Step.SHAN_FU
			and not f.s.flags.get("yiji_report", false)
			and not f.s.members.has("256")
		),
		"Yi Ji cannot recruit or start the vanguard"
	)
	warp("1D", 15, 27)
	var guest := Three.Xu.STREET
	check(
		not ui.busy() and app.people.by_role(256) != null and cell() != guest, "Shan Fu waits on the street"
	)
	record(5)
	check(
		not ui.busy() and app.people.by_role(256) != null and not f.s.members.has("256"),
		"guest persists before conversation"
	)
	talk(guest.x, guest.y)
	check(
		f.current.get("title", "") == Three.Xu.HORSE_QUESTION and 256 not in f.s.order,
		"horse question before joining"
	)
	yes()
	check(
		not ui.busy() and 256 in f.s.order and not app.people.by_role(256),
		"agree leads to appointment without a second prompt"
	)
	check(
		f.s.flags.get("yiji_report", false) and c.step == Step.VISIT and c.goal().contains("博望坡"),
		"Xu Shu reports the vanguard"
	)
	check(
		f.s.order.find(256) == slot_chen and f.s.order.size() == 7 and 7 not in f.s.order,
		"Chen to Xu at full capacity"
	)
	check(
		256 in f.s.order and army.who(256) == "徐庶" and army.who(214) == "朱光",
		"Xu Shu gets an independent slot"
	)
	check(army.face(256) != null and army.maximum(256) > 0, "Xu Shu portrait and growth")
	check(army.Deployment.appoint(army, 256) != "" and f.s.advisor == 256, "Xu Shu can advise")
	for k in [9, army.MENGDE_BOOK, army.XIANG_YU_GLOVES]:
		army.stash(k)
		army.equip_stock(256, k)
	check(
		(
			army.worn(256, 0) == 9
			and army.worn(256, 4) == army.MENGDE_BOOK
			and army.worn(256, 5) == army.XIANG_YU_GLOVES
		),
		"Xu Shu wears sword and two treasures"
	)
	record(5)
	check(f.s.advisor == 256 and f.s.flags.has("xu_post"), "reload Xu Shu as adviser")
	check(not app.people.by_role(256) and f.s.order.count(256) == 1, "no duplicate Shan Fu after saving")
	warp("05", 5, 59)
	check(not app.people.by_role(138), "no Cao Ren before seal")
	talk(11, 44)
	battle(22)
	check(not app.people.by_role(182) and not app.people.by_role(183), "vanguard gone after defeat")
	warp("S45-6", 4, 13)
	check(not app.people.by_role(8) and not app.people.by_role(269), "no cottage visit before recommendation")
	warp("22", 7, 14)
	check(app.people.by_role(13) != null and not app.people.by_role(269), "Yi Ji reports Xu Shu's departure")
	talk(8, 6)
	check(not ui.busy() and not f.s.flags.has("xu_post"), "no choice during the farewell")
	check(
		(
			f.s.order.size() == 6
			and f.s.flags.get("xinye_slot", -1) == slot_chen
			and 7 not in f.s.order
			and army.Deployment.stationed(f.s, 7)
		),
		"Xu leaves space for Kongming and Chen remains in Xinye"
	)
	check(
		not f.s.members.has("256") and f.s.advisor == 0 and f.s.flags.get("xu_left", false),
		"Xu Shu takes his leave"
	)
	check(
		f.s.ally_book.has("256") and not f.s.flags.left_gear.has("256"),
		"Xu Shu archived without stranded gear"
	)
	for k in [9, army.MENGDE_BOOK, army.XIANG_YU_GLOVES]:
		check(f.s.armory.any(func(row): return row[0] == k), "Xu Shu returned gear " + str(k))
	record(6)
	check(
		not app.people.by_role(256) and not f.s.flags.get("kongming_back", false),
		"return and recommendation finish together"
	)
	check(
		(
			f.s.flags.get("xu_recommended", false)
			and not f.s.flags.get("kongming_back", false)
			and not app.people.by_role(256)
		),
		"Xu Shu recommends Kongming"
	)
	warp("0F", 29, 24)
	go(29, 23)
	check(
		c.code == "S45-6" and app.people.by_role(269) != null and not app.people.by_role(8),
		"Zhuge Jun at Longzhong only"
	)
	talk(12, 4)
	record(13)
	talk(12, 4)
	check(
		f.s.flags.get("kongming_first", false) and not f.s.flags.get("kongming_second", false),
		"repeat talk and load do not advance visit one"
	)
	go(4, 14)
	check(c.code == "0F" and f.s.flags.get("kongming_second", false), "leave for visit two")
	go(29, 24)
	go(29, 23)
	check(c.code == "S45-6" and not app.people.by_role(8), "Kongming is away on the second visit")
	talk(12, 4)
	record(13)
	talk(12, 4)
	check(
		f.s.flags.get("kongming_letter", false) and not f.s.flags.get("kongming_back", false),
		"leave letter, no early return"
	)
	go(4, 14)
	check(c.code == "0F" and f.s.flags.get("kongming_back", false), "Kongming returns after leaving")
	go(29, 24)
	go(29, 23)
	check(not app.people.by_role(269) and app.people.by_role(8) != null, "Kongming returns")
	talk(3, 4)
	yes()
	check(not f.s.members.has("8") and c.step == Step.VISIT, "waking Kongming fails")
	talk(3, 4)
	f.current.pos = 1
	key(KEY_Z)
	for tick in 119:
		ui.advance(1. / 60.)
	check(
		c.walk_scene.active and c.walk_scene.quiet and not f.s.members.has("8"), "wait the entire 120 frames"
	)
	key(KEY_X)
	pages()
	check(not f.s.members.has("8") and c.step == Step.VISIT, "disturbance cancels audience")
	talk(3, 4)
	f.current.pos = 1
	key(KEY_Z)
	for tick in 120:
		ui.advance(1. / 60.)
	check(
		ui.mode == ui.Mode.TALK and int(app.people.by_role(8).data.rom) == 0x6925d,
		"Kongming wakes on his own"
	)
	pages()
	check(8 in f.s.order and f.s.advisor == 0, "Kongming joins as an ordinary officer")
	check("".join(heard).contains("难怪元直临别时"), "meeting recalls the recommendation by Xu")
	check(
		f.s.order == [8, 11] and 7 in f.s.reserve and not f.s.flags.has("xinye_slot"),
		"Kongming takes the post before deploying the vanguard"
	)
	check(army.who(8) == "诸葛亮" and f.fight.unit(8, 0, 0).title == "诸葛亮", "party and battle name")
	check(
		c.text_for("1d6").begins_with("诸葛亮：") and c.text_for("1db").contains("军师诸葛孔明"), "speaker and narration"
	)
	check(Three.Xu.RECOMMEND.contains("字孔明，号卧龙"), "courtesy name introduced by Xu Shu")
	check(
		(
			c.text_for("1d8").begins_with("诸葛亮：将军欲成霸业")
			and c.text_for("1d6").contains("亮乃一耕夫")
			and c.text_for("1d8").contains("先取荆州为家\n后取西川建基业")
		),
		"audience and interruption"
	)
	check(c.text_for("23b").contains("张昭：") and c.text_for("1c8").contains("诸葛均："), "other speakers")
	check(c.battle_record("476", 81)[1].line.begins_with("诸葛亮：诸位，"), "reinforcement does not address himself")
	check(
		c.text_for("732").begins_with("刘备：孔明\n") and c.text_for("732").contains("即刻发兵渭水\n消灭曹丕"),
		"Liu Bei addresses Kongming"
	)
	check(
		c.text_for("5e3").begins_with("刘备：孔明，") and c.text_for("5e3").ends_with("\f诸葛亮得到了信。"),
		"address and recipient on separate pages"
	)
	check(
		c.text_for("7ad").begins_with("关羽：丞相，") and c.text_for("7ae").contains("\f张飞：丞相，"),
		"Luoyang after appointment"
	)
	check(
		c.text_for("350").replace("\n", "").contains("刘备军的诸葛亮将军"), "literal army name and dynamic commander"
	)
	var before_hp: int = army.member(8).hp
	army.member(8).hp = 0
	check(c.battle_record("476", 81)[1].line.begins_with("诸葛亮：赵云将军"), "skip downed officer")
	check(
		c.text_for("732").begins_with("刘备：子龙\n") and c.text_for("5e3").ends_with("\f赵云得到了信。"),
		"address and recipient follow the new leader"
	)
	army.member(8).hp = before_hp
	check(c.step == Step.BOWANG, "Bowang stage")
	# —— 授剑印与博望火战 ——
	check(
		c.code == "3F" and f.s.order == [8, 11] and f.s.flags.get("sword_seal", false),
		"immediate council and orders"
	)
	go(7, 6, true)
	for i in 2:
		key(KEY_Z)
		check(
			(
				ui.mode == ui.Mode.TALK
				and ui.portrait.accessibility_name == "刘备"
				and ui.words.text.contains("博望坡")
			),
			"Liu Bei responds before battle"
		)
		pages()
		check(
			(
				not ui.busy()
				and not f.s.flags.get("done_23", false)
				and f.s.order == [8, 11]
				and c.step == Step.BOWANG
			),
			"no premature report"
		)
		if i == 0:
			record(13)
	warp("00", 233, 141)
	walk(Vector2i.UP)
	check(c.code == "3B", "the town changes after Kongming joins")
	app.place_test(14, 10)
	walk(Vector2i.UP)
	check(c.code == "3F" and not ui.busy(), "no repeated council")
	pages()
	check(
		(
			f.s.flags.get("sword_seal", false)
			and app.people.by_role(1) != null
			and not app.people.by_role(2)
			and not app.people.by_role(9)
		),
		"only Liu Bei remains after orders"
	)
	talk(7, 6)
	check(
		c.step == Step.BOWANG and not ui.busy() and "".join(ui.pages).contains("曹仁"),
		"Liu Bei still responds on reentry"
	)
	warp("05", 5, 59)
	talk(39, 9)
	battle(23)
	check(
		c.code == "05" and c.step == Step.BOWANG and not app.people.by_role(138), "manual return from Bowang"
	)
	check(f.s.order == [8, 11, 2, 3, 9, 12], "ambush rendezvous")
	warp("3F", 7, 12)
	check(app.people.by_role(1) != null and not ui.busy(), "report required")
	talk(7, 6)
	check(f.s.order == [11, 2, 3, 9, 12, 1], "Liu Bei returns in the last slot")
	check(8 not in f.s.order, "Kongming stays for Xinye")
	check(
		(
			c.step == Step.COMPLETE
			and c.code == "3F"
			and app.people.by_role(272) != null
			and not app.people.by_role(1)
		),
		"Kongming receives the hall"
	)
	var messenger = app.people.by_role(320)
	check(messenger and messenger.id == 257, "messenger stays until leaving Xinye")
	if messenger:
		var stop: Vector2 = messenger.cell
		walk(Vector2i.DOWN)
		for i in 2:
			record(4)
			app.people.sync_story(app, c.code)
			messenger = app.people.by_role(320)
			check(
				messenger and messenger.cell == stop and messenger.goal == stop and not ui.busy(),
				"messenger stays put after moving and loading"
			)


func defeat_flow():
	# —— 讨叛期败北 → 荆州大殿（水位 6）——
	inject([2, 3, 7, 9, 11, 12], 3)
	f.s.chapter = 3
	f.s.flags.chapter_three = Step.REBELS
	warp("23", 21, 29)
	lose_battle(19)
	check(c.code == "21" and c.step == Step.REBELS, "defeat back to Jingzhou hall")
	# —— 博望期败北 → 新野中期殿（水位 8）——
	for id in f.s.order:
		f.army.member(id).hp = f.army.maximum(id)
	f.s.level = 3
	c.set_stage(Step.BOWANG)
	f.s.flags.done_22 = true
	f.s.flags.sword_seal = true
	f.s.order.append(8)
	f.s.members["8"] = {"hp": f.army.maximum(8), "bag": []}
	c.roster.sync_story()
	warp("05", 5, 59)
	talk(39, 9)
	lose_battle(23)
	check(
		c.code == "3F" and c.step == Step.BOWANG and cell() == Vector2i(7, 7), "defeat back to mid Xinye hall"
	)
	check(
		f.s.order == [8, 11] and army.active() == [8] and not f.s.flags.get("done_23", false),
		"no early relief on defeat"
	)
	record(4)
	check(army.active() == [8] and army.Deployment.ambush(f.s), "ambush after save and load")
	warp("05", 40, 9)
	check(app.people.by_role(138) != null, "Cao Ren available after defeat")


func record(slot: int):
	if failures:
		return
	var old: int = c.step
	var where := cell()
	var order: Array = f.s.order.duplicate()
	var code: String = c.code
	check(f.records.write(slot), "save " + str(slot))
	f.army.reset()
	check(f.records.restore(slot), "load " + str(slot))
	check(c.step == old and cell() == where and order == f.s.order and c.code == code, "restored state")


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
	f.records.folder = "user://chapter3_test_" + str(Time.get_unix_time_from_system())
	await process_frame
	key(KEY_ENTER)
	await process_frame
	key(KEY_ENTER)
	await process_frame
	preload("res://tools/support/dialogue_steps.gd").opening(ui)
	await process_frame
	pages()
	check_dilu_story()
	xu_art()
	flow()
	defeat_flow()
	record(3)
	print("CHAPTER THREE ", checks, " checks, ", failures, " failures")
	quit(1 if failures > 0 else 0)
