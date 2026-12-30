extends "res://tools/support/wu_journey.gd"
## 通过街亭、蜀栈道、斜谷、石阵、水道和西川山路，访问陆地与各码头不直接相连的地点。


func pass_gate(x: int, y: int, destination: String):
	if errors:
		return
	enter(x, y, destination)
	print("step ", x, ",", y, " -> ", where())


func run():
	ready_game()
	start_east()
	prepare_boat()
	from_port("祁山")
	pass_town(169, 43, "84")
	pass_town(173, 63, "90")
	pass_town(185, 76, "R103-26")
	pass_town(180, 81, "83")
	pass_gate(168, 78, "65")
	if not errors:
		claim(38, 16, "70,2191", "真空枪")
		claim(38, 16, "69,2191", "古锭刀")
	pass_gate(-1, 51, "00")
	pass_town(154, 80, "82")
	reboard(Vector2i(175, 102), Vector2i.DOWN)
	dock_at(Vector2i(182, 110), Vector2i.DOWN)
	pass_town(193, 123, "8E")
	pass_town(119, 82, "4C")
	pass_gate(114, 99, "V15-29-56")
	if not errors:
		leave()
	pass_gate(122, 110, "68")
	pass_gate(-1, 21, "00")
	pass_gate(114, 112, "P61-28")
	if not errors:
		leave()
	pass_gate(119, 123, "9C")
	if not errors:
		leave()
		reboard(Vector2i(125, 168), Vector2i.RIGHT)
		from_port("祁山")
		pass_town(199, 61, "9D")
		pass_town(209, 78, "85")
	pass_gate(212, 85, "67")
	if not errors:
		for i in 19:
			step(Vector2.DOWN)
		for i in 20:
			step(Vector2.RIGHT)
		step(Vector2.DOWN)
		step(Vector2.DOWN)
		print("exit ", where())
		check(cell() == Vector2i(215, 88), "石阵南门")
		step(Vector2.DOWN)
		pass_gate(215, 88, "67")
		step(Vector2.UP)
		for i in 20:
			step(Vector2.LEFT)
		for i in 20:
			step(Vector2.UP)
		print("return ", where())
		check(cell() == Vector2i(212, 85), "石阵北门")
	if not errors:
		pass_town(209, 78, "85")
		pass_town(199, 61, "9D")
		reboard(Vector2i(169, 26), Vector2i.UP)
		sail_to(Vector2i(304, 215))
		go(309, 214, false, true)
		step(Vector2.RIGHT)
		pass_gate(343, 268, "27")
		go(10, 4)
		drain()
		check(ui.campaign.ferry.canal.riding, "北口登船")
		go(42, 46, false, true)
		step(Vector2.DOWN)
		claim(42, 48, "186,423", "铜盾")
		go(42, 46)
		drain()
		go(58, 58, false, true)
		step(Vector2.DOWN)
		step(Vector2.DOWN)
		check(cell() == Vector2i(345, 270), "水道南口")
		pass_gate(332, 272, "V0B-26-50")
		if not errors:
			leave()
		pass_gate(345, 270, "27")
		if not errors:
			step(Vector2.UP)
			drain()
			go(10, 4, false, true)
			step(Vector2.UP)
			go(10, 0)
			step(Vector2.UP)
			check(cell() == Vector2i(343, 268), "水道北口")
	south()
	finish()


func south():
	if errors:
		return
	reboard(Vector2i(310, 214), Vector2i.LEFT)
	from_port("巴城")
	pass_gate(134, 204, "31")
	if not errors:
		leave()
	pass_gate(107, 200, "5D")
	if not errors:
		reload_here()
	pass_gate(30, -1, "00")
	pass_gate(110, 193, "P61-16")
	if not errors:
		leave()
	pass_gate(109, 196, "5D")
	pass_gate(35, 45, "00")
	pass_gate(110, 216, "P60-24")
	if not errors:
		var original: Image = host.map_library.images.image(host.maps[host.index].grid)
		for p in [Vector2i(1, 22), Vector2i(2, 22), Vector2i(3, 22), Vector2i(1, 23), Vector2i(1, 24)]:
			check(host.grid.get_pixelv(p) == original.get_pixelv(p) and host.tile_flag(p) == 9, "陈家村原村界 " + str(p))
		claim(4, 22, "385,927", "火焰盾")
		var gear = [field.s.armory, field.s.members].duplicate(true)
		host.facing[0] = Vector2.LEFT
		press()
		drain()
		check(gear == [field.s.armory, field.s.members], "旧记录不会重发火焰盾")
		step(Vector2.LEFT)
		check(code() == "00" and cell() == Vector2i(110, 216), "向西一步从原村界出村")
	pass_gate(91, 219, "4D")
	if not errors:
		claim(6, 3, "150,213", "火焰甲")
		leave()
	pass_gate(84, 201, "P60-20")
	if not errors:
		leave()
	pass_gate(81, 204, "53")
	pass_gate(3, 25, "P125-27")
	pass_gate(3, 8, "53")
	pass_gate(-1, 5, "00")
	pass_gate(68, 197, "2D")
	pass_gate(7, 8, "S45-22")
	if not errors:
		check(host.people.active.is_empty(), "蒋母已回家，西山民居不再加人")
		reload_here()
		leave()
		leave()
		pass_gate(77, 198, "53")


func claim(x: int, y: int, key: String, name: String):
	if not go(x, y):
		return
	var seen: bool = field.s.found.has(key)
	host.facing[0] = Vector2.LEFT
	host.gate_delay = 0.
	press()
	var line := drain()
	print("claim ", key, " ", where(), line, " prior=", seen)
	check(field.s.found.has(key) and (seen or name in line), "取得 " + name)
	reload_here()
