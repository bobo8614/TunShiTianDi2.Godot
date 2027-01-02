extends "res://game/wu/wu_stages.gd".Part
## 平魏以后保留原有居民和柜台。只为实际服务和任务补缺，不再给空村、民居、大殿统一派人。
# 早期主公和随从已离开。清理旧剧情人物，给递信和大殿事件让位。
const FORMER_HALLS := ["0D", "16", "21", "50", "5B", "5C", "86", "92", "93", "94", "95", "96", "97", "98", "99", "9E"]
# 宛城的客栈和商铺恢复原柜台。编成只走原版有店员的编成所。
const SERVICES := {
	"R53-12": [36, Vector2i(10, 3)],
	"R53-14": [39, Vector2i(6, 5)],
	"R53-16": [43, Vector2i(8, 5)]
}
# 以城镇入口和屋内原有居民槽定位，避免同图其他人家也开店。
const ITEM_SELLERS := {"18/22/8": 353, "26/35/4": 171, "28/25/33": 44}
# 仅在东征中开放的民居。能复用原屋站位时，最后一项指定原人物槽。
const QUEST_HOMES := {
	"02/25/16": ["刻印匠", 133],
	"45/23/22": ["弓匠", 207],
	"4E/25/37": ["铁匠", -1],
	"4B/17/20": ["水工", -1]
}


func populate(code: String):
	cast.prepare()
	var key: String = wu.town.room_key()
	if code in FORMER_HALLS or (code == "3A" and not wu.active):
		host.people.clear_residents()
	if key in cast.households and host.people.active.is_empty():
		var tenant: Array = cast.households[key]
		var slot: int = tenant[0]
		var at: Vector2i = Vector2i(8, 5) if key == "28/25/33" else wu.town.original_cell(slot)
		_place(slot, at, tenant[1])
	elif key == "18/22/8":
		_place(353, wu.town.original_cell(58), "守城军士｜出门前，\n要添些随身的药吗？")
	elif wu.active:
		if key == "10/16/8" and not wu.progress.has("06"):
			wu.town.person(353, wu.town.original_cell(89), "书佐")
		elif key == "4C/6/8":
			_place(353, wu.town.original_cell(463), "督运官｜栈道刚修过，\n运粮的车好走多了。")
		elif _needs_host(key) and host.people.active.is_empty():
			var job: Array = QUEST_HOMES[key]
			var at := Vector2i(6, 4) if code == "14" else Vector2i(8, 5)
			if job[1] >= 0:
				at = wu.town.original_cell(job[1])
			wu.town.person(218, at, job[0])
	if code == "4D" and host.people.by_slot(346):
		# 建宁两屋间只容一人。初次入城不让闲逛的居民堵在石灯正前方。
		wu.town.remove(346)
		host.people.spawn(host, 346, wu.center(Vector2i(5, 7)))
	if code == "8E":
		# 出示渡航书的旧角色已退场。
		wu.town.remove(431)
	if code == "10":
		# 城门原有两名拦路侍卫，战后让出通道，不再移到街上重复站岗。
		wu.town.remove(64)
		wu.town.remove(65)
	if code == "9A":
		attendants()
	if code in ["00", "01"]:
		wu.voyage.restore_mooring()
		if not ui.field.s.flags.get("overseas", false):
			wu.town.remove(9)
		elif not host.people.by_slot(9):
			wu.town.person(9, Vector2i(76, 287), "卑弥呼")
		return
	if code in SERVICES:
		var service: Array = SERVICES[code]
		if not host.people.by_slot(service[0]):
			host.people.spawn(host, service[0], wu.center(service[1]), {"wander": false})


func _needs_host(key: String) -> bool:
	match key:
		"02/25/16":
			return not wu.progress.has("copy") and not wu.progress.has("06")
		"45/23/22":
			return not wu.progress.has("06") or wu.progress.has("WL")
		"4E/25/37", "4B/17/20":
			return not wu.progress.has("shipment")
	return false


func attendants():
	for slot in [476, 477, 478]:
		if slot - 474 in ui.field.s.order:
			wu.town.remove(slot)
		elif not host.people.by_slot(slot):
			var at: Vector2 = host.people.home_point(host.people.cast[slot])
			if at != host.pos and not host.people.occupied(at):
				host.people.spawn(host, slot, at, {"wander": false})


func _place(id: int, at: Vector2i, words: String):
	var who := words.get_slice("｜", 0)
	var actor = wu.town.person(id, at, who)
	actor.data.postwar = words


func talk(id: int) -> bool:
	var code: String = ui.campaign.code
	var actor = host.people.by_slot(id)
	if not actor:
		return false
	if code in ["00", "01"] and id == 9 and host.island_view:
		if wu.voyage.blockade():
			wu.quote("卑弥呼｜黄盖的船要听鼓声才动。你若先截住西边的鼓船，他拿什么号令全军？")
		else:
			wu.quote("卑弥呼｜江上不再有战鼓，\n渔船又能出海了。")
		return true
	if code == "10" and id in [66, 67] and 2 in ui.field.s.order:
		wu.quote("军士｜原来这就是关将军，\n今日总算见到了！" if id == 66 else "老人｜我年轻时听过白马坡的故事。没想到还能见到关公。")
		return true
	if code == "1C" and id == 112 and ui.field.s.found.has("247,561"):
		wu.quote("居民｜那枚兵符，\n我亲眼看见陈矫藏在座前的。")
		return true
	if code == "4A" and id == 324 and ui.field.s.members.has("15"):
		wu.quote("居民｜先生明明好端端地\n在这儿。落凤坡那些传闻，\n真叫人糊涂。")
		return true
	if ITEM_SELLERS.get(wu.town.room_key(), -1) == id:
		if actor.data.has("postwar"):
			wu.quote(actor.data.postwar, _service.bind(39))
			return true
		return _service(39)
	if actor.data.has("postwar"):
		wu.quote(actor.data.postwar)
		return true
	if code in SERVICES:
		return _service(id)
	# 通用柜台、原有礼物和可招募人物优先。各地只替换战后仍指向旧任务的复谈。
	if wu.roaming and not actor.data.counter:
		var memory: String = wu.Peace.STREET.get(code, {}).get(id, "")
		if memory:
			if "｜" in memory:
				wu.quote(memory)
			else:
				ui.talking = -1
				ui.open_pages(memory)
			return true
	var line: String = cast.postwar.get(code, {}).get(str(id), "")
	if line.is_empty():
		return false
	# 旧通关档仍会选到洛阳大团圆的临时台词。这里只在平魏后的居民表内接续新军情。
	if code == "8C" and id == 415 and wu.progress.has("06"):
		line = "我家三代替人写关牒。本以为要改行了，谁知托我写家书的人，竟排到了街口！"
	elif code == "8C" and id == 413 and wu.progress.has("06"):
		line = "今日孟津靠了两条江东来的船。一船茶，一船回乡的老兵。"
	elif code == "39" and id == 227 and wu.progress.has("reunion"):
		line = "今日又抹去了两个名字。你瞧，那孩子还踮着脚，把他娘的名字也抹掉啦。"
	elif code == "4B" and id in [329, 331] and wu.progress.has("shipment"):
		line = "三道闸都开了。我还头一回见这么大的船过河坝！" if id == 329 else "南街那小子开闸有本事，我家这屋顶，却还得等他回来补。"
	elif code == "4C" and id == 339 and wu.progress.has("shipment"):
		line = "涪水来的那批军械，早已点交给督运官了。"
	elif code == "02" and id == 20 and wu.progress.has("06"):
		line = "青州来的老卒找着他哥哥了。俩老头一见面，抱在一块儿哭。"
	elif code == "10" and id == 70 and (not wu.active or wu.progress.has("06")):
		line = "当年魏军留下的关牒、文书，早送去洛阳了。现在进城只管走。"
	ui.talking = -1
	ui.open_pages(line)
	return true


func _service(id: int) -> bool:
	if id not in [36, 39, 43]:
		return false
	ui.talking = -1
	host.people.finish()
	ui.field.service(host.people.cast[id])
	return true
