extends "res://tools/support/wu_journey.gd"
## 各渡口的往返、手动跨海、下船与水上读档，覆盖未接令和出征两种进度。


func run():
	ready_game()
	# 可以暂缓，通关档直接乘船再回洛阳。
	wu.from_slot()
	drain()
	select("否")
	drain()
	prepare_boat()
	verify_edges()
	verify_obstacle()
	verify_shore()
	# 确认键返回普通行军菜单；原先两个选目的地的入口都已移除。
	press()
	check(page() == "root" and ui.campaign.ferry.canal.riding, "船上确认不再选目的地")
	field.close()
	sail_to(wu.voyage.MAINLAND)
	step(Vector2.DOWN)
	check(host.island_view and cell() == wu.voyage.ISLAND, "由孟津实际划至跨海口")
	from_port("邪马台")
	embark()
	sail_to(wu.voyage.ISLAND)
	step(Vector2.DOWN)
	check(not host.island_view and cell() == wu.voyage.MAINLAND, "返回大陆")
	return_to_luoyang()
	enter(23, 9, "9A")
	visit(479)
	select("是")
	drain()
	check(wu.active and "孟津" in wu.objective(), "领令后提示登船")
	prepare_boat()
	check("夷陵" in wu.objective() and "江夏" in wu.objective(), "手动登船后提示去向")
	step(Vector2.DOWN)
	check(not ui.campaign.ferry.canal.riding and "夷陵" in wu.objective(), "靠岸后不再提示初次登船")
	step(Vector2.UP)
	drain()
	sail_to(Vector2i(304, 215))
	check(wu.voyage.patrol(), "柴桑正面航道")
	reload_here()
	check_drum_ship()
	if errors:
		finish()
		return
	wu.progress["02"] = true
	dock_at(wu.voyage.REED_PORT, Vector2i.RIGHT)
	check(wu.progress.has("ferried") and cell() == Vector2i(310, 214), "手动从芦苇渡绕过火船")
	reload_here()
	verify_edges()
	verify_shore()
	# 单独逐个核对内河和外海的合法岸格，不模拟港口之间有直通航线。
	for name in wu.voyage.HARBORS:
		var water: Vector2i = wu.voyage.HARBORS[name]
		place_world(water, name == "邪马台", true)
		reload_here()
		var landing := Vector2.ZERO
		for delta in STEPS:
			if wu.voyage.at_dock(water + delta, water):
				landing = Vector2(delta)
				break
		check(landing != Vector2.ZERO, "渡口岸格 " + name)
		step(landing)
		check(not ui.campaign.ferry.canal.riding and not ui.busy(), "靠岸 " + name)
		reload_here()
		step(-landing)
		drain()
		check(ui.campaign.ferry.canal.riding and cell() == wu.voyage.HARBORS[name], "原渡口方向键登船 " + name)
		step(landing)
		host.gate_delay = 0.
		host.facing[0] = -landing
		press()
		host.walk(Vector2.ZERO, 8. / 60., 1)
		drain()
		check(ui.campaign.ferry.canal.riding and cell() == wu.voyage.HARBORS[name], "渡口确认登船 " + name)
		if errors:
			finish()
			return
	place_world(Vector2i(48, 255), true, true)
	step(Vector2.UP)
	check("远海" in drain() and host.island_view and cell() == Vector2i(48, 255), "不能从海图任意边缘传送")
	finish()


func verify_obstacle():
	for x in range(270, 315):
		for y in range(70, 113):
			var water := Vector2i(x, y)
			if host.tile_flag(water) != 10:
				continue
			for d in STEPS:
				if host.tile_flag(water + d) <= 10:
					continue
				place_world(water, false, true)
				step(Vector2(d))
				check(not ui.busy() and cell() == water and ui.campaign.ferry.canal.riding, "沿山岸航行不弹窗")
				return
	check(false, "未找到水边障碍")


func verify_shore():
	# 洛阳孟津附近找普通水岸，模拟旧档留船，按键和走路都不应上下船。
	var canal = ui.campaign.ferry.canal
	var start := Vector2i(280, 90)
	for x in range(270, 291):
		for y in range(80, 101):
			var water := Vector2i(x, y)
			if host.tile_flag(water) != 10 or water in wu.voyage.HARBORS.values():
				continue
			for d in STEPS:
				var shore: Vector2i = water + d
				if host.tile_flag(shore) not in range(8) or ui.campaign.ferry.outward.has(shore):
					continue
				place_world(water, false, true)
				step(Vector2(d))
				check(not ui.busy() and canal.riding and cell() == water, "普通岸不弹窗、不下船")
				place_world(shore, false, false)
				canal.moored = wu.center(water)
				step(-Vector2(d))
				check(not canal.riding and cell() == shore, "旧泊位不能走上船")
				host.facing[0] = -Vector2(d)
				check(not wu.voyage.action() and host.dest == host.pos, "普通岸不能确认唤船")
				place_world(start, false, true)
				return
	check(false, "未找到普通水岸")


func verify_edges():
	var size: Vector2i = host.grid.get_size()
	var canal = ui.campaign.ferry.canal
	for v in STEPS:
		var water := size / 2
		if v.x:
			water.x = 0 if v.x < 0 else size.x - 1
		else:
			water.y = 0 if v.y < 0 else size.y - 1
		var d := Vector2(v)
		place_world(water - v, false, true)
		step(d)
		check(cell() == water and not ui.busy(), "能到达最外一格")
		var steps: int = field.s.steps
		var track: int = host.bgm.current_track
		step(d)
		check(ui.mode == ui.Mode.TALK and ui.pages.size() == 1, "越界只提示一页")
		check("远海" in drain() and canal.riding and cell() == water and host.pos == host.dest, "留在海界")
		step(d)
		check(not ui.busy() and cell() == water, "按住方向不重复弹窗")
		step(Vector2.ZERO)
		step(d)
		check("远海" in drain(), "松开再按重新提示")
		check(host.bgm.current_track == track and field.s.steps == steps, "受阻不切歌、不计步")
		step(-d)
		check(cell() == water - v and canal.riding and not ui.busy(), "掉头后继续航行")


func check_drum_ship():
	# 不去邪马台，未带书也能直接截西船。三艘船都由同一片江面逐格接近。
	check(records.write(8), "保存封江前位置")
	if not go(301, 215, true, true):
		return
	step(host.facing[0])
	check("鼓手" in drain() and page() == "confirm", "碰西船提示截鼓")
	select("否")
	drain()
	check(not wu.drum_raid and not ui.busy() and wu.voyage.patrol(), "拒绝后可自由改道")
	if not go(307, 215, true, true):
		return
	press()
	if begin_fight("04"):
		check(not field.fight.initiative_bonus and field.fight.round_no == 2, "东船照常突袭")
		finish_fight("04", false)
	check(records.restore(8), "重读封江前位置")
	if not go(301, 215, true, true):
		return
	step(host.facing[0])
	if begin_fight("04"):
		check(wu.drum_raid and field.fight.initiative_bonus and field.fight.round_no == 1, "方向键截鼓抢先")
		finish_fight("04", false)
	check(not wu.drum_raid, "战败后清除临时先手")
	check(records.restore(8), "回到水上")
	wu.progress.wind = true
	wu.progress.swell = true
	reload_here(9)
	step(Vector2.DOWN)
	if begin_fight("04"):
		check(not field.fight.initiative_bonus and field.fight.round_no == 2, "旧档正面仍会遭突袭")
		finish_fight("04")
	check(records.restore(8) and not wu.drum_raid and wu.voyage.patrol(), "重读原航线仍能绕行")
