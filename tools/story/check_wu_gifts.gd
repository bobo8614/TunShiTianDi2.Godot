extends "res://tools/support/wu_journey.gd"
## 用普通记录验证补领、原出处、已发奖励与只完成剧情的旧记录。只修改测试档副本。

const LOOT := {"bow": 71, "horse": 80, "reunion": 90}
const OWNERS := {"horse": 375, "bow": 218, "reunion": 225}
const PLACES := {"horse": "8E", "bow": "45", "reunion": "39"}
const HINTS := {"horse": "茶商", "bow": "弓匠", "reunion": "孩子"}


func run():
	ready_game()
	# 还没领过三件宝物的普通洛阳通关档，含无赤兔马旧标记的情况。
	for k in LOOT.values():
		for items in ui.campaign.roster.item_lists(k) + field.s.flags.get("left_gear", {}).values():
			for row in items.duplicate():
				if row[0] == k:
					items.erase(row)
		field.s.flags.erase(Army.GIFT_FLAGS[k])
		for spot in field.s.found.keys():
			if field.army.db.chests.get(spot, field.army.db.hidden.get(spot)) == k:
				field.s.found.erase(spot)
	reload_here(3)
	check(not field.army.received_before(80), "通关档不能在读入时提前领马")
	start_east()
	var s = field.s
	s.flags.wu.merge({"CC": true, "WL": true, "found_mother": true, "lost_child": true})
	prepare_boat()
	dock_at(Vector2i(126, 168), Vector2i.LEFT)
	shu_to_hanzhong()
	if errors:
		finish()
		return
	enter(193, 123, "8E")
	enter(25, 22, "R47-4")
	verify("horse")
	leave()
	leave()
	hanzhong_to_boat()
	if errors:
		finish()
		return
	from_port("武陵")
	enter(217, 288, "45")
	enter(23, 22, "R47-10")
	verify("bow")
	leave()
	leave()
	reboard(Vector2i(261, 301), Vector2i.DOWN)
	from_port("襄阳")
	enter(203, 168, "39")
	verify("reunion")
	# 领完后换回通关前保存的那份状态，不应通过共享偏好或图鉴相互影响。
	check(records.restore(3) and not wu.active, "切回领命前的记录")
	for item in LOOT.values():
		check(not field.army.received_before(item), "跨档互不影响 " + str(item))
	finish()


func verify(key: String):
	var k: int = LOOT[key]
	var npc: int = OWNERS[key]
	var label: String = field.army.item(k).name
	var original: Dictionary = field.s.duplicate(true)
	check(not ui.campaign.roster.carries(k) and wu.quests.can_claim(key), label + "未领")
	var tests := ["同行背包", "待机背包", "辎重", "保管所", "暂离", "曾掉落", "脚下", "旧支线"]
	if k == 90:
		tests.append_array(["417,1748", "359,506", "21,1419"])
	else:
		tests.append_array(["穿戴", "曾领"])
	for case in tests:
		field.army.state = original.duplicate(true)
		var state: Dictionary = field.s
		match case:
			"同行背包":
				field.army.bag(11).append([k, 1, false])
			"待机背包":
				field.army.bag(3).append([k, 1, false])
			"辎重":
				field.army.stash(k)
			"保管所":
				state.store.append([k, 1, false])
			"暂离":
				state.flags.left_gear = {"31": [[k, 1, false]]}
			"脚下":
				state.dropped = [field.search_key(host.pos), k]
			"穿戴":
				if k == 71:
					field.army.member(70).wear = [[k, 1, true]]
				else:
					field.army.member(2).wear = [field.army.wear_row(k, Army.TREASURE)]
			"曾掉落":
				field.army.receive_item(k)
				take_one(k)
				check(not ui.campaign.roster.carries(k), "已消耗 " + label)
			"曾领":
				if k == 80:
					state.flags.red_hare_received = true
				else:
					wu.progress.bow = true
			"旧支线":
				state.found["wu_" + key] = true
			_:
				state.found[case] = true
		var at := [state.members, state.armory, state.store, state.found, state.gold].duplicate(true)
		check(not wu.quests.can_claim(key), label + " " + case)
		check(label not in visit(npc), label + " 已有时的对白 " + case)
		check(
			[state.members, state.armory, state.store, state.found, state.gold] == at,
			label + " 不重复派发 " + case
		)
		check(HINTS[key] not in wu.quests.hint(PLACES[key]), label + " 不再提示 " + case)
	field.army.state = original.duplicate(true)
	if key == "reunion":
		# 只完成团聚没有发放道具的版本仍允许补一次，队首满包时应进辎重。
		wu.progress.reunion = true
		var lead: int = field.s.order[0]
		while field.army.used_slots(lead) < Army.LIMIT:
			field.army.bag(lead).append([84, 9, false])
	reload_here(4)
	check(HINTS[key] in wu.quests.hint(PLACES[key]), label + " 提示")
	check(label in visit(npc), label + " 补领")
	check(field.s.found.has("wu_" + key) and wu.progress.has(key), label + " 登记")
	check(ui.campaign.roster.carries(k), label + " 实际拿到")
	if k == 90:
		check(field.s.armory.has([90, 1, false]), "背包满时石头进入辎重")
	take_one(k)
	check(not ui.campaign.roster.carries(k), label + " 一次只发一件")
	reload_here(5)
	check(label not in visit(npc) and not ui.campaign.roster.carries(k), label + " 已经用掉，不能再领")
	check(records.restore(4) and wu.quests.can_claim(key), label + " 未领记录仍可领取")
	check(label in visit(npc) and not wu.quests.can_claim(key), label + " 同一分支存读档")
	print("GIFT ", label, " checks=", tests.size(), " + empty, previous, spent, reload")


func take_one(k: int):
	for stock in ui.campaign.roster.item_lists(k):
		for i in stock.size():
			if stock[i][0] == k:
				field.army.take(stock, i)
				return
	check(false, "物品不存在 " + str(k))
