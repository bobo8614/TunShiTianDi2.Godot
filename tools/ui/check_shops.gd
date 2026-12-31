extends SceneTree
## 城市设施全量回归：从每座城市的真实门格走进设施共用视图，验证柜台按来源城市
## 解析货单、房价与训练价（系统表逐城对照），并完成购买、出售、住宿、训练各一遍。
const DIRS := [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
const GOLD := 65000
var app
var ui
var field
var army
var people
var checks := 0
var failures := 0
var cities := {}
var covered := {}
var city_here := ""


func _initialize():
	call_deferred("run")


func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func key(code: Key):
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	app._input(ev)


func pages():
	for tick in 400:
		if ui.mode != ui.Mode.TALK:
			break
		key(KEY_Z)


func choose(i: int):
	field.current.pos = i
	key(KEY_Z)
	pages()


func close_menu():
	for tick in 8:
		if ui.mode != ui.Mode.COMMAND:
			break
		key(KEY_X)
	pages()
	check(ui.mode == ui.Mode.FIELD, "menu closed " + city_here)


## 走进门格：站到门前可通行格，朝门走一步触发 arrive()。返回落地地图编号。
func enter(city: Dictionary, door: Vector2i) -> String:
	app.open_map(app.by_code[city.code])
	var origin: Vector2i = Vector2i(city.origin[0], city.origin[1])
	var cell: Vector2i = door - origin
	for step in DIRS:
		var stand: Vector2i = cell - Vector2i(int(step.x), int(step.y))
		var point: Vector2 = Vector2(stand) * 16 + Vector2(8, 8)
		if not app.valid(point) or app.people.occupied(point):
			continue
		app.place_test(stand.x, stand.y)
		var before: String = app.maps[app.index].code
		for tick in 40:
			app.walk(step, app.step_seconds(), 1)
			if app.maps[app.index].code != before:
				break
		return app.maps[app.index].code
	check(false, "stand before " + str(door) + " on " + city.code)
	return ""


func counters() -> Array:
	var out := []
	for a in people.active:
		if a.data.counter:
			out.append(a)
	return out


func talk_to(a) -> void:
	check(people.approach(app, int(a.id)), "approach counter " + city_here + " " + a.data.name)
	key(KEY_Z)
	pages()
	check(ui.mode == ui.Mode.COMMAND, "service menu " + city_here + " " + a.data.name)


## 期望城镇按城市来源独立推导（与原卡门牌一致），再与游戏内解析结果对照。
## 服务类型以游戏实际打开的页面为准（柜台对话槽值仅作记录）。
func service_menu(a, src: int) -> void:
	var k := 0
	match field.current.id:
		"shop", "offers":
			match field.current.title:
				"武器店":
					k = 0x49
				"道具店":
					k = 0x4e
				"编成所":
					k = 0x56
				"役所":
					k = 0x7a
				"保管所":
					k = 0x8c
		"inn":
			k = 0x40
		"train":
			k = 0x98
		_:
			k = 0
	if k == 0:
		check(false, "unknown service page " + field.current.id + " " + field.current.title + " " + city_here)
		close_menu()
		return
	var town: Dictionary = army.db.town[src]
	if not town.inn and not town.goal and not town.goods and not town.arms:
		town = army.db.town[2]
	match k:
		0x4e, 0x49:
			var want: int = town.arms if k == 0x49 else (town.goods if town.goods else 1)
			var goods: Array = army.db.shops[want]
			check(field.current.title == ("武器店" if k == 0x49 else "道具店"), "shop title " + city_here)
			check(field.pages[0].rows == ["买入", "卖出"] and field.pages[0].pos == 0, "default buy " + city_here)
			var name: String = army.item(goods[0]).name
			var price: int = army.item(goods[0]).price
			var gear: bool = army.slot(goods[0]) >= 0
			check(field.current.id == "offers", "offers page " + city_here)
			check(field.current.extra.goods == goods, "goods list " + city_here + " shop " + str(want))
			var gold: int = army.state.gold
			choose(0)
			var owner: int = army.state.order[0]
			check(
				(
					field.current.id == "members"
					and field.current.extra.ids == (army.state.order if gear else army.state.order + [0])
				),
				"recipient list " + city_here
			)
			choose(field.current.extra.ids.find(owner))
			check(
				field.current.id == "confirm" and field.current.rows == ["是", "否"] and field.current.pos == 0,
				"buy by default " + city_here
			)
			choose(1 if gear else 0)
			check(
				field.info.contains("购得" + name), "bought " + city_here + " " + name + " info=" + field.info
			)
			check(army.state.gold == gold - price, "gold after buy " + city_here)
			if field.current.id == "confirm":
				check(
					field.current.rows == ["再买一件", "返回"] and field.current.pos == 0,
					"repeat by default " + city_here
				)
				key(KEY_X)
			check(field.current.id == "offers", "return to offers " + city_here)
			key(KEY_RIGHT)
			check(
				field.current.id == "packs" and field.pages[0].pos == 1, "same inventory in sell " + city_here
			)
			var stock: Array = army.bag(owner)
			check(stock.any(func(r): return r[0] == goods[0]), "purchase held " + city_here)
			choose(0)
			check(field.current.id == "bag", "sell list " + city_here)
			var at: int = field.current.extra.items.find_custom(
				func(e): return e.k == goods[0] and e.worn < 0
			)
			check(at >= 0, "item in sorted list " + city_here)
			var back: int = army.state.gold
			choose(at)
			check(
				(
					field.current.id == "confirm"
					and field.current.rows == ["取消", "卖出"]
					and field.current.pos == 0
				),
				"cancel sale by default " + city_here
			)
			choose(1)
			var refund: int = price * 192 / 256
			check(army.state.gold == back + refund, "sold back " + city_here)
			check(not stock.any(func(r): return r[0] == goods[0]), "sold unit removed " + city_here)
			close_menu()
		0x40:
			var quote: String = people.text_for(int(a.id))
			var unit: int = int(people.book.prices[people.town][0])
			if unit <= 1:
				unit = int(people.book.prices[2][0])
			var price: int = unit * army.marching().size()
			check(quote.contains(str(price)), "inn quote price " + city_here + " quote=" + quote)
			check(
				ui.words.text == quote and field.current.rows == ["是", "否"] and field.inn.price == price,
				"inn quote " + city_here + " vs " + ui.words.text
			)
			army.member(army.state.order[0]).hp = 1
			var gold: int = army.state.gold
			choose(0)
			ui.advance(.6)
			check(army.state.gold == gold - price, "inn charged " + city_here)
			check(
				ui.words.text == "晚安" and army.member(army.state.order[0]).hp == 1,
				"inn goodnight " + city_here
			)
			ui.advance(.75)
			check(field.curtain.visible and field.curtain.color.a == 1., "inn blackout " + city_here)
			ui.advance(4.2)
			for id in army.active():
				check(army.member(id).hp == army.maximum(id), "inn heals " + city_here)
			check(ui.words.text == "早上好\n今天还请继续努力", "inn morning " + city_here)
			key(KEY_Z)
			ui.advance(.5)
			check(ui.mode == ui.Mode.FIELD and not people.speaker, "inn closed " + city_here)
		0x98:
			if not town.goal:
				town = army.db.town[2]
			check(
				(
					ui.words.text == "这里是训练所。\n费用为%d金，\n要接受训练吗？" % town.train
					and field.current.rows == ["是", "否"]
				),
				"train quote " + city_here
			)
			army.state.level = 1
			army.state.xp = 0
			var gold: int = army.state.gold
			var start: Vector2 = app.pos
			choose(0)
			if town.goal <= 1:
				check(ui.words.text.contains("再让您有所长进了"), "train floor " + city_here)
				check(not field.curtain.visible, "no training blackout " + city_here)
			else:
				check(army.state.gold == gold - town.train, "train charged " + city_here)
				check(ui.words.text == "遵命。请进吧！", "accept " + city_here)
				key(KEY_Z)
				ui.advance(8.5)
				check(
					(
						ui.black.visible
						and ui.words.text == "呀——\n嘿呀——\n嗬啊——"
						and app.pos == start + Vector2(-18, 2) * 16
					),
					"training yard " + city_here
				)
				key(KEY_Z)
				ui.advance(2.)
				check(ui.words.text == "喝呀——\n喝呀呀呀呀——", "training blows " + city_here)
				for page in 16 * town.goal:
					if field.training.line == 0:
						break
					key(KEY_Z)
				check(
					army.state.level == town.goal and army.state.xp == army.db.xp[town.goal - 1],
					"train to level " + city_here + " got " + str(army.state.level)
				)
				ui.advance(8.)
				check(
					ui.words.text == "辛苦了！" and app.pos == start and app.facing[0] == Vector2.UP,
					"counter return " + city_here
				)
			army.state.level = 5
			army.state.xp = army.db.xp[4]
			for page in 2:
				if ui.mode != ui.Mode.COMMAND:
					break
				key(KEY_Z)
			check(ui.mode == ui.Mode.FIELD, "read trainer reply " + city_here)
		0x56:
			check(field.current.rows == ["查看部将", "编入队伍", "离开队伍", "离开"], "roster rows " + city_here)
			close_menu()
		0x7a:
			check(field.current.rows == ["保存记录", "读取记录", "离开"], "office rows " + city_here)
			close_menu()
		0x8c:
			check(field.current.rows == ["寄存", "取回", "离开"], "vault rows " + city_here)
			close_menu()
	covered[string_of(k)] = int(covered.get(string_of(k), 0)) + 1


func string_of(k: int) -> String:
	return {
		0x40: "inn", 0x49: "arms", 0x4e: "goods", 0x56: "roster", 0x7a: "office", 0x8c: "vault", 0x98: "train"
	}[k]


func run():
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	field = ui.field
	army = field.army
	people = app.people
	field.records.folder = "user://shops_test_" + str(OS.get_process_id())
	field.encounters = false
	field.fast_text = true
	key(KEY_ENTER)
	key(KEY_ENTER)
	preload("res://tools/support/dialogue_steps.gd").opening(ui)
	pages()
	army.reset()
	field.update_walk()
	ui.xuzhou()
	# 空出初始行囊，避免整轮巡检把成员背包塞满。
	for id in army.state.order:
		army.member(id).bag = []
	army.state.armory = []
	var doors := 0
	for k in app.maps.size():
		var e: Dictionary = app.maps[k]
		if int(e.kind) not in [1, 6]:
			continue
		app.open_map(k)
		var size: Vector2i = app.grid.get_size()
		var origin: Vector2i = Vector2i(e.origin[0], e.origin[1])
		for loc in app.doors:
			var target: String = app.doors[loc][2]
			if not app.by_code.has(target):
				continue
			var room: Array = people.book.rooms.get(target, [])
			var svc := false
			for id in room:
				if people.cast[int(id)].counter:
					svc = true
			if not svc:
				continue
			var cell: Vector2i = loc - origin
			if not Rect2i(Vector2i.ZERO, size).has_point(cell):
				continue
			doors += 1
			city_here = e.code + "→" + target
			var arrived_code: String = enter(e, loc)
			check(arrived_code == target, "enter " + city_here + " got " + arrived_code)
			if ui.busy():
				continue
			army.state.gold = GOLD
			check(people.town == int(e.source), "town source " + city_here + " town=" + str(people.town))
			var present := counters()
			check(present.size() > 0, "counter present " + city_here)
			for a in present:
				talk_to(a)
				if ui.mode != ui.Mode.COMMAND:
					continue
				service_menu(a, int(e.source))
			cities[e.code] = true
	print("SHOPS ", doors, " facility doors, ", cities.size(), " cities, coverage ", covered)
	check(cities.size() >= 40, "city sweep breadth " + str(cities.size()))
	for want in ["inn", "arms", "goods", "roster", "office", "vault", "train"]:
		check(int(covered.get(want, 0)) > 0, "service type exercised " + want)
	print("SHOPS ", checks, " checks, ", failures, " failures")
	quit(1 if failures > 0 else 0)
