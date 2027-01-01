extends "res://tools/support/wu_journey.gd"
## 夷陵南街明火、战败重来、南郡借船和预点烽火。用实际战斗流程验证整轮火伤与撤退。


func run():
	ready_game()
	start_east()
	prepare_boat()
	sail_to(wu.voyage.HARBORS["夷陵"])
	var ferry = ui.campaign.ferry
	var berth: Vector2i = ferry.tile(ferry.db.berths[8])
	var shore: Vector2i = ferry.tile(ferry.db.shore[8])
	var river := Vector2i(198, 257)
	var original: Image = host.map_library.images.image(host.maps[host.index].grid)
	check(host.grid.get_pixelv(river) == original.get_pixelv(river) and host.tile_flag(river) == 10, "夷陵保留原水面")
	check(cell() == berth and ferry.canal.riding, "停在襄阳对岸的原渡口")
	reload_here()
	step(Vector2.DOWN)
	check(cell() == shore and not ferry.canal.riding, "踏上夷陵北面的原渡口")
	step(Vector2.UP)
	drain()
	check(cell() == berth and ferry.canal.riding, "原渡口重新登船")
	step(Vector2.DOWN)
	reload_here(3)
	# 城东是内湖，不能从陆逊身旁下水。原渡口在北面。
	check(not wu.voyage.at_dock(Stage.YILING_BANK, Stage.YILING_BANK + Vector2i.RIGHT), "城东湖边不是渡口")
	# 从战前旧档分出硬打、当面求雨和借船三条路线。
	while ui.campaign.roster.remove_item(Army.Items.RAIN_BOOK):
		pass
	check(records.write(3), "无天书的起点")
	check_rain_at_bank()
	if errors:
		finish()
		return
	check(records.restore(3), "未携天书仍可直接追击")
	# 从三面接近陆逊，守城武将不占据真正的城门。
	for d in [Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		var near_lu: Vector2i = Stage.YILING_BANK + d
		if not go(near_lu.x, near_lu.y):
			finish()
			return
		step(-Vector2(d))
		check("东南" in drain() and page() == "confirm", "陆逊邀战")
		select("否")
		drain()
		check(not ui.busy() and cell() == near_lu, "拒绝追击后自由走动")
	go(197, 259, true)
	press()
	if begin_fight("01"):
		var b = field.fight
		check(b.field_fire and b.fire_round == 1 and b.round_no == 2, "追击后进入真实火场")
		check(b.fire_slot > 0 and b.live(0).any(func(u): return u.hp < u.max_hp), "第一回合已结算火攻")
		finish_fight("01", false)
		check(code() == "5B" and not wu.progress.has("01") and not field.army.active().is_empty(), "战败复归夷陵")
		reload_here()
		refill()
		leave()
		leave()
		go(197, 259, true)
		press()
		encounter("01")
		check(code() == "41" and not host.people.by_slot(266), "重战后进城")
		reload_here()
	if errors:
		finish()
		return
	check(records.restore(3), "重选路线")
	enter(189, 262, "41")
	enter(3, 18, "S45-12")
	check("暗渠" in visit(262) and wu.progress.water == Stage.Water.CHANNEL, "暗渠")
	reload_here()
	check(records.restore(3) and wu.progress.water == Stage.Water.NONE, "未问水工也能先借船")
	enter(247, 247, "42")
	enter(27, 22, "S45-12")
	check("水船" in visit(273) and wu.progress.water == Stage.Water.BOATS, "借水船")
	leave()
	enter(5, 7, "S45-12")
	check("袖口" in visit(270), "黑线")
	leave()
	check("先出手" in visit(273), "提前点烽火")
	visit(269)
	if begin_fight("02"):
		var before := where()
		field.combat_command(5)
		for tick in 200:
			if not field.combat:
				break
			ui.advance(.2)
		check(
			not field.combat and not ui.busy() and wu.wave.is_empty() and not wu.progress.has("02"),
			"有先手机会可撤退 " + before
		)
		var merchant = host.people.by_slot(269)
		check(merchant and merchant.data.name == "白衣客" and not host.people.by_slot(271), "退回街上恢复伪装")
		if errors:
			finish()
			return
		reload_here()
		visit(269)
		encounter("02")
	reload_here()
	leave()
	enter(189, 262, "41")
	enter(23, 24, "14")
	visit(265)
	select("否")
	drain()
	check(wu.progress.water == Stage.Water.BOATS, "暂缓开闸")
	visit(265)
	select("是")
	check("开闸" in drain() and wu.progress.water == Stage.Water.FLOODED, "引水浸柴")
	reload_here()
	leave()
	leave()
	go(197, 259, true)
	press()
	if begin_fight("01"):
		check(
			(
				field.fight.round_no == 1
				and not field.fight.field_fire
				and field.fight.fire_round == 0
				and not field.fight.round_fire()
			),
			"无火场无火伤"
		)
		finish_fight("01")
	check("放了水" in visit(262), "水工救火的结果")
	reload_here()
	finish()


func check_rain_at_bank():
	var roster = ui.campaign.roster
	check("夷陵" in field.paint.item_hint(Army.Items.RAIN_BOOK), "天书提示夷陵求雨")
	# 硬打赤壁的通关档仍会带着秘法书，不能假定读档后它一定消失。
	var had_secret: bool = roster.carries(Army.Items.SECRET_BOOK)
	if not had_secret:
		field.army.bag(8).append([Army.Items.SECRET_BOOK, 1, false])
	go(197, 259, true)
	press()
	var text := drain()
	check("南郡" in text and "六甲天书" not in text and page() == "confirm", "秘法书不能求雨")
	select("否")
	drain()
	check(records.restore(3), "恢复未借船记录")
	field.army.stash(Army.Items.RAIN_BOOK)
	check(roster.carries(Army.Items.SECRET_BOOK) == had_secret, "保留赤壁战后的秘法书状态")
	check(roster.carries(Army.Items.RAIN_BOOK) and field.army.bag_index(8, Army.Items.RAIN_BOOK) < 0, "天书在辎重")
	go(197, 259, true)
	press()
	check("六甲天书" in drain() and page() == "confirm", "见陆逊直接求雨")
	select("否")
	drain()
	check(not ui.busy() and wu.progress.water == Stage.Water.NONE, "暂不追击不提前破火")
	reload_here(6)
	press()
	if begin_fight("01"):
		check(wu.progress.water == Stage.Water.FLOODED, "直接求雨成功")
		check(field.fight.round_no == 1 and not field.fight.field_fire and not field.fight.round_fire(), "无偷袭无火攻")
		check(roster.carries(Army.Items.RAIN_BOOK), "求雨保留天书")
		finish_fight("01")
