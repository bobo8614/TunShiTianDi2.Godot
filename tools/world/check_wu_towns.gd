extends "res://tools/support/wu_journey.gd"
var roles := 0
var counters := 0
var offices := 0
var reach := 0
var doors := 0
var visited := {}
var paths := []
var phase := 0
# 同一民居在不同城有不同住户。分别从每个真实入口走格，不能按室内地图号去重。
var treasures := 0
const OPEN := {
	36: "inn",
	37: "shop",
	38: "shop",
	39: "offers",
	40: "inn",
	41: "train",
	42: "shop",
	43: "offers",
	170: "inn"
}


func run():
	ready_game()
	for i in [0, 1, 2]:
		phase = i
		field.s.flags.deferred_wu = true
		if i == 1:
			field.s.flags.wu = Stage.START.duplicate(true)
		if i == 2:
			wu.progress.merge(
				{
					"01": true,
					"02": true,
					"03": true,
					"04": true,
					"05": true,
					"06": true,
					"07A": true,
					"oath": true,
					"ST": true,
					"JS": true,
					"clues": 3,
					"CC": true,
					"WL": true
				},
				true
			)
		visited.clear()
		paths.clear()
		roles = 0
		counters = 0
		offices = 0
		reach = 0
		doors = 0
		treasures = 0
		for p in host.doors:
			var row = host.doors[p]
			if p.y < 1020 or p.y >= 1380 or row[2] in ["00", "01"]:
				continue
			var code_at = "3C" if p == Vector2i(233, 1160) else row[2]
			var spawn = Vector2i(24, 43) if code_at == "3C" else Vector2i(row[3], row[4])
			var world = p - Vector2i(0, 1020)
			var path = [[host.by_code["00"], wu.center(world), Vector2.DOWN]]
			paths.append([code_at, spawn, path])
		var cursor := 0
		while cursor < paths.size():
			var job = paths[cursor]
			cursor += 1
			var k: String = job[0]
			var trail: Array = job[2]
			var a = trail.back()
			var dest = Vector2i(a[1] / 16.)
			var key: String = host.maps[a[0]].code + "/" + str(dest.x) + "/" + str(dest.y)
			if key in visited:
				continue
			visited[key] = k
			host.history.clear()
			host.history.append_array(trail)
			host.open_map(host.by_code[k], true)
			host.pos = wu.center(job[1])
			if not host.valid(host.pos):
				if k == "67":
					continue
				var base = host.pos
				for rad in range(1, 5):
					for delta in STEPS:
						var v = base + Vector2(delta) * rad * 16
						if host.valid(v):
							host.pos = v
							break
					if host.valid(host.pos):
						break
			host.form_up(Vector2.DOWN, true)
			if int(host.maps[host.index].kind) in [4, 8] and host.people.active.is_empty():
				continue
			audit(key, k, trail)
		check(offices == 16 and counters == 176, "16 处原版编成所及全部柜台")
		check(reach == doors and doors >= 350 and treasures >= 77, "城内房门和宝物")
		print(
			"TOWNS phase ",
			i,
			" entrances ",
			visited.size(),
			" residents ",
			roles,
			" counters ",
			counters,
			" reached ",
			reach,
			"/",
			doors,
			" loot ",
			treasures
		)
	finish()


func note(relation: String, k: String, tag: String):
	check(false, "%s %s %s %s" % [phase, relation, k, tag])


func audit(key: String, k: String, trail: Array):
	var entry = host.maps[host.index]
	var anchor = Vector2i(entry.origin[0], entry.origin[1])
	var start = cell()
	var todo := [start]
	var seen := {start: true}
	var targets := {}
	var index := 0
	var exits := 0
	var available := {}
	while index < todo.size():
		var q = todo[index]
		index += 1
		for d in STEPS:
			var pt = q + d
			if pt in seen:
				continue
			var person = host.people.look(host, wu.center(q), Vector2(d))
			if person:
				available[person.id] = [q, Vector2(d)]
			if host.people.occupied(wu.center(pt)):
				continue
			var flag: int = host.tile_flag(pt)
			var world = pt + anchor
			if world in host.doors and flag == 8:
				targets[world] = true
				continue
			if flag in [9, -1]:
				exits += 1
			if flag not in range(8) and k != "27":
				continue
			if k == "27" and flag not in range(9) and flag != 10:
				continue
			todo.append(pt)
			seen[pt] = true
	var indoor = entry.kind in [4, 8]
	var has_home = not host.people.active.is_empty()
	# 原本的空屋允许留空。没有居民也要检查宝物和通行。
	if not indoor or has_home:
		for target in field.army.db.chests.keys() + field.army.db.hidden.keys():
			var pair = target.get_slice("@", 0).split(",")
			var coord = Vector2i(int(pair[0]), int(pair[1]))
			var pos = coord - anchor
			if (
				not Rect2i(Vector2i.ZERO, host.grid.get_size()).has_point(pos)
				or host.treasure_key(coord) != target
			):
				continue
			treasures += 1
			# 火焰盾仍用村界外的原编号，从客栈西侧路尽头朝西调查。
			var search_at: Vector2i = Vector2i(4, 22) if k == "P60-24" and target == "385,927" else pos
			if host.tile_flag(pos) in range(8) and not search_at in seen:
				note(key, k, "取不到宝物 " + str(search_at))
	if host.people.occupied(host.pos):
		note(key, k, "overlap " + str(start))
	if k in ["26", "37", "38", "41", "42", "9B", "3A", "9A"] and wu.active and not (k == "37" and wu.between):
		# 剧情走位和伏兵退场另测。平时不在原有街道、宫殿之外再造人群。
		for resident in host.people.active:
			var row: Dictionary = host.people.cast[resident.id]
			check(k in row.codes and resident.home == host.people.home_point(row), "原版站位 " + key + str(resident.id))
	if exits == 0 and (has_home or not indoor):
		note(key, k, "no exit " + str(start) + " reach " + str(todo.size()))
	if k in ["10", "4C", "8E", "90", "83", "8C"]:
		check(host.people.by_slot(353) == null, "不在街上增加驿卒 " + key)
	var clerk = host.people.by_slot(42)
	var original: Dictionary = host.people.cast[42]
	check((clerk != null) == (k in original.codes), "仅在原版编成所出现店员 " + key)
	if clerk:
		offices += 1
		check(clerk.cell == host.people.home_point(original), "编成店员原位 " + key)
	if key in ["8C/7/7", "8C/7/24", "8C/27/24", "02/25/9", "26/19/4", "37/5/31", "2D/7/8"]:
		check(not has_home, "保留空屋 " + key)
	if key == "P37-5/41/19":
		var monk = host.people.by_slot(100)
		check(monk != null and monk.cell == host.people.home_point(host.people.cast[100]), "镇国寺原位")
	if k in ["18", "26", "28"]:
		check(not host.people.by_slot(39), "街上不另设道具商 " + k)
	var seller: int = wu.residents.ITEM_SELLERS.get(key, -1)
	if seller >= 0:
		check(host.people.by_slot(seller) != null, "屋内卖货居民 " + key)
	for actor in host.people.active:
		roles += 1
		var at := Vector2i(actor.cell / 16.)
		var loot_key: String = host.treasure_key(at + anchor)
		check(loot_key not in field.army.db.chests and loot_key not in field.army.db.hidden, "挡住搜查点 " + key)
		if actor.data.counter:
			counters += 1
		if not actor.id in available:
			note(key, k, "cannot reach %s%s %s from %s" % [actor.id, actor.data.name, at, start])
		if (
			host.tile_flag(at) not in range(8)
			and not (k == "94" and actor.id == 353 and at == wu.town.original_cell(463))
			and actor.id in [353, 354, 42, 218]
			and (actor.data.has("postwar") or actor.id == 354)
		):
			note(key, k, "standing in wall %s%s %s" % [actor.id, actor.data.name, at])
	var flag_copy: Dictionary = field.s.flags.duplicate(true)
	for actor in host.people.active.duplicate():
		if actor.id not in available:
			continue
		var spot = available[actor.id]
		host.pos = wu.center(spot[0])
		host.form_up(spot[1], true)
		host.gate_delay = 0.
		var actual = host.people.look(host, host.pos, host.facing[0])
		if not actual or actual.id != actor.id:
			note(key, k, "交谈对象不符 " + actor.data.name)
			continue
		ui.campaign.dialogue = false
		press()
		if actor.id == seller:
			verify_service(key, k, 39)
		elif actor.data.counter:
			verify_service(key, k, actor.id)
		elif ui.mode == ui.Mode.TALK:
			var line: String = "".join(ui.pages).replace("\n", "")
			check(not line.is_empty() and not ("{" in line), "空话或未替换的名字 " + key + " " + str(actor.id))
			if actor.data.has("postwar"):
				check(ui.pages.size() <= 2, "冗长对白 " + key)
			if k == "8C" and actor.id == 415 and "--story-record" in OS.get_cmdline_user_args():
				check("三代" in line, "洛阳旧笑话")
		else:
			check(ui.busy(), "无响应 " + key + str(actor.id))
		# 审查首轮对白，不替玩家接受任务。各分支有单独的全流程检查。
		ui.campaign.actions.clear()
		ui.campaign.dialogue = false
		wu._speakers.clear()
		wu._after = Callable()
		ui.talking = -1
		ui.box.hide()
		ui.change(ui.Mode.FIELD)
		field.close()
		host.people.finish()
		field.s.flags = flag_copy.duplicate(true)
	host.pos = wu.center(start)
	host.form_up(Vector2.DOWN, true)
	for world in host.doors:
		var tile = world - anchor
		if not Rect2i(Vector2i.ZERO, host.grid.get_size()).has_point(tile) or host.tile_flag(tile) != 8:
			continue
		var record = host.doors[world]
		if record[2] in ["00", "01"]:
			continue
		if record[5] and not has_home:
			continue
		doors += 1
		if not world in targets and not (world + Vector2i.RIGHT in targets):
			note(key, k, "unreachable door %s (%s) from %s" % [tile, record[2], start])
		else:
			reach += 1
		if trail.size() < 4:
			var history = trail.duplicate()
			history.append([host.index, wu.center(tile), Vector2.DOWN])
			paths.append([record[2], Vector2i(record[3], record[4]), history])


func verify_service(key: String, k: String, id: int):
	var intro := drain()
	var pan := page()
	var title = field.current.get("title")
	check(OPEN.has(id) and OPEN[id] == pan, "柜台未开放 %s %s %s %s %s" % [key, k, id, where(), intro])
	match pan:
		"offers":
			var offer: Array = field.current.extra.goods
			check(
				(
					not offer.is_empty()
					and offer.all(func(item): return field.army.item(item).get("price", 0) > 0)
				),
				"商品 " + key
			)
		"inn":
			check(field.location.inn > 0 and field.inn.price > 0, "房价 " + key)
			field.inn.line = 0
		"train":
			field.training.line = 0
		"shop":
			check(title == {37: "役所", 38: "保管所", 42: "编成所"}.get(id), "柜台类型 " + str(title))
