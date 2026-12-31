extends "res://tools/support/wu_journey.gd"
## 三道闸、寻人、夺马截粮和截鼓船，检查军需、支援部队和地方商人。


func run():
	ready_game()
	start_east()
	prepare_boat()
	dock_at(Vector2i(126, 168), Vector2i.LEFT)
	pass_town(102, 121, "57")
	pass_town(71, 123, "4A")
	if errors:
		finish()
		return
	enter(55, 161, "4E")
	enter(25, 37, "S45-12")
	check("黑龙枪" in visit(218), "成都铁匠")
	leave()
	leave()
	pass_town(71, 123, "4A")
	pass_town(102, 121, "57")
	if errors:
		finish()
		return
	enter(119, 161, "4B")
	enter(17, 20, "14")
	check("落日" in visit(218), "涪水口诀")
	leave()
	leave()
	go(137, 125)
	press()
	drain()
	check(code() == "54", "重返景帝陵")
	if errors:
		finish()
		return
	reload_here()
	step(Vector2.RIGHT)
	step(Vector2.LEFT)
	check(code() == "00" and cell() == Vector2i(137, 125), "景帝陵回程")
	enter(102, 121, "57")
	visit(373)
	select("东闸")
	select("西闸")
	drain()
	check(not wu.progress.has("shipment"), "错序未开闸")
	visit(373)
	select("西闸")
	select("东闸")
	check("中闸" in drain() and wu.progress.has("shipment"), "西东中")
	reload_here()
	check(wu.progress.has("plans"), "开闸直接取得图纸")
	wu.progress.erase("plans")
	check("图纸" in visit(373) and wu.progress.has("plans"), "旧档也可向守闸人取回")
	wu.progress.erase("plans")
	check("图纸" in inspect(28, 19) and wu.progress.has("plans"), "旧档仍能在石壁取图")
	leave()
	shu_to_hanzhong()
	if errors:
		finish()
		return
	enter(119, 82, "4C")
	enter(6, 8, "94")
	verify_spear()
	check("黑龙枪" in visit(353) and wu.progress.has("spear") and ui.campaign.roster.carries(64), "汉中领枪")
	check("找到" not in visit(353), "领取后不再发枪")
	reload_here()
	leave()
	check(not host.people.by_slot(353), "汉中无额外驿卒")
	leave()
	hanzhong_to_boat()
	if errors:
		finish()
		return
	# 从同一份普通记录实走两种次序，先找到母亲不用折返两城。
	reload_here(4)
	from_port("江夏")
	enter(233, 140, "3C")
	enter(37, 9, "14")
	check(not wu.progress.has("lost_child") and "燕子" in visit(wu.quests.MOTHER), "先遇到绣娘")
	check(wu.progress.has("found_mother"), "未问孩子亦可推进")
	leave()
	leave()
	reboard(Vector2i(245, 209), Vector2i.DOWN)
	from_port("襄阳")
	enter(203, 168, "39")
	check(host.people.by_slot(wu.quests.MOTHER) != null, "母亲已回襄阳")
	_check_gift(225, "reunion", "娘回来了")
	check(records.restore(4) and not wu.progress.has("found_mother"), "切回原路")
	from_port("襄阳")
	enter(203, 168, "39")
	check("燕子" in visit(225), "襄阳孩子")
	leave()
	reboard(Vector2i(163, 180), Vector2i.DOWN)
	from_port("江夏")
	enter(252, 167, "23")
	check("新野" in visit(145), "江夏织户")
	leave()
	enter(233, 140, "3C")
	enter(37, 9, "14")
	check("燕子" in visit(wu.quests.MOTHER), "新野找人")
	leave()
	leave()
	reboard(Vector2i(245, 209), Vector2i.DOWN)
	from_port("襄阳")
	enter(203, 168, "39")
	check("燕子" in visit(wu.quests.MOTHER), "绣娘到襄阳")
	_check_gift(225, "reunion", "娘回来了")
	check(wu.progress.has("reunion"), "母子团聚")
	reload_here()
	check("织布" in visit(225), "团聚后再见小童")
	leave()
	reboard(Vector2i(163, 180), Vector2i.DOWN)
	intercept()
	finish()


func verify_spear():
	var army = field.army
	var original: Dictionary = field.s.duplicate(true)
	for case in ["辎重", "保管所", "随身", "穿戴", "待机", "暂离", "主线宝箱"]:
		var s: Dictionary = field.s
		match case:
			"辎重":
				army.stash(64)
			"保管所":
				s.store.append([64, 1, false])
			"随身":
				army.bag(11).append([64, 1, false])
			"穿戴":
				army.loadout(11)[0] = [64, 1, true]
			"待机":
				army.bag(3).append([64, 1, false])
			"暂离":
				s.flags.left_gear = {"31": [[64, 1, true]]}
			"主线宝箱":
				s.found["487,713"] = true
		var owned := [s.members, s.store, s.armory, s.found, s.flags.get("left_gear", {})].duplicate(true)
		check("图纸收到了" in visit(353) and wu.progress.has("spear"), case + "交图结案")
		check(
			[s.members, s.store, s.armory, s.found, s.flags.get("left_gear", {})] == owned, case + "不重复送枪"
		)
		army.state = original.duplicate(true)


func _check_gift(id: int, key: String, normal: String):
	var item: int = wu.quests.GIFTS[key]
	var title: String = field.army.item(item).name
	var due: bool = wu.quests.can_claim(key)
	var s = field.s
	var before := [s.members, s.armory, s.store, s.found].duplicate(true)
	var line := visit(id)
	if due:
		check(title in line and ui.campaign.roster.carries(item) and s.found.has("wu_" + key), title + "补领")
	else:
		check(
			normal in line and title not in line and before == [s.members, s.armory, s.store, s.found],
			title + "已有时不发"
		)
	reload_here()
	check(title not in visit(id) and not wu.quests.can_claim(key), title + "读档后不再送")


func intercept():
	dock_at(Vector2i(126, 168), Vector2i.LEFT)
	shu_to_hanzhong()
	pass_town(193, 123, "8E")
	if errors:
		return
	enter(213, 106, "8F")
	check("丁奉" in visit(435), "假渡书")
	enter(5, 5, "6D")
	visit(354)
	encounter("CC")
	if errors:
		return
	reload_here()
	leave()
	leave()
	enter(193, 123, "8E")
	enter(25, 22, "R47-4")
	_check_gift(375, "horse", "驿马回来了")
	check(wu.quests.hint("8E").is_empty(), "不再提示领马")
	leave()
	leave()
	hanzhong_to_boat()
	if errors:
		return
	from_port("武陵")
	enter(268, 287, "9B")
	check("粮船" in visit(488), "锦帆")
	check("东北" in wu.quests.hint("47") and "武陵村" in wu.quests.hint("47"), "武陵城东北访锦帆")
	visit(wu.quests.GAN_NING)
	encounter("WL")
	if errors:
		return
	leave()
	enter(217, 288, "45")
	enter(23, 22, "R47-10")
	_check_gift(218, "bow", "粮船靠岸")
	check(wu.quests.hint("45").is_empty(), "不再提示领弓")
	leave()
	leave()
	reboard(Vector2i(261, 301), Vector2i.DOWN)
	from_port("邪马台")
	reload_here(4)
	enter(73, 298, "36")
	go(144, 13)
	var flags: Dictionary = wu.progress.duplicate(true)
	check("鼓船" in visit(9) and not ui.busy() and wu.progress == flags, "山顶只告知号令船位置")
	check(records.restore(4), "恢复邪马台渡口")
	enter(58, 325, "28")
	check("西边" in visit(165) and wu.progress == flags, "渔人提示最西侧的鼓船")
	enter(25, 33, "29")
	visit(44)
	check(page() == "offers" and 81 in field.current.extra.goods, "邪马台商人")
	field.close()
	leave()
	leave()
	check(host.island_view, "出村仍在邪马台")
	enter(73, 298, "36")

	go(144, 13)
	check(host.island_view and cell() == Vector2i(76, 298), "圣山东口")
	check("鼓船" in visit(9) and not ui.busy(), "山顶不再发放先手")
	reload_here()
	go(76, 298)
	go(17, 15)
	embark()
	sail_to(wu.voyage.ISLAND)
	step(Vector2.DOWN)
	go(301, 215, true, true)
	press()
	if begin_fight("04"):
		check(field.fight.initiative_bonus and field.fight.round_no == 1, "确认键截鼓船抢先手")
		finish_fight("04")
	check(not wu.drum_raid and not wu.voyage.patrol(), "战后封锁解除")
	go(304, 217, false, true)
	step(Vector2.DOWN)
	go(311, 228)
	if begin_fight("05"):
		check(not deployed("gan"), "甘宁不能回援")
		finish_fight("05")
	embark()
	from_port("南郡")
	enter(247, 247, "42")
	visit(269)
	if begin_fight("02"):
		check(
			not deployed("ding") and not host.people.active.any(func(a): return a.data.name == "丁奉"),
			"丁奉不能回援"
		)
		finish_fight("02")
	check("平安" in visit(270), "先破柴桑的南郡对白")
	reload_here()
