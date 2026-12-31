extends "res://tools/support/wu_journey.gd"
## 从樊城原编成所调将、菜单存档到原武器店买入。旧档和东征中途记录互不串用。


func swap_member(id: int, joining: bool):
	visit(42)
	select("编入队伍" if joining else "离开队伍")
	if page() != "members":
		check(false, "编成 " + str(id))
		return
	var idx: int = field.current.extra.ids.find(id)
	if idx < 0:
		check(false, "没有 " + str(id))
		return
	field.current.pos = idx
	press()
	drain()
	check((id in field.s.order) == joining, "transfer")
	if not errors:
		reload_here()


func check_old_roster():
	var s: Dictionary = field.s
	var previous: int = 11
	check(records.write(previous), "常规东征存档")
	# 已造完连弩的七人满队，军师在末位。诸葛亮原在预备队，读档应挪动一人且不动行装。
	s.flags.bo_done = true
	s.order = [18, 11, 70, 2, 3, 4, 123]
	s.reserve = [1, 8]
	s.advisor = 123
	var gear: Dictionary = s.members.duplicate(true)
	check(records.write(12) and records.restore(12), "旧档接续")
	check(field.s.order == [18, 11, 70, 2, 3, 123, 8] and field.s.reserve == [4, 1], "满员保留军师和队序")
	check(field.s.members == gear and field.s.advisor == 123, "自动换位不卸装、不卸任")
	reload_here(13)
	# 极早的测试档可能没有军师记录，按普通入队补回，反复读取也只有一位。
	s = field.s
	s.order.erase(8)
	s.members.erase("8")
	check(records.write(14) and records.restore(14), "缺军师的旧进度")
	check(field.s.order.count(8) == 1 and 8 not in field.s.reserve, "诸葛亮随队")
	reload_here(13)
	check(records.restore(previous), "恢复正常东征队伍")


func check_transfers():
	var s: Dictionary = field.s
	# 加入主线固定将、旧存档留守将和支线武将，核对离队后重读不会强制归队。
	for id in [5, 6, 7, 16, 17, 102]:
		if not s.members.has(str(id)):
			s.members[str(id)] = {"hp": field.army.maximum(id), "bag": [], "wear": []}
			s.reserve.append(id)
	for id in s.order + s.reserve:
		check(Army.Deployment.locked(s, id) == (id == 8), "伐吴固定武将 " + str(id))
		check(Army.Deployment.stationed(s, id) == (id == 1), "伐吴留守 " + str(id))
	visit(42)
	select("离开队伍")
	field.current.pos = field.current.extra.ids.find(8)
	press()
	check("不能离队" in drain() and 8 in field.s.order, "诸葛亮须随队")
	for id in [18, 11, 70, 123]:
		swap_member(id, false)
		if errors:
			return
	check(field.s.order == [8], "仅留诸葛亮")
	for id in [2, 3, 4, 5, 6, 7, 16, 17, 18, 102]:
		swap_member(id, true)
		if errors:
			return
		if id == 18:
			field.s.advisor = id
		swap_member(id, false)
		if errors:
			return
		if id == 18:
			check(field.s.advisor == 0, "姜维离队同时卸任军师")
	check(field.s.order == [8], "重新读档保留编成")
	swap_member(18, true)
	field.army.set_troops(8, 0)
	visit(42)
	select("离开队伍")
	field.current.pos = field.current.extra.ids.find(18)
	press()
	check("无法继续" in drain() and 18 in field.s.order, "保护最后一名健在武将")
	field.army.replenish(8)
	for id in [11, 70, 123]:
		swap_member(id, true)
		if errors:
			return
	# 复命后重游仍可调遣。后续店铺与渡口检查继续使用接诏时的测试档。
	var saved: Dictionary = field.s.flags.wu.duplicate(true)
	field.s.flags.wu.merge({"05": true, "06": true, "reported": true})
	swap_member(18, false)
	swap_member(18, true)
	check(wu.roaming, "重游仍可编成")
	field.s.flags.wu = saved
	reload_here()


func run():
	ready_game()
	for id in [5, 6, 8, 18]:
		check(Army.Deployment.locked(field.s, id), "接诏前的主线限制 " + str(id))
	start_east()
	check(not host.people.by_slot(42) and "孟津" in visit(479) and not ui.busy(), "洛阳大殿不另办编成")
	prepare_boat()
	from_port("樊城")
	enter(241, 230, "44")
	enter(15, 18, "S41-2")
	if errors:
		finish()
		return
	check_old_roster()
	check_transfers()
	if errors:
		finish()
		return
	var outgoing = 0
	for id in field.s.order:
		if not Army.Deployment.locked(field.s, id):
			outgoing = id
			break
	swap_member(outgoing, false)
	if not errors:
		swap_member(2, true)
	if not errors:
		reload_here(4)
		visit_luoyang()
		check(not host.people.by_slot(476), "编入后关羽不在殿内重复出现")
		check(records.restore(4), "回樊城编成所")
		swap_member(2, false)
	if not errors:
		swap_member(outgoing, true)
	press(KEY_X)
	select("保存")
	field.current.pos = 9
	press()
	field.close()
	check(records.exists(10), "save")
	# 普通行军的读取入口在伐吴中也可以用。确认后才丢弃未保存的变更。
	var gold: int = field.s.gold
	field.s.gold -= 1
	press(KEY_X)
	select("读取")
	check(page() == "slots" and field.current.title == "读取记录", "东征行军读取")
	field.current.pos = 9
	press()
	select("取消")
	check(page() == "slots" and field.s.gold == gold - 1, "取消不换档")
	press()
	select("确定")
	check(wu.active and field.s.gold == gold and not ui.busy(), "确认读回东征进度")
	check(records.restore(1) and not wu.active, "before")
	check(records.restore(10) and wu.active, "after")
	if not errors:
		visit_luoyang()
		check(host.people.by_slot(476) != null, "关羽回殿")
		shop_test()
	finish()


func visit_luoyang():
	leave()
	leave()
	reboard(Vector2i(241, 226), Vector2i.UP)
	return_to_luoyang()
	enter(23, 9, "9A")


func shop_test():
	leave()
	enter(13, 30, "V08-12-41")
	visit(43)
	if page() != "offers" or errors:
		check(false, "武器店")
		return
	var warrior = field.s.order[0]
	var item = field.current.extra.goods.find(75)
	var before = field.s.gold
	var former = field.army.gear(warrior)[3]
	field.current.pos = item
	press()
	check(page() == "members", "选将")
	press()
	check(page() == "confirm" and field.current.pos == 0, "默认装备")
	press()
	check(
		(
			field.s.gold == before - field.army.item(75).price
			and (not former or field.army.bag_index(warrior, former) >= 0)
		),
		"实扣金，旧盾随身"
	)
	check(field.army.gear(warrior)[3] == 75 and field.s.gold < before, "买雷神盾")
	field.close()
	reload_here()
	leave()
	enter(27, 30, "S41-10")
	visit(39)
	check(page() == "offers" and 88 in field.current.extra.goods, "洛阳药铺")
	field.close()
	leave()
	check(not host.people.by_slot(353), "洛阳不另设驿卒")
	visit(412)
	check(not ui.busy() and code() == "8C", "原居民不弹换驿")
	leave()
	enter(279, 108, "1B")
	leave()
	embark()
	from_port("宛城")
	enter(253, 86, "17")
	enter(19, 18, "R53-10")
	check(not host.people.by_slot(42), "宛城空房不额外添加编成官")
	leave()
	for row in [
		[5, 5, "R53-16", 43], [9, 18, "R53-14", 39], [19, 22, "R53-12", 36]
	]:
		enter(row[0], row[1], row[2])
		visit(row[3])
		check(page() == {43: "offers", 39: "offers", 36: "inn"}[row[3]], "宛城旧铺复业")
		if page() == "inn":
			field.inn.line = 0
		field.close()
		leave()
	leave()
	embark()
	from_port("青州")
	enter(353, 35, "18")
	enter(22, 8, "0D")
	visit(353)
	check(page() == "offers" and 81 in field.current.extra.goods, "青州白马")
	field.close()
