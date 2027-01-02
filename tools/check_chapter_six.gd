extends SceneTree
## 第六章「取西川与定中原」（终章）规则层回归：庞统入队、张松献图、涪水关与
## 马超、落凤坡、巴城严颜与建宁、绵竹雒城与蒋琬吴懿、汉中和刘璋、北伐收姜维、
## 街亭葫芦谷与曹操亡、渭水破落雷计、八卦阵与洛阳、新野大团圆；
## 以及水位 19–29 复归表与存读档。
const ChapterOne = preload("res://game/story/chapter_one.gd")
const Two = preload("res://game/story/chapter_two.gd")
const Three = preload("res://game/story/chapter_three.gd")
const Four = preload("res://game/story/chapter_four.gd")
const Five = preload("res://game/story/chapter_five.gd")
const Six = preload("res://game/story/chapter_six.gd")
const Step = Six.Step
const DIRS = [Vector2i.DOWN, Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT]
var app
var ui
var c
var f
var army
var failures := 0
var checks := 0
var releases := 0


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
	if c.code == "56" and app.pos != app.dest:
		for tick in 23:
			app.walk(Vector2.ZERO, 1. / 60., 1)


func route(to: Vector2i, beside := false) -> Array:
	var start := cell()
	var queue := [start]
	var prev := {start: start}
	var keys := {}
	var turning: bool = c.code == "56"
	var head := 0
	var origin := Vector2i(app.people.origin)
	while head < queue.size():
		var p: Vector2i = queue[head]
		head += 1
		if (p == to and not beside) or (beside and p.distance_squared_to(to) == 1):
			var out := []
			while p != start:
				out.push_front(keys.get(p, p - prev[p]))
				p = prev[p]
			return out
		for d: Vector2i in DIRS:
			var q := p + d
			if turning and app.tomb.turns.has(q):
				q += Vector2i(app.DOOR_FACING[app.DOOR_FACING.find(Vector2(d)) ^ app.tomb.turns[q]])
				if not prev.has(q):
					keys[q] = d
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
	var target := Vector2i(x, y)
	var placed := false
	for d in DIRS:
		var q: Vector2i = target + Vector2i(d)
		var point := Vector2(q) * 16 + Vector2(8, 8)
		if app.valid(point) and not app.people.occupied(point):
			app.pos = point
			app.dest = point
			app.facing[0] = -Vector2(d)
			placed = true
			break
	check(placed, "stand beside npc " + str(target))
	if failures:
		return
	key(KEY_Z)
	check(ui.mode in [ui.Mode.TALK, ui.Mode.COMMAND], "talk " + c.code + " " + str(Vector2i(x, y)))
	if ui.mode == ui.Mode.TALK:
		pages()


func pages():
	for tick in 4000:
		if not ui.busy():
			return
		if ui.mode == ui.Mode.APPROACH:
			ui.advance(1. / 60.)
			continue
		if ui.mode != ui.Mode.TALK:
			return
		if ui.page == 0 and ui.pages[0] == Six.RELEASE_YAN.get_slice("\f", 0):
			releases += 1
		key(KEY_Z)
		app._process(1. / 60.)
		f.advance(1. / 60.)
		ui.advance(1. / 60.)
	check(false, "dialogue loop")


func yes(expect := ""):
	if failures:
		return
	pages()
	check(f.current.get("id", "") == "confirm", "yes/no")
	key(KEY_Z)
	if expect:
		check(
			ui.mode == ui.Mode.TALK and "\f".join(ui.pages) == c.text_for(expect),
			"response #" + expect + " " + str(ui.pages)
		)
		print("WITNESS ", JSON.stringify([expect, ui.pages]))
	pages()


func no():
	if failures:
		return
	pages()
	check(f.current.get("id", "") == "confirm", "yes/no")
	key(KEY_DOWN)
	key(KEY_Z)
	pages()


## 六章战役（57/64/66/69/76/79/82/83/96/100/111/112/113/116/119/123），战后 busy 属常态。
func battle(group: int):
	if failures:
		return
	army.rng.seed = 0xFC200 + group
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
	if group == 82:
		check(
			f.fight.sides[0].size() == 1 and f.fight.sides[0][0].id == f.army.active()[0],
			"Zhang Ren single combat"
		)
	print(
		"BATTLE ",
		group,
		" at ",
		c.code,
		cell(),
		" allies ",
		f.s.order,
		" reserve ",
		f.s.reserve,
		" enemy ",
		expected
	)
	f.current.pos = 1
	key(KEY_Z)
	for tick in 900:
		if f.current.get("id", "") != "battle_text":
			break
		key(KEY_Z)
		f.advance(1. / 60.)
	f.current.pos = 1
	key(KEY_Z)
	for i in 8000:
		if group in [66, 67, 69, 72, 124] and not f.combat:
			break
		if f.current.get("id", "") == "result":
			break
		# 友军锁血、敌军逐 tick 压血（围城战敌军分批入场，一次性设血会漏）：
		# 连战只验流程与编成，胜负交给敌方一击倒。
		for u in f.fight.sides[0]:
			u.hp = f.army.maximum(u.id)
		for u in f.fight.sides[1]:
			if u.hp > 1:
				u.hp = 1
		if f.current.get("id", "") == "battle":
			f.current.pos = 0 if f.fight.duel() else 1
			key(KEY_Z)
			if f.current.id == "target":
				key(KEY_Z)
		if f.fight.reinforcement_page:
			key(KEY_Z)
		f.advance(3.)
		if f.current.get("id", "") == "battle_text":
			key(KEY_Z)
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
	check(
		(
			(not f.combat if group in [66, 67, 69, 72, 124] else f.current.get("id", "") == "result")
			and f.fight.ended == "win"
		),
		"fight victory " + str(group)
	)
	if f.current.get("id", "") == "result":
		preload("res://tools/support/result_pages.gd").read_all(f, key, check)
	pages()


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
	f.current.pos = 1
	key(KEY_Z)
	for tick in 900:
		if f.current.get("id", "") != "battle_text":
			break
		key(KEY_Z)
		f.advance(1. / 60.)
	f.current.pos = 1
	key(KEY_Z)
	for i in 8000:
		if f.current.get("id", "") == "battle":
			f.current.pos = 0 if f.fight.duel() else 1
			key(KEY_Z)
			if f.current.id == "target":
				key(KEY_Z)
		if f.current.get("id", "") == "result":
			break
		# 我军逐 tick 放干兵力，让敌方速胜（同样应对分批入场；濒死单位不再抬血）。
		for u in f.fight.sides[0]:
			if u.hp > 1:
				u.hp = 1
		f.advance(3.)
		if f.current.get("id", "") == "battle_text":
			key(KEY_Z)
	check(f.fight.ended == "lose", "defeat " + str(group))
	if f.current.get("id", "") == "result":
		key(KEY_Z)
	pages()


## 注入第五章完结态（新野会盟后）：flow 用入房过渡开六章。
func inject(ids: Array, level: int):
	f.army.reset(true)
	f.s.level = level
	f.s.chapter = 5
	f.s.flags.chapter_one = ChapterOne.Step.COMPLETE
	f.s.flags.chapter_two = Two.Step.COMPLETE
	f.s.flags.chapter_two_view = "liu"
	f.s.flags.chapter_three = Three.Step.COMPLETE
	f.s.flags.chapter_four = Four.Step.COMPLETE
	f.s.flags.chapter_five = Five.Step.COMPLETE
	for id in ids:
		if id in f.s.order:
			continue
		f.s.order.append(id)
		f.s.members[str(id)] = {"hp": f.army.maximum(id), "bag": []}


func check_audience(x: int, y: int):
	for i in 3:
		check(
			app.spots[i] == Vector2(x + .5, y + .5 + i) * 16. and app.facing[i] == Vector2.UP,
			"FC audience formation " + str(i)
		)


func topup():
	f.s.level = 99
	for id in f.s.order + f.s.reserve:
		f.army.member(id).hp = f.army.maximum(id)


func stay(x: int, y: int, flag: String):
	if failures:
		return
	go(x, y)
	check(c.code in ["07", "S41-6"], "walk into inn " + flag)
	go(10, 5)
	app.facing[0] = Vector2.UP
	var prior: int = f.s.gold
	# 拒绝、钱不够、刚交钱、天亮前均不得提前移动本城大殿的人物。
	for attempt in 3:
		if failures:
			return
		f.s.gold = 0 if attempt == 1 else maxi(3000, prior)
		key(KEY_Z)
		var inn = f.inn
		check(
			inn.active and inn.ready and inn.line == 0x40 and f.current.rows.size() == 2, "inn offer " + flag
		)
		if attempt == 0:
			key(KEY_X)
		else:
			key(KEY_Z)
		for tick in 230:
			ui.advance(1. / 60.)
		check(not f.s.flags.get(flag, false), "no early " + flag)
		if attempt == 2:
			check(inn.line == 0x43 and f.s.gold == maxi(3000, prior) - inn.price, "paid night " + flag)
			for tick in 20:
				ui.advance(1. / 60.)
			check(inn.line == 0x44 and f.s.flags.get(flag, false), "morning event " + flag)
		else:
			check(inn.line == (0x41 if attempt == 0 else 0x42), "refusal or insufficient money")
		key(KEY_Z)
		for tick in 26:
			ui.advance(1. / 60.)
		check(not ui.busy(), "inn closes " + flag)
	if failures:
		return
	go(10, 11)
	check(cell() == Vector2i(x, y), "exit same inn")
	record(8)
	check(f.s.flags.get(flag, false), "keep morning across reload " + flag)


func check_wang_ping():
	# 从同一份交钱前的记录分别站到左右和下方。检查复命对白刚弹出、还没按确认的一帧。
	check(f.records.write(6), "save before paying Wang Ping")
	for p in [Vector2i(5, 2), Vector2i(7, 2), Vector2i(6, 3)]:
		if failures:
			return
		check(f.records.restore(6), "restore before paying Wang Ping")
		go(p.x, p.y)
		approach(6, 2)
		check(f.current.get("id", "") == "confirm", "Wang Ping offer")
		key(KEY_Z)
		preload("res://tools/support/dialogue_steps.gd").talk(ui)
		for tick in 1200:
			if ui.mode != ui.Mode.APPROACH:
				break
			ui.advance(1. / 60.)
		var wang = app.people.by_slot(507)
		check(ui.mode == ui.Mode.TALK and "\f".join(ui.pages) == c.text_for("43d"), "Wang Ping reports back")
		check(wang and wang.at == wang.home and wang.at + wang.face * 16 == app.pos, "Wang Ping faces " + str(p))
		pages()


func check_sluice_panel():
	var original: Image = preload("res://assets/world/sluice.png")
	var panel: Image = app._sluice_panel(original)
	check(panel.get_size() == Vector2i(16, 16), "one door tile")
	# 原门每种颜色对应一种新色，所有栅格和铜钉的像素位置都应原样保留。
	var palette := {}
	for y in 16:
		for x in 16:
			var before := original.get_pixel(x, y + 4)
			var after := panel.get_pixel(x, y)
			if not palette.has(before):
				check(not palette.values().has(after) and before != after, "distinct wood palette")
				palette[before] = after
			check(before.a == after.a and palette[before] == after, "original door pattern")
	if app.paper.visible:
		var door: Sprite2D = app.sluice_door
		var sill := door.position + Vector2.DOWN * 8. * door.scale.y
		check(sill.is_equal_approx(app.paper.project(Vector2(41.5, 21))), "door rests on threshold")


func flow():
	# 最后一份旧章节进度，从会盟后的新野街道出发。
	inject([2, 3, 7, 9, 11, 12], 99)
	if "--rift" in OS.get_cmdline_user_args():
		f.s.flags.rift_letter = true
		for id in c.Rift.CHAISANG + [67, 55]:
			c.roster.join(id)
			f.s.flags["rift_join_%d" % id] = true
	warp("00", 233, 141)
	walk(Vector2i.UP)
	check(f.s.chapter == 6 and c.step == Step.PANGTONG, "chapter six begins")
	check(not ui.busy() and not c.roster.carries(0x79), "wine not given on travel")
	go(24, 44)
	go(226, 160)
	go(9, 21)
	check(c.code == "33", "Sima Hui's cottage")
	approach(12, 3)
	check(c.roster.carries(0x79), "wine from Sima Hui")
	go(8, 14)
	go(16, 22)
	go(217, 161)
	go(5, 60)
	go(169, 159)
	check(
		c.code == "00" and cell() == Vector2i(169, 159),
		"JP $BD45: carrying wine alone does not enter the forest"
	)
	go(203, 168)
	go(7, 7)
	check(c.code == "R47-12", "Xiangyang tavern doorway")
	check(not app.people.by_role(15) and app.people.by_role(346) != null, "tavern before rescue")
	go(12, 3, true)
	key(KEY_Z)
	check(
		ui.mode == ui.Mode.TALK and "\f".join(ui.pages) == c.text_for("5bf"),
		"Pang Tong speaks before his scripted question"
	)
	pages()
	check(
		ui.words.text == "是否使用酒？" and f.current.get("id") == "confirm",
		"scripted #5BF asks about wine in this conversation"
	)
	no()
	check(c.roster.carries(0x79), "wine kept")
	approach(12, 3)
	yes()
	no()
	check(
		not f.s.flags.get("wine_given", false) and c.roster.carries(0x79), "first refusal does not spend wine"
	)
	go(8, 14)
	go(31, 14)
	go(169, 159)
	check(c.code == "00" and cell() == Vector2i(169, 159), "declining the rescue keeps the forest closed")
	go(203, 168)
	go(7, 7)
	approach(12, 3)
	yes()
	yes()
	check(not c.roster.carries(0x79), "wine given")
	go(8, 14)
	go(31, 14)
	go(169, 159)
	check(c.code == "3D", "rescue accepted opens the forest")
	go(22, 14)
	check(c.code == "2C", "Liao camp via forest")
	approach(8, 11)
	no()
	check(not ui.busy() and not f.s.flags.get("done_56", false), "refuse camp challenge")
	approach(8, 11)
	yes()
	battle(56)
	check(not ui.busy() and app.people.by_role(230) != null, "return to Liao Hua after battle")
	record(10)
	approach(8, 11)
	no()
	check(
		(
			f.s.flags.get("released", false)
			and not f.s.members.has("230")
			and f.current.get("id", "") == "confirm"
		),
		"Liao Hua asks again"
	)
	yes()
	check(f.s.members.has("230") and app.people.active.is_empty(), "captives leave and Liao Hua joins")
	go(9, 30)
	go(5, 75)
	go(203, 168)
	go(7, 7)
	approach(12, 3)
	check(15 in f.s.order + f.s.reserve and c.step == Step.XISHU, "Pang Tong joins")
	check(
		c.code == "92" and cell() == Vector2i(7, 6) and not c.roster.carries(0x7a),
		"Zhang Song reports in Xinye before letter"
	)
	approach(8, 5)
	record(10)
	check(app.people.cue == "shu_advice" and not ui.busy(), "retain Kongming's follow-up on load")
	approach(8, 5)
	check(ui.words.text == c.text_for("5e5").get_slice("：", 1), "Kongming repeats only the follow-up")
	approach(7, 5)
	check(c.roster.carries(0x7a), "letter from Liu Bei")
	approach(7, 5)
	check(not f.s.flags.get("map_done", false) and not ui.busy(), "map required")
	go(7, 30)
	go(24, 44)
	go(217, 161)
	go(5, 60)
	go(150, 157)
	go(4, 25)
	go(12, 25)
	check(c.code == "P125-18", "cave path to map room")
	normal_talk(23, 7, "5e7", 0x7a)
	approach(23, 7)
	check(ui.words.text == "是否使用信？" and f.current.extra.items == [0x7a], "Zhang Song letter")
	no()
	check(c.roster.carries(0x7a) and not f.s.flags.has("meng_pass"), "Meng Da still blocks the cave")
	approach(23, 7)
	yes()
	check(not c.roster.carries(0x7a) and f.s.flags.get("meng_pass", false), "Meng Da opens the way")
	record(10)
	check(
		app.people.by_role(75) != null and app.people.by_role(75).data.rom == 0x69f87,
		"Meng Da steps away from chest"
	)
	go(24, 4)
	f.investigate()
	pages()
	check(c.roster.carries(0x6f), "map collected")
	var guard = app.people.by_role(75)
	check(
		guard and guard.cell == Vector2(23.5, 7.5) * 16 and guard.face == Vector2.UP,
		"map guard back in passage"
	)
	record(10)
	guard = app.people.by_role(75)
	check(
		guard and guard.cell == Vector2(23.5, 7.5) * 16 and guard.face == Vector2.UP,
		"map guard after loading"
	)
	approach(23, 7)
	no()
	check(
		(
			not f.s.flags.get("meng_done", false)
			and app.people.by_role(75) != null
			and f.current.get("id", "") == "confirm"
		),
		"Meng Da asks again"
	)
	yes()
	check(
		not app.people.by_role(75) and 75 in f.s.order + f.s.reserve and f.s.flags.get("meng_done", false),
		"Meng Da joins"
	)
	go(14, 10)
	go(4, 25)
	go(41, 30)
	go(217, 162)
	go(64, 9)
	go(233, 140)
	go(23, 11)
	if failures:
		return
	approach(7, 5)
	check(
		not ui.busy() and f.s.key_items.count(0x6f) == 1,
		"Liu Bei sees the Shu map without an extra confirmation"
	)
	check(
		c.step == Step.SHU and f.s.flags.get("map_done", false) and f.s.flags.get("env_done", false),
		"Fa Zheng audience"
	)
	check(
		f.s.order == [15, 3] and not f.s.advisor and not f.s.members.has("87"),
		"only Pang Tong and Zhang Fei depart"
	)
	go(7, 30)
	go(24, 44)
	go(217, 161)
	go(5, 60)
	approach(163, 179)
	no()
	check(not f.s.members.has("87") and not c.ferry_route(), "Fa Zheng waits at shore")
	approach(163, 179)
	yes()
	check(f.army.who(87) == "法正" and 87 in f.s.order, "Fa Zheng joins at the ferry")
	check(c.goal() == "涪水大殿 · 拜见刘璋", "first stop in Shu")
	go(163, 180)
	sail(16)
	app.refresh()
	print("FUSHUI stage=", c.step, " port=", c.moored_port(), " visible=", c.ferry.visible, " at=", cell())
	check(c.moored_port() == -1 and not c.ferry.visible, "no return boat after landing")
	go(119, 161)
	go(14, 11)
	if failures:
		return
	# —— 涪水关：刘璋请兵（40D–40F）——
	check(c.code == "93" and not ui.busy(), "arrive in Fushui, audience waits")
	approach(7, 5)
	check(f.s.flags.get("liu_done", false), "Liu Zhang asks aid")
	go(7, 30)
	go(15, 29)
	go(134, 145)
	go(25, 4)
	approach(13, 3)
	no()
	check(not f.s.flags.get("tomb_mark", false), "refusing identification still leaves the tomb sealed")
	approach(13, 3)
	yes()
	check(
		not ui.busy() and c.roster.carries(0x6f) and f.s.flags.get("tomb_mark", false),
		"Li Hui marks the map directly"
	)
	go(5, 14)
	go(25, 15)
	go(137, 125)
	f.investigate()
	pages()
	check(c.code == "54" and cell() == Vector2i(40, 53) and app.facing[0] == Vector2.RIGHT, "secret entrance")
	go(14, 55)
	go(54, 38)
	go(54, 30)
	go(25, 23)
	go(59, 8)
	go(61, 2)
	f.investigate()
	pages()
	check(c.roster.carries(0x7b), "blood letter")
	go(43, 8)
	go(25, 23)
	go(54, 24)
	go(54, 30)
	go(54, 38)
	go(30, 55)
	go(40, 53)
	go(134, 145)
	go(25, 4)
	approach(13, 3)
	check(not ui.busy() and c.roster.carries(0x7b), "Li Hui sees the blood letter without consuming it")
	check(f.s.flags.get("ma_letter", false), "Li Hui goes to Ma Chao")
	check(c.goal() == "葭萌关 · 会马超", "Ma Chao after the blood letter")
	go(5, 14)
	go(25, 15)
	# —— 马超营：比武后分别交谈，拒绝后重新询问 ——
	go(119, 123)
	approach(7, 26)
	battle(57)
	check(app.people.by_role(123) != null and app.people.by_role(124) != null, "brothers wait for talks")
	approach(6, 26)
	no()
	yes()
	check(not f.s.flags.get("ma_done", false), "one brother is not enough")
	approach(7, 26)
	yes()
	check(not app.people.by_role(123) and not app.people.by_role(124), "brothers leave camp after joining")
	check(123 in f.s.order + f.s.reserve and 124 in f.s.order + f.s.reserve, "Ma Chao and Ma Dai join")
	go(7, 29)
	go(114, 112)
	battle(58)
	go(114, 112)
	go(13, 14)
	go(119, 110)
	go(79, 21)
	walk(Vector2i.RIGHT)
	go(114, 99)
	battle(59)
	go(114, 99)
	go(7, 6)
	# 王平献计。拒绝、金不足都不应开门，付钱后仍要打张鲁。
	approach(6, 2)
	no()
	f.s.gold = 9999
	approach(6, 2)
	yes("43b")
	check(not f.s.flags.get("wang_done", false) and f.s.gold == 9999, "Wang Ping needs full amount")
	f.s.gold = 10000
	check_wang_ping()
	check(
		f.s.flags.get("wang_done", false) and not f.s.flags.get("zhanglu_done", false) and f.s.gold == 0,
		"bribe opens gate only"
	)
	go(9, 15)
	go(7, 29)
	go(119, 82)
	check(c.code == "4C", "enter Hanzhong before battle")
	battle(62)
	check(f.s.flags.get("zhanglu_done", false) and f.s.flags.get("recovery", -1) == 22, "Hanzhong secured")
	go(15, 29)
	no()
	yes()
	check(f.s.flags.get("yang_invited", false), "Yang Huai invites upon leaving Hanzhong")
	go(114, 99)
	go(7, 29)
	go(122, 110)
	go(0, 21)
	walk(Vector2i.LEFT)
	go(114, 112)
	go(13, 14)
	go(119, 123)
	go(7, 29)
	# —— 杨怀伏兵（组64）→ 落凤坡 ——
	go(102, 121)
	go(41, 20)
	check(
		c.code == "57" and ui.mode == ui.Mode.TALK and "\f".join(ui.pages) == c.text_for("46c"),
		"sluice hut remains locked before Yang Huai"
	)
	pages()
	go(21, 29)
	go(119, 161, true)
	var before_yang := cell()
	walk(Vector2i(119, 161) - before_yang)
	check(c.code == "00" and cell() == before_yang and not ui.busy(), "cannot walk through Yang Huai")
	approach(119, 161)
	battle(64)
	check(c.step == Step.LUOFENG and not ui.busy(), "no automatic Wu Lan or march prompt")
	app.refresh()
	print("FUSHUI stage=", c.step, " port=", c.moored_port(), " visible=", c.ferry.visible, " at=", cell())
	check(c.moored_port() == -1 and not c.ferry.visible, "no Ba boat after Yang Huai")
	# —— 吴兰请降（45A/45B，组 64 后在涪水城等候）——
	go(119, 161)
	approach(15, 21)
	no()
	check(not f.s.flags.get("lan_done", false) and app.people.by_role(82) != null, "Wu Lan stays")
	approach(15, 21)
	yes()
	check(not app.people.by_role(82), "Wu Lan leaves after joining")
	check(82 in f.s.order + f.s.reserve and f.s.flags.get("lan_done", false), "Wu Lan joins")
	check(c.step == Step.LUOFENG, "road to Luofeng")
	go(15, 29)
	go(125, 168)
	record(6)
	app.refresh()
	check(c.moored_port() == -1 and not c.ferry.visible, "empty Fushui shore after reload")
	check(not c.board_if_ready(c.ferry.outward[cell()]), "cannot board before relief")
	check(not f.s.flags.get("dam_open", false), "key required")
	check(app.grid.get_pixel(102, 116).g8 == 10, "river flooded before opening")
	go(100, 135)
	go(9, 4)
	check(c.code == "S45-26" and app.people.by_role(95) != null, "Pang Yi waits inside")
	go(7, 3, true)
	var before_stairs := cell()
	walk(Vector2i(7, 3) - before_stairs)
	check(c.code == "S45-26" and cell() == before_stairs, "stairs blocked until Peng Yi moves")
	approach(7, 3)
	no()
	walk(Vector2i(7, 3) - before_stairs)
	check(c.code == "S45-26" and cell() == before_stairs, "stairs still blocked after declining")
	approach(7, 3)
	yes()
	var pang = app.people.by_role(95)
	check(
		f.s.flags.get("pang_yi_met", false) and pang and Vector2i(pang.cell / 16) == Vector2i(9, 3),
		"Pang Yi steps aside at JP $A0"
	)
	record(10)
	check(
		app.people.cue == "pang_yi" and not app.people.occupied(Vector2(7.5, 3.5) * 16),
		"stairs stay clear after loading"
	)
	approach(9, 3)
	check(
		(
			ui.words.text == c.text_for("468").get_slice("：", 1)
			and ui.portrait.accessibility_name == "彭义"
			and not ui.busy()
		),
		"Pang Yi's second speech"
	)
	go(7, 3)
	go(7, 9)
	f.investigate()
	pages()
	check(c.roster.carries(0x7c), "bronze key")
	go(6, 2)
	go(7, 14)
	go(11, 15)
	go(102, 121)
	battle(65)
	go(102, 121)
	check(not ui.busy(), "key only at hut")
	go(41, 21)
	walk(Vector2i.UP)
	check(
		cell() == Vector2i(41, 21) and not ui.busy() and c.roster.carries(0x7c),
		"walking does not offer the key"
	)
	key(KEY_Z)
	check(ui.words.text == "是否使用青铜钥匙？", "examine the lock")
	no()
	check(c.roster.carries(0x7c) and not f.s.flags.has("dam_key"), "keep key on refusal")
	check(app.sluice_door != null and app.sluice_door.visible, "door still closed after refusal")
	check_sluice_panel()
	key(KEY_Z)
	yes()
	check(
		(
			f.s.flags.get("dam_key", false)
			and not c.roster.carries(0x7c)
			and not f.s.flags.get("dam_open", false)
		),
		"unlocking consumes the key but does not drain the river"
	)
	check(not app.sluice_door.visible, "key opens door before water drains")
	record(6)
	check(not app.sluice_door.visible, "unlocked door survives reload")
	go(41, 20)
	check(c.code == "V14-30-45", "enter unlocked room")
	go(12, 6)
	no()
	check(not f.s.flags.get("dam_open", false), "decline handle")
	go(12, 6)
	yes()
	check(f.s.flags.get("dam_open", false), "dam gate")
	# —— 落凤坡：庞统殒命（组66）、退回涪水 ——
	go(7, 12)
	go(21, 29)
	check(
		app.grid.get_pixel(102, 116).g8 < 10 and app.visual_grid.get_pixel(102, 116).g8 < 10,
		"opened riverbed visible and walkable"
	)
	go(87, 135)
	battle(66)
	check(cell() == Vector2i(118, 161), "retreated to Fushui")
	battle(67)
	check(f.s.flags.get("done_67", false), "Luofeng follow-up won")
	check(not (15 in f.s.order or 15 in f.s.reserve), "Pang Tong fallen")
	# —— 孔明援军赶到（773A6 归队）→ 巴城线 ——
	check(c.code == "93" and app.people.by_role(277) != null and not ui.busy(), "relief waits at Fushui")
	check(c.moored_port() == -1, "no Ba boat before relief")
	approach(8, 5)
	check(8 in f.s.order + f.s.reserve, "Kongming relief")
	check(c.step == Step.YAN, "seven routes")
	if f.s.flags.get("rift_letter", false):
		go(7, 6)
		app.facing[0] = Vector2.UP
		key(KEY_Z)
		yes()
		check(
			f.s.members.has("15") and f.s.flags.get("rift_join_15", false), "Pang Tong after reinforcements"
		)
		record(6)
	# 涪水乘船去巴城。关外停足、入关、出关伏兵是三处不同的触发。
	go(7, 30)
	go(15, 29)
	go(125, 168)
	app.refresh()
	print("FUSHUI stage=", c.step, " port=", c.moored_port(), " visible=", c.ferry.visible, " at=", cell())
	check(c.moored_port() == 9 and c.ferry.visible, "Ba boat ready after relief")
	record(6)
	app.refresh()
	check(c.moored_port() == 9 and c.ferry.visible, "Ba boat remains available after reload")
	sail(17)
	go(165, 198)
	check(
		(
			Six.after_battle(Step.YAN, 68, "lose").is_empty()
			and Six.after_battle(Step.YAN, 68, "escape").is_empty()
		),
		"no release before victory"
	)
	battle(68)
	check(not f.s.flags.get("yan_released", false) and releases == 0, "no automatic release after combat")
	go(165, 198)
	check(c.code == "48" and not ui.busy(), "Ba city no shortcut")
	go(15, 26)
	record(6)
	check(
		not f.s.flags.get("yan_released", false) and releases == 0 and not ui.busy(),
		"release waits for first talk"
	)
	approach(14, 25)
	check(
		(
			f.s.flags.get("yan_released", false)
			and "\f".join(ui.pages) == Six.RELEASE_YAN
			and releases == 1
			and not ui.busy()
		),
		"release without an intervening question"
	)
	for tick in 60:
		ui.advance(1. / 60.)
	check(not ui.busy() and c.actions.is_empty(), "no automatic recruitment")
	check(
		not f.s.flags.get("yan_done", false) and not 86 in f.s.order + f.s.reserve,
		"release alone does not recruit"
	)
	approach(14, 25)
	no()
	check(
		not f.s.flags.get("yan_done", false) and not 86 in f.s.order + f.s.reserve,
		"decline leaves Yan Yan available"
	)
	record(6)
	check(f.s.flags.get("yan_released", false), "release survives save and reload")
	approach(14, 25)
	check(releases == 1, "no second release on retry")
	yes("483")
	check(f.s.flags.get("yan_done", false) and (f.s.order + f.s.reserve).count(86) == 1, "Yan Yan joins once")
	go(13, 29)
	go(134, 204)
	check(c.code == "31" and cell() == Vector2i(7, 15), "Ba northern entrance")
	go(7, 35)
	battle(69)
	check(f.s.flags.get("pass_fire", false) and not ui.busy(), "wait for guard")
	go(7, 35)
	check(c.code == "R56-12" and app.people.by_role(252) != null, "informant in gate")
	approach(31, 23)
	no()
	check(app.people.by_role(252) != null and not f.s.flags.get("pass_warned", false), "refuse guard")
	approach(31, 23)
	yes()
	check(not app.people.by_role(252) and not f.s.flags.get("pass_clear", false), "guard warns of ambush")
	go(31, 29)
	battle(70)
	go(31, 29)
	go(7, 45)
	check(
		c.code in ["00", "01"] and cell() == Vector2i(134, 204) and not f.s.flags.get("pass_burned", false),
		"south of Ba, prevented fire"
	)
	go(91, 221)
	walk(Vector2i.UP)
	check(
		ui.mode == ui.Mode.TALK and cell() == Vector2i(91, 221) and "\f".join(ui.pages) == c.text_for("49c"),
		"Jianning arrows two tiles before gate"
	)
	pages()
	go(107, 200)
	go(30, -1)
	go(110, 193)
	battle(74)
	go(110, 193)
	check(c.code == "P61-16", "northern provisions camp")
	approach(12, 9)
	check(f.s.flags.get("camp_retreat", false), "camp guard retreated")
	go(14, 15)
	go(109, 196)
	go(35, 45)
	go(91, 219)
	battle(75)
	go(91, 219)
	approach(15, 10)
	yes()
	check(83 in f.s.order + f.s.reserve and c.step == Step.MIANZHU, "Lei Tong joins at Jianning")
	if failures:
		return
	go(15, 14)
	go(84, 201)
	go(17, 25)
	check(app.people.by_role(102) != null and not app.people.by_role(325), "Jiang Wan waits alone")
	approach(8, 3)
	check(not f.s.flags.get("jiang_joined", false), "rescue required")
	go(9, 15)
	go(7, 30)
	go(81, 204)
	go(3, 25)
	go(3, 8)
	go(-1, 5)
	go(68, 197)
	check(c.code == "2D" and app.people.by_role(85) != null, "Gao Pei is guarding the prisoner")
	approach(7, 9)
	battle(76)
	check(not app.people.by_role(85), "Gao Pei gone after victory")
	go(7, 8)
	check(c.code == "S45-22" and app.people.by_role(325) != null, "mother still captive behind real door")
	approach(9, 3)
	check(
		f.s.flags.get("jiang_rescued", false) and c.code == "R47-14" and cell() == Vector2i(8, 4),
		"automatic escort to Jiang's house"
	)
	check(app.people.by_role(325) != null and app.people.by_role(102) != null, "mother returns home")
	check_audience(8, 4)
	record(7)
	# 正常读档按项目的行军规则叠队。母子位置和队首来向应保留。
	check(
		(
			app.facing[0] == Vector2.UP
			and app.spots.count(app.pos) == 3
			and app.people.by_role(325) != null
			and app.people.by_role(102) != null
		),
		"Jiang household after reload"
	)
	approach(8, 3)
	key(KEY_DOWN)
	key(KEY_Z)
	check(ui.mode == ui.Mode.TALK and ui.pages.has(c.text_for("4b1")), "$B51E Jiang Wan asks again")
	pages()
	check(
		app.people.by_role(102) != null and f.current.get("id", "") == "confirm",
		"Jiang Wan stays and repeats without a second interaction"
	)
	f.back()
	check(ui.mode == ui.Mode.TALK and ui.pages.has(c.text_for("4b1")), "B repeats the same refusal")
	pages()
	check(not f.s.members.has("102") and f.current.get("id", "") == "confirm", "no early join")
	key(KEY_Z)
	check(
		f.s.members.has("102") and ui.mode == ui.Mode.TALK and not (["say", "4b2"] in c.actions),
		"$B52D join before announcement, no automatic mother speech"
	)
	pages()
	check(
		not app.people.by_role(102) and app.people.by_role(325) != null and not ui.busy(),
		"only Jiang Wan leaves"
	)
	go(9, 3, true)
	key(KEY_Z)
	check(
		"\f".join(ui.pages) == c.text_for("4b2") and c.text_for("4b2").contains("小儿"),
		"4B2 belongs to Jiang Wan's mother"
	)
	pages()
	go(9, 15)
	check(c.code == "P60-20" and cell() == Vector2i(17, 25), "Jiang's front door")
	go(7, 30)
	check(c.code in ["00", "01"] and cell() == Vector2i(85, 201), "east of Jiang's village")
	c.roster.arrange([102])
	f.update_walk()
	var jiang_hp: int = army.member(102).hp
	army.member(102).hp = 0
	check(not Six.jiang_leads(c.roster), "fallen Jiang Wan cannot open the gate")
	army.member(102).hp = jiang_hp
	check(Six.jiang_leads(c.roster), "living Jiang Wan in first place can open the gate")
	go(87, 185)
	pages()
	walk(Vector2i.UP)
	pages()
	check(
		c.code == "49" and app.people.by_role(96) != null and app.people.by_role(79) != null,
		"Li Yan confronts Jiang Wan"
	)
	battle(78)
	check(not app.people.by_role(96) and app.people.by_role(79) != null, "Wu Yi remains")
	if failures:
		return
	# —— 紫虚真人的线索不顶替洞内宝箱。城内吴懿仍可另行招募。
	approach(15, 12)
	no()
	check(app.people.by_role(79) != null, "Wu Yi waits on refusal")
	approach(15, 12)
	yes()
	check(102 in f.s.order + f.s.reserve and 79 in f.s.order + f.s.reserve, "Jiang Wan and Wu Yi join")
	go(15, 0)
	go(81, 151)
	check(c.code == "40" and not ui.busy(), "enter fire pot cave")
	approach(5, 29)
	no()
	check(not c.roster.carries(0x7d) and not f.s.flags.get("zixu_met", false), "Zi Xu refusal")
	approach(5, 29)
	yes()
	check(not c.roster.carries(0x7d) and f.s.flags.get("zixu_met", false), "Zi Xu gives directions only")
	go(18, 22)
	go(13, 43)
	f.investigate()
	pages()
	check(c.roster.carries(0x7d), "fire pot")
	go(18, 22)
	go(0, 5)
	walk(Vector2i.LEFT)
	check(c.code == "00" and cell() == Vector2i(80, 144), "west mouth of fire pot cave")
	go(71, 123)
	check(
		c.code == "4A" and cell() == Vector2i(15, 28) and not ui.busy() and app.people.by_role(252) != null,
		"early Luo entrance"
	)
	record(7)
	go(15, 29)
	check(
		c.code == "00" and cell() == Vector2i(71, 124) and app.facing[0] == Vector2.DOWN,
		"Luo $601C before the fire after reload"
	)
	go(72, 148)
	check(c.code == "30" and cell() == Vector2i(7, 0) and not ui.busy(), "Mianzhu north entrance")
	approach(10, 7)
	battle(79)
	check(
		not ui.busy() and c.roster.carries(0x7d) and not f.s.flags.get("done_80", false),
		"soldiers cannot ignite the gate"
	)
	go(7, 4)
	walk(Vector2i.RIGHT)
	check(
		not ui.busy() and cell() == Vector2i(7, 4) and c.roster.carries(0x7d),
		"walking does not set the gate on fire"
	)
	key(KEY_Z)
	check(ui.words.text == "是否使用火药壶？", "firepot prompt")
	no()
	check(c.roster.carries(0x7d) and not ui.busy(), "no fire")
	app.facing[0] = Vector2.RIGHT
	f.investigate()
	yes()
	battle(80)
	check(not c.roster.carries(0x7d) and not app.people.by_role(252), "Mianzhu burns")
	go(7, 0)
	walk(Vector2i.UP)
	go(71, 123)
	battle(81)
	go(71, 123)
	check(c.code == "4A" and not ui.busy() and not app.people.by_role(252), "Luo city cleared")
	go(15, 29)
	check(
		c.code == "00" and cell() == Vector2i(71, 123) and app.facing[0] == Vector2.DOWN,
		"normal Luo exit after victory"
	)
	go(54, 145)
	walk(Vector2i.DOWN)
	no()
	check(
		not ui.busy() and not f.s.flags.get("done_82", false) and cell() == Vector2i(54, 145),
		"4D9 decline does not start battle"
	)
	walk(Vector2i.DOWN)
	var flank: Array = app.spots.slice(1)
	yes()
	check(
		cell() == Vector2i(54, 145) and app.spots[0] == app.pos + Vector2.DOWN * 16, "duel camera and leader"
	)
	check(
		app.spots.slice(1) == flank and Vector2i(app.people.by_role(288).at / 16) == Vector2i(54, 147),
		"Zhang Ren only faces the first general"
	)
	battle(82)
	check(
		(
			c.step == Step.HANZHONG
			and not app.people.by_role(288)
			and cell() == Vector2i(54, 145)
			and app.spots[0] == app.pos
		),
		"Zhang Ren retreats one tile"
	)
	if failures:
		return
	# —— 刘璋在成都城外迎战。先住店再入殿，大赏三军后又回到客栈。
	go(55, 161)
	battle(83)
	go(55, 161)
	check(
		c.code == "4E" and f.s.flags.recovery == 23 and f.s.flags.get("visited_chengdu", false),
		"Chengdu new recovery"
	)
	go(15, 13)
	record(8)
	check(
		not app.people.by_role(1) and not f.s.flags.get("chengdu_rest", false),
		"no Liu Bei before first Chengdu stay"
	)
	go(7, 30)
	stay(11, 37, "chengdu_rest")
	go(15, 13)
	check(c.code == "86" and not ui.busy() and not app.people.by_role(252), "first Chengdu council")
	approach(7, 5)
	check(f.inn.active, "free lodging after Chengdu")
	for frame in 300:
		if not f.inn.active:
			break
		f.advance(1. / 60.)
	check(
		c.code == "07" and cell() == Vector2i(2, 5) and f.s.flags.get("liu_surrender", false),
		"wake up in Chengdu inn"
	)
	go(10, 11)
	check(c.code == "4E" and cell() == Vector2i(11, 37), "inn exit to western Chengdu street")
	go(15, 13)
	check(
		app.people.by_role(252) != null and not f.s.flags.get("cao_done", false),
		"soldiers appear after the inn"
	)
	approach(7, 5)
	check(f.s.flags.get("cao_done", false), "Cao Cao occupies Hanzhong")
	go(7, 30)
	go(16, 44)
	go(71, 123)
	go(15, 29)
	go(102, 121)
	go(21, 29)
	go(119, 123)
	go(7, 29)
	go(114, 112)
	battle(88)
	go(114, 112)
	go(13, 14)
	go(119, 110)
	go(79, 21)
	walk(Vector2i.RIGHT)
	go(114, 99)
	battle(89)
	go(114, 99)
	go(7, 29)
	go(119, 82)
	battle(90)
	go(119, 82)
	check(
		c.code == "4C" and not f.s.flags.get("king_done", false) and f.s.flags.recovery == 22,
		"register Hanzhong before stay"
	)
	go(6, 8)
	record(8)
	check(
		not app.people.by_role(1) and not f.s.flags.get("hanzhong_returned", false),
		"no Liu Bei before Hanzhong stay"
	)
	go(7, 30)
	stay(19, 20, "hanzhong_returned")
	go(6, 8)
	check(c.code == "94" and app.people.by_role(1) != null and not ui.busy(), "Liu Bei awaits audience")
	approach(7, 5)
	check(c.step == Step.BEIFA and f.s.flags.get("king_done", false), "King of Hanzhong")
	check(f.s.flags.get("north_done", false), "northern expedition")
	go(7, 30)
	approach(6, 9)
	no()
	yes()
	approach(7, 9)
	no()
	yes()
	check(4 in f.s.order + f.s.reserve and 6 in f.s.order + f.s.reserve, "Guan Xing and Zhang Bao join")
	check(not app.people.by_role(4) and not app.people.by_role(6), "both recruits leave Hanzhong")
	if failures:
		return
	go(15, 29)
	go(140, 106)
	battle(91)
	go(161, 138)
	battle(92)
	go(161, 138)
	check(c.code == "91" and not app.people.by_role(205), "no Fu Gan before letter")
	go(25, 18)
	var patient: int = f.s.order.back()
	army.set_troops(patient, 0)
	f.s.spent = 3
	var fee: int = f.s.gold
	f.update_walk()
	approach(6, 3)
	no()
	check(
		(
			not army.standing(patient)
			and f.s.spent == 3
			and not ui.busy()
			and "\f".join(ui.pages) == c.text_for("68c")
		),
		"declining treatment keeps losses and shows #68C"
	)
	approach(6, 3)
	yes()
	check(f.inn.active, "Hua Tuo treats patients before the letter")
	for frame in 260:
		if not f.inn.active:
			break
		f.advance(1. / 60.)
	check(
		ui.mode == ui.Mode.TALK and "\f".join(ui.pages) == c.text_for("68c"),
		"Hua Tuo gives a parting message after treatment"
	)
	check(
		(
			army.standing(patient)
			and f.s.order.all(func(id): return army.member(id).hp == army.maximum(id))
			and f.s.spent == 0
			and f.s.gold == fee
		),
		"Hua Tuo revives and heals the deployed party for free"
	)
	pages()
	go(9, 15)
	go(5, 29)
	go(203, 144)
	battle(93)
	go(203, 144)
	check(
		f.s.flags.get("done_93", false) and not f.s.flags.get("ji_done", false),
		"Anding alone does not summon Ji Ping"
	)
	go(7, 22)
	check(app.people.active.size() == 1 and app.people.by_role(325) != null, "Jiang's mother alone")
	go(9, 15)
	go(7, 7)
	check(not app.people.by_role(293), "Ji Ping is still absent")
	record(8)
	check(not f.s.flags.get("ji_done", false), "reloading does not bypass the ambush")
	go(5, 14)
	go(25, 29)
	go(193, 123)
	check(f.s.flags.recovery == 24, "95 opening sets the Anding checkpoint")
	lose_battle(95)
	check(
		c.code == "R47-28" and cell() == Vector2i(13, 4) and app.people.by_role(293) != null,
		"Ji Ping rescues after ambush"
	)
	check(
		(
			not f.s.flags.get("done_95", false)
			and f.s.order.all(func(id): return army.member(id).hp == army.maximum(id))
		),
		"95 restores the entire deployed party"
	)
	pages()
	key(KEY_DOWN)
	key(KEY_Z)
	check(
		ui.mode == ui.Mode.TALK and ui.pages.has(c.text_for("6ac")),
		"$A25C Ji Ping repeats only his last line"
	)
	pages()
	check(not c.roster.carries(0x7e) and f.current.get("id", "") == "confirm", "Ji Ping repeats the question")
	yes()
	check(f.s.flags.get("doctor_letter", false) and c.roster.carries(0x7e), "Ji Ping's letter")
	go(5, 14)
	go(25, 29)
	go(161, 138)
	approach(25, 19)
	yes()
	check(not ui.busy() and app.people.by_role(205) != null, "say yes to the guard and back off")
	approach(25, 19)
	check(f.current.get("id", "") == "confirm", "Fu Gan repeats his warning")
	key(KEY_DOWN)
	key(KEY_Z)
	check(ui.mode == ui.Mode.TALK and ui.portrait.texture == app.people.portrait(445), "Fu Gan speaks before battle")
	pages()
	battle(94)
	check(f.s.flags.get("fu_done", false) and not app.people.by_role(205), "Fu Gan routed")
	go(25, 18)
	normal_talk(6, 3, "6b6", 0x7e)
	record(10)
	approach(6, 3)
	check(ui.words.text == "是否使用介绍信？", "doctor letter prompt")
	no()
	check(not f.s.flags.has("doctor_arrived") and c.roster.carries(0x7e), "decline doctor letter")
	approach(6, 3)
	yes()
	check(f.s.flags.get("doctor_arrived", false) and not app.people.by_role(294), "Hua Tuo leaves Nanan")
	go(9, 15)
	go(5, 29)
	go(203, 144)
	check(c.code == "8D", "enter Anding after treatment")
	go(7, 22)
	check(c.code == "R47-18", "enter Jiang household")
	check(app.people.active.size() == 3 and app.people.by_role(294) != null, "doctor and patient in Anding")
	approach(2, 3)
	check(
		f.s.flags.get("mother_counsel", false) and f.s.flags.recovery == 25,
		"mother changes checkpoint to her room"
	)
	go(9, 15)
	check(c.code == "8D" and not ui.busy(), "Jiang Wei waits for departure")
	go(25, 29)
	check(c.code == "00" and cell() == Vector2i(203, 144), "out of Anding before interception")
	battle(96)
	pages()
	check(f.s.flags.get("mother_done", false) and not app.people.by_role(282), "Jiang Wei intercepts once")
	check(
		(
			c.code == "97"
			and cell() == Vector2i(7, 6)
			and app.people.by_role(8) != null
			and app.people.by_role(18) != null
		),
		"automatic Anding audience"
	)
	check_audience(7, 6)
	no()
	check(f.current.get("id", "") == "confirm" and app.people.by_role(18) != null, "repeat officer handover")
	yes()
	check(18 in f.s.order + f.s.reserve and not app.people.by_role(18), "Jiang Wei joins")
	check(c.step == Step.JIETING and not ui.busy(), "Jiang Wei's order needs no extra vote")
	go(7, 30)
	check(c.code == "8D" and cell() == Vector2i(24, 7), "restored Anding palace exit")
	go(25, 29)
	check(
		c.code == "00" and cell() == Vector2i(203, 144) and not app.people.by_role(282),
		"restored Anding gate"
	)
	warp("R47-18", 8, 8)
	check(app.people.active.is_empty(), "sickroom cleared")
	for palace in ["95", "96", "98"]:
		warp(palace, 8, 16)
		check(app.people.active.is_empty(), "no early handover in " + palace)
	warp("97", 8, 16)
	check(not app.people.by_role(18), "no reappearance after handover")
	check(c.step == Step.JIETING and app.people.by_role(8) != null, "Kongming stays until entering Tianshui")
	warp("98", 8, 16)
	check(
		not app.people.by_role(8) and not f.s.flags.get("tianshui_entered", false),
		"the palace alone cannot move Kongming"
	)
	warp("00", 203, 144)
	go(193, 123)
	battle(97)
	go(193, 123)
	check(c.code == "8E", "capture Tianshui")
	check(
		not app.people.portrait(431) and app.people.portrait(459) != null,
		"Tianshui informant is not Liu Zhang"
	)
	go(6, 7)
	record(8)
	check(
		not app.people.by_role(8) and not f.s.flags.get("tianshui_entered", false),
		"no Kongming before Tianshui stay"
	)
	go(7, 30)
	stay(13, 22, "tianshui_entered")
	go(6, 7)
	check(c.code == "98", "enter Tianshui court")
	check(app.people.by_role(8) != null and not app.people.by_role(284), "only Kongming receives the report")
	approach(8, 5)
	check(f.s.flags.get("pass_hint", false), "Kongming dispatches Jiang Wei")
	go(7, 30)
	go(17, 29)
	go(213, 106)
	battle(98)
	go(213, 106)
	pages()
	check(not c.roster.carries(0x7f), "entering Chencang only gives a hint")
	go(5, 5)
	check(c.code == "6D" and app.warehouse_site() == "22", "Chencang warehouse")
	go(10, 8)
	key(KEY_Z)
	pages()
	check(c.roster.carries(0x7f), "pass")
	go(9, 14)
	go(17, 29)
	normal_talk(182, 112, "6e3", 0x7f)
	approach(182, 112)
	check(ui.words.text == "是否使用渡航书？", "pass prompt")
	no()
	check(c.roster.carries(0x7f) and not f.s.flags.get("done_99", false), "declining keeps the ferry pass")
	approach(182, 112)
	yes()
	battle(99)
	check(not c.roster.carries(0x7f), "victory hands over the ferry pass")
	go(182, 111)
	walk(Vector2i.UP)
	for tick in 200:
		if not c.ferry.sailing:
			break
		c.advance_ferry(1. / 60., c.ferry.ashore)
	check(cell() == c.ferry.JIE, "Jieting crossing")
	# 街亭南面五处伏兵。战胜只开放撤退，失败也能在天水接着交接。
	go(154, 80)
	battle(100)
	check(
		18 in f.s.order and 8 in f.s.reserve and not f.s.flags.get("bo_done", false), "Jiang Wei still leads"
	)
	go(154, 80)
	check(c.code == "82", "enter Jieting")
	go(15, 14)
	check(c.code == "00" and cell() == Vector2i(154, 81), "temporarily cut off beyond Jieting")
	for group in range(101, 106):
		var at: Vector2i = c.FieldEvents.LOCATIONS[group]
		go(at.x, at.y)
		if group == 102:
			escape_jieting()
		else:
			battle(group)
		if failures:
			return
	go(175, 102)
	sail(30)
	go(193, 123)
	check(c.code == "8E", "return to Tianshui")
	go(6, 7)
	check(c.code == "98" and app.people.by_role(8) != null, "Kongming awaits the general")
	record(2)
	approach(8, 5)
	check(
		f.s.flags.get("bo_done", false) and 18 in f.s.reserve and not f.s.advisor and c.roster.carries(0x3f),
		"Kongming returns with crossbow"
	)
	go(7, 30)
	go(17, 29)
	go(182, 111)
	sail(29)
	go(153, 93)
	battle(106)
	go(154, 80)
	battle(107)
	go(154, 80)
	go(25, -1)
	check(c.code == "00" and cell() == Vector2i(154, 80), "north of Jieting")
	go(165, 77)
	check(c.code == "65", "to Xiegu")
	go(48, 51)
	check(c.code == "00" and cell() == Vector2i(168, 78), "through cave")
	go(203, 84)
	check(c.code == "61", "book cave")
	go(29, 26)
	f.investigate()
	pages()
	check(
		c.roster.carries(0x6a) and 0x6a not in f.s.key_items and f.army.bag_index(8, 0x6a) >= 0,
		"rain book delivered to Kongming in cave"
	)
	go(5, 60)
	go(185, 76)
	battle(108)
	go(185, 76)
	go(40, 14)
	early_qishan()
	go(173, 63)
	battle(109)
	record(13)
	go(169, 43)
	battle(111)
	check(
		not f.s.flags.get("lu_reached", false) and f.s.flags.get("done_111", false),
		"Qishan fight opens before Lu entry"
	)
	record(13)
	early_qishan()
	go(173, 63)
	check(c.code == "90", "Lu captured")
	go(6, 7)
	check(
		c.code == "99" and not app.people.by_role(1) and not ui.busy(), "no early audience, book not a gate"
	)
	go(7, 30)
	go(15, 29)
	check(not ui.busy() and not f.s.flags.get("done_112", false), "Qishan and Hulu are separate")
	qishan(true)
	go(200, 45)
	battle(112)
	check(
		c.step == Step.WEI and f.s.flags.get("lu_report", false) and not app.people.by_role(285),
		"Cao Cao defeated and dispatch received"
	)
	check(4 in f.s.order, "Guan Xing stays until Lu audience")
	qishan(false)
	go(173, 63)
	check(not app.people.by_role(5), "no Guan Suo before audience")
	go(6, 7)
	check(c.code == "99" and app.people.by_role(1) != null and not ui.busy(), "Liu Bei waits in Lu")
	approach(7, 5)
	check(f.s.flags.get("lu_audience", false) and 4 in f.s.reserve, "Guan Xing leaves after orders")
	go(7, 30)
	check(c.code == "90" and cell() == Vector2i(6, 7) and ui.busy(), "Guan Suo approaches on the hall exit")
	pages()
	no()
	yes()
	check(5 in f.s.order + f.s.reserve and f.s.flags.get("suo_done", false), "Guan Suo answers the summons")
	go(6, 9)
	check(cell() == Vector2i(6, 9) and not ui.busy(), "no second invitation further south")
	go(15, 29)
	qishan(true)
	go(199, 49)
	battle(113)
	check(not f.s.flags.get("wei_done", false), "ambush is not the thunder battle")
	go(199, 61)
	battle(114)
	weishui(false)
	go(209, 78)
	thunder(115)
	check(
		c.code == "6F" and cell() == Vector2i(2, 6) and f.s.flags.recovery == 28,
		"scripted collapse at Huang's west bed"
	)
	if failures:
		return
	record(3)
	approach(12, 3)
	check(f.s.flags.get("tea1", false), "Huang requests tea")
	leave_huang()
	weishui(true)
	qishan(false)
	xiegu(false)
	go(168, 78)
	go(-1, 51)
	go(154, 80)
	go(15, 14)
	go(175, 102)
	sail(30)
	go(193, 123)
	go(25, 22)
	check(c.code == "R47-4", "tea shop in Tianshui")
	approach(12, 2)
	no()
	check(not c.roster.carries(0x6b), "decline tea")
	approach(12, 2)
	yes()
	check(c.roster.carries(0x6b), "tea")
	go(5, 14)
	go(17, 29)
	go(182, 111)
	sail(29)
	go(154, 80)
	go(25, -1)
	go(165, 77)
	go(48, 51)
	xiegu(true)
	qishan(true)
	weishui(false)
	visit_huang()
	check(ui.words.text == "是否使用茶？", "tea prompt")
	yes()
	check(c.roster.carries(0x6c), "kettle")
	leave_huang()
	weishui(true)
	qishan(false)
	xiegu(false)
	go(180, 81)
	check(c.code == "83" and not ui.busy(), "spring not automatic at village entrance")
	approach(16, 22)
	check(f.current.title == "取些泉水吗" and not f.current.extra.has("items"), "ask to draw spring water")
	no()
	check(not f.s.flags.get("spring_water", false), "no water on cancel")
	approach(16, 22)
	yes()
	go(15, 29)
	xiegu(true)
	qishan(true)
	weishui(false)
	visit_huang()
	check(ui.words.text == "是否使用水壶？", "present spring water")
	yes()
	leave_huang()
	weishui(true)
	qishan(false)
	go(173, 63)
	go(25, 20)
	approach(3, 2)
	check(c.roster.carries(0x6d), "tea set")
	go(9, 15)
	go(15, 29)
	qishan(true)
	weishui(false)
	visit_huang()
	check(ui.words.text == "是否使用茶具？", "tea set prompt")
	yes()
	check(f.s.flags.get("spell_done", false), "spell learned")
	leave_huang()
	check(f.s.flags.get("lure_planned", false), "plan on leaving village")
	go(209, 78)
	thunder(116)
	check(c.code == "6F" and cell() == Vector2i(2, 6), "chant timeout back on bed")
	leave_huang()
	go(209, 78)
	thunder(116, true)
	battle(117)
	check(c.step == Step.LAST, "thunder stratagem broken")
	if failures:
		return
	go(209, 78)
	check(c.code == "85" and cell() == Vector2i(14, 0), "enter Wuzhang from north")
	f.s.gold = 999
	approach(13, 8)
	yes("77c")
	check(f.s.gold == 999 and not c.roster.carries(0x65), "medicine short")
	f.s.gold = 1000
	approach(13, 8)
	no()
	check(f.s.gold == 1000, "decline free")
	approach(13, 8)
	yes()
	check(f.s.gold == 0 and c.roster.carries(0x65), "medicine paid")
	go(14, 14)
	go(234, 68)
	go(19, 19)
	check(c.code == "6E", "Chisong's house")
	normal_talk(13, 3, "780", 0x65)
	approach(13, 3)
	check(ui.words.text == "是否使用九转丹？", "medicine prompt")
	no()
	check(
		not ui.busy() and c.roster.carries(0x65) and not f.s.flags.get("bagua_done", false),
		"decline medicine"
	)
	approach(13, 3)
	# 随机战利品也可能是蛇戟。检验事件前后数量、渡口和存档，而非假设背包里没有。
	var prior_halberds := halberd_count()
	yes()
	check(
		f.s.flags.get("bagua_done", false) and halberd_count() == prior_halberds and c.ferry_route() != 32,
		"medicine gives only the route clue"
	)
	if not prior_halberds:
		army.stash(0x43)
	record(5)
	check(
		c.roster.carries(0x43) and not f.s.flags.get("halberd", false) and c.ferry_route() != 32,
		"loot cannot trigger crossing on reload"
	)
	go(5, 14)
	go(15, 22)
	go(212, 85)
	check(c.code == "67" and cell() == Vector2i(53, 15), "maze entrance")
	if failures:
		return
	for i in 19:
		walk(Vector2i.DOWN)
	for i in 20:
		walk(Vector2i.RIGHT)
	check(cell() == Vector2i(73, 34), "nineteen south from entrance then twenty east")
	walk(Vector2i.DOWN)
	walk(Vector2i.DOWN)
	check(c.code == "00" and cell() == Vector2i(215, 88), "stone exit")
	go(225, 91)
	battle(118)
	go(225, 91)
	check(
		c.code == "80" and f.s.flags.recovery == 29 and not ui.busy(),
		"enter Changan after Zhang Liao's first battle"
	)
	approach(6, 10)
	check(
		halberd_count() == maxi(1, prior_halberds) + 1 and f.s.flags.get("halberd", false),
		"halberd in Changan"
	)
	go(23, 40)
	go(237, 102)
	check(c.code == "66", "Iron Gate Gorge")
	go(128, 34)
	check(c.code == "00" and cell() == Vector2i(240, 103), "cross Iron Gate Gorge")
	approach(242, 77)
	battle(119)
	check(not app.people.by_role(290), "Zhang Liao left the port")
	go(242, 76)
	sail(32)
	for group in [120, 121, 122]:
		var at: Vector2i = c.FieldEvents.LOCATIONS[group]
		go(at.x, at.y)
		battle(group)
	go(274, 123)
	go(23, 29)
	go(287, 121)
	battle(124)
	battle(123)
	check(c.step == Step.EPILOG, "Luoyang falls")
	go(287, 121)
	check(c.code == "8C" and not ui.busy(), "ending waits at Luoyang hall")
	go(23, 9)
	record(8)
	check(
		not app.people.by_role(1) and not f.s.flags.get("luoyang_rest", false),
		"no ending before Luoyang stay"
	)
	go(7, 30)
	stay(27, 35, "luoyang_rest")
	go(23, 9)
	check(c.code == "9A" and app.people.by_role(1) != null and not ui.busy(), "court awaiting player")
	approach(7, 5)
	check(f.s.flags.get("end_done", false) and c.step == Step.COMPLETE, "grand reunion")
	check(ui.mode == ui.Mode.ENDING, "ending follows final speech")
	if ui.mode == ui.Mode.ENDING:
		ui.advance(170.)
	check(c.code == "9A" and not ui.busy(), "back in court")
	check(Six.valid_party(f.s), "final party valid")


func normal_talk(x: int, y: int, line: String, item: int):
	if failures:
		return
	go(x, y, true)
	if failures:
		return
	key(KEY_Z)
	check(ui.mode == ui.Mode.TALK and "\f".join(ui.pages) == c.text_for(line), "ordinary dialogue #" + line)
	pages()
	check(
		not ui.busy() and c.actions.is_empty() and c.roster.carries(item),
		"end dialogue before offering item #" + line
	)


func approach(x: int, y: int):
	if failures:
		return
	go(x, y, true)
	if failures:
		return
	key(KEY_Z)
	check(ui.busy(), "talk to " + str(Vector2i(x, y)))
	pages()


func sail(n: int):
	if failures:
		return
	var a: Vector2i = c.ferry.source(n)
	check(cell() == a, "ferry source " + str(n))
	walk(Vector2i(c.ferry.outward[a]))
	check(c.ferry.sailing and c.ferry.number == n, "depart " + str(n))
	for tick in 500:
		if not c.ferry.sailing:
			break
		c.advance_ferry(1. / 60., c.ferry.ashore)
	check(cell() == c.ferry.destination(n) and not c.ferry.sailing, "landing " + str(n))


func escape_jieting():
	if failures:
		return
	var before := cell()
	key(KEY_Z)
	for i in 400:
		if f.combat and not ui.wipe.visible and f.current.get("id", "") in ["battle", "battle_text"]:
			break
		ui.advance(1. / 60.)
	for i in 40:
		if f.current.get("id", "") != "battle_text":
			break
		key(KEY_Z)
	check(f.combat and f.fight.fixed == 102, "ambush at street")
	if failures:
		return
	army.rng.seed = 1
	for attempt in 40:
		if not f.combat:
			break
		if f.current.get("id", "") == "battle":
			f.current.pos = 5
			key(KEY_Z)
		for tick in 300:
			if not f.combat or f.current.get("id", "") == "battle":
				break
			for u in f.fight.sides[0]:
				u.hp = f.army.maximum(u.id)
			f.advance(.25)
	pages()
	check(
		not ui.busy() and cell() == before + Vector2i.DOWN and not f.s.flags.get("done_102", false),
		"successful escape steps south"
	)


func early_qishan():
	if failures:
		return
	go(169, 43)
	check(
		c.code == "84" and cell() == Vector2i(8, 28) and not f.s.flags.get("lu_reached", false),
		"Qishan guards before entering Lu"
	)
	for x in [8, 7]:
		if x == 7:
			walk(Vector2i.LEFT)
		walk(Vector2i.UP)
		check(cell() == Vector2i(x, 28), "Qishan guard blocks " + str(x))
		key(KEY_Z)
		check(
			ui.mode == ui.Mode.TALK and "\f".join(ui.pages) == c.text_for("717"),
			"Qishan guard response " + str(x)
		)
		pages()
	walk(Vector2i.DOWN)
	check(c.code == "00", "Qishan always allows return to Lu")


func qishan(north: bool):
	if failures:
		return
	go(169, 43)
	check(c.code == "84" and cell() == Vector2i(8, 28 if north else 0), "Qishan entry " + str(north))
	go(8, -1 if north else 29)
	check(c.code == "00" and cell() == Vector2i(169, 43), "Qishan exit")


func weishui(north: bool):
	if failures:
		return
	go(199, 61)
	check(
		c.code == "9D" and cell() == (Vector2i(9, 13) if north else Vector2i(23, 0)),
		"Weishui entry " + str(north)
	)
	go(23 if north else 9, -1 if north else 14)
	check(c.code == "00" and cell() == Vector2i(199, 61), "Weishui exit")


func xiegu(north: bool):
	if failures:
		return
	go(185, 76)
	check(c.code == "R103-26", "Xiegu entry")
	go(40 if north else 31, 14 if north else 29)
	check(c.code == "00" and cell() == Vector2i(185, 76), "Xiegu exit")


func visit_huang():
	if failures:
		return
	go(214, 23)
	go(23, 8)
	check(c.code == "6F", "Huang's house")
	approach(12, 3)


func leave_huang():
	if failures:
		return
	go(8, 14)
	go(23, 15)
	pages()
	check(c.code == "00", "leave Huang's house")


func thunder(group: int, counter := false):
	if failures:
		return
	check(ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == group, "lightning encounter " + str(group))
	if failures:
		return
	var money: int = f.s.gold
	key(KEY_Z)
	for i in 400:
		if f.combat and not ui.wipe.visible:
			break
		ui.advance(1. / 60.)
	var sent := false
	var chant := 0
	for i in 700:
		if not f.combat:
			break
		match f.thunder.phase:
			f.thunder.Phase.IDLE:
				key(KEY_Z)
				if f.thunder.phase == f.thunder.Phase.CHANT:
					continue
			f.thunder.Phase.CHANT:
				chant += 1
				if counter and not sent:
					sent = true
					key(KEY_DOWN)
					for k in [KEY_UP, KEY_UP, KEY_DOWN, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
						key(k)
		f.advance(1. / 60.)
	check(
		not f.combat and f.s.gold == money and f.fight.ended == ("lure" if counter else "thunder"),
		"no ordinary reward/penalty"
	)
	if group == 116 and not counter and 8 in f.s.order and army.member(8).hp > 0:
		check(chant == 240, "240 frame input window")
	pages()


func defeat_flow():
	# 攻下汉中后回涪水城门找杨怀。还没进城，败北应回汉中。
	inject([3, 15, 87, 123, 124], 3)
	f.s.chapter = 6
	f.s.flags.merge(
		{
			"chapter_six": Step.SHU,
			"visited_fu": true,
			"liu_done": true,
			"ma_done": true,
			"done_58": true,
			"done_59": true,
			"done_62": true,
			"zhanglu_done": true,
			"yang_invited": true
		},
		true
	)
	warp("4C", 15, 28)
	warp("00", 119, 160)
	approach(119, 161)
	lose_battle(64)
	check(
		c.code == "94" and cell() == Vector2i(7, 6) and not f.s.flags.get("done_64", false),
		"defeat outside Fushui back to Hanzhong"
	)
	# —— 五丈原败北：水位 28 复归黄石公家 ——
	f.s.level = 3
	for id in f.s.order + f.s.reserve:
		f.army.member(id).hp = f.army.maximum(id)
	f.s.flags.chapter_six = Step.WEI
	f.s.flags.wei_done = true
	f.s.flags.spell_done = true
	warp("6F", 8, 12)
	pages()
	warp("00", 209, 77)
	walk(Vector2i.DOWN)
	thunder(116)
	check(c.code == "6F" and cell() == Vector2i(2, 6), "no able Kongming cannot counter")
	warp("00", 209, 74)
	ui.encounter(117)
	lose_battle(117)
	check(c.code == "6F" and cell() == Vector2i(12, 5), "defeat back to Huang Shigong")


func halberd_count() -> int:
	var total := 0
	for list in c.roster.item_lists(0x43):
		for row in list:
			if row[0] == 0x43:
				total += row[1]
	return total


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
		"restored state"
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
	f.records.folder = "user://chapter6_test_" + str(Time.get_unix_time_from_system())
	await process_frame
	key(KEY_ENTER)
	await process_frame
	key(KEY_ENTER)
	await process_frame
	preload("res://tools/support/dialogue_steps.gd").opening(ui)
	await process_frame
	pages()
	flow()
	if "--rift" in OS.get_cmdline_user_args():
		for id in c.Rift.CHAISANG + [67, 55, 15]:
			check((f.s.order + f.s.reserve).count(id) == 1, "epilogue guest " + str(id))
	defeat_flow()
	record(6)
	print("CHAPTER SIX ", checks, " checks, ", failures, " failures")
	quit(1 if failures > 0 else 0)
