extends "res://tools/support/wu_journey.gd"
## 井沿军令可在断发前后交给斥候。未送军令时另走夹石救车，复测战前和战后存读档。


func run():
	ready_game()
	start_east()
	prepare_boat()
	sail_to(Vector2i(304, 215))
	go(309, 214, false, true)
	step(Vector2.RIGHT)
	check(not wu.progress.has("04"), "自行绕开水战")
	enter(360, 222, "26")
	enter(35, 4, "V2B-12-45")
	visit(171)
	check(page() == "offers" and field.current.extra.goods == field.army.db.shops[33], "柴桑东村屋内沿用本地货单")
	field.close()
	leave()
	reload_here(3)
	for path in ["先送", "后送", "不送"]:
		check(records.restore(3), "独立分支 " + path)
		var warn: bool = path != "不送"
		if path == "后送":
			check("井" in visit(156), "车夫的线索")
		check("截粮" in inspect(29, 5) and wu.progress.intel == Stage.Intel.ORDER, "可直接查井取得军令")
		check("空" in inspect(29, 5), "不可重复取军令")
		if path == "先送":
			dispatch()
		check("断发" in visit(157), "周鲂断发")
		check(host.people.by_slot(157).cell == wu.center(Vector2i(40, 7)), "转至青瓦屋")
		if path == "后送":
			dispatch()
		reload_here()
		visit(157)
		encounter("ST")
		reload_here()
		if errors:
			finish()
			return
		if not warn:
			check(not Stage.convoy(wu.progress) and "堵住" in visit(156), "夹石拦车")
			visit(176)
			encounter("JS")
			reload_here()
		else:
			check(not host.people.by_slot(176), "斥候劝退援军")
		check(Stage.convoy(wu.progress) and "三百辆" in visit(156), "救回粮队")
		leave()
		go(311, 228)
		if begin_fight("05"):
			check(field.fight.sides[1].size() == 4 and not deployed("ci"), "太史慈撤防")
			finish_fight("05")
		enter(311, 228, "37")
		check("粮车到了" in visit(210), "送米入市")
		enter(22, 8, "3A")
		visit(231)
		if begin_fight("06"):
			check(field.fight.sides[1].size() == 5 and not deployed("lu") and deployed("ci"), "陆逊去西市，太史慈回殿接防")
			finish_fight("06")
	finish()


func dispatch():
	visit(158)
	select("否")
	drain()
	check(not Stage.warned(wu.progress), "暂存军令")
	visit(158)
	select("是")
	drain()
	check(Stage.warned(wu.progress) and not host.people.by_slot(158), "斥候带走军令")
	reload_here()
