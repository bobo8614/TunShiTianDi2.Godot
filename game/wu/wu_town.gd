extends "res://game/wu/wu_stages.gd".Part
## 分屏按城名和实际入口区分。共用的民居只在相应的门内换人，柜台沿用原城。
const Stage = preload("res://game/wu/wu_stages.gd")
const Exit = preload("res://game/world/story_exit.gd")
const Water = Stage.Water
const Items = preload("res://game/battle/combat_items.gd")
const LU_XUN := 266
const POND := Vector2i(30, 29)
const AMBUSH_EXITS := {
	"02": [[271, Vector2i(16, 0), "U"], [269, Vector2i(17, 0), "U"], [272, Vector2i(17, 0), "U"]],
	"ST": [[157, Vector2i(47, 7), "R"], [272, Vector2i(47, 7), "R"], [271, Vector2i(47, 7), "R"]],
}
const STREETS := {"41": "01", "42": "02", "38": "03", "37": "05", "3A": "06"}
const HOMES := {
	"41/3/18": [262, "老水工", "canal"],
	"41/23/24": [265, "守渠人", "sluice"],
	"42/27/22": [273, "船匠", "boats"],
	"42/5/7": [270, "渔妇", "watch"]
}
var visited := {}
var rain
var wet_time := 0.


# 当前地图中原有的 FC 人物格。由原表计算，避免另造站位。
func original_cell(slot: int) -> Vector2i:
	return Vector2i(host.people.home_point(host.people.cast[slot]) / 16.)


func room_key() -> String:
	if host.history.is_empty():
		return ""
	var entrance: Array = host.history.back()
	var cell := Vector2i(entrance[1] / 16.)
	return "%s/%d/%d" % [host.maps[entrance[0]].code, cell.x, cell.y]


func hint(code: String) -> String:
	if code == "41" and not progress.has("01") and not progress.has("06"):
		if can_pray():
			return "城东见陆逊，孔明可求雨"
		if progress.water == Water.FLOODED:
			return "城东湖边会陆逊"
		return "东南民居开渠" if progress.water == Water.BOATS else "南郡借船或城东迎敌"
	if code == "42" and not progress.has("02") and not progress.has("06"):
		if progress.water == Water.CHANNEL:
			return "东南民居借船"
		return "向烽卒报信" if progress.has("watch") and not progress.has("alarm") else "查白衣客"
	if code == "42" and progress.has("inquest") and not progress.has("06"):
		if not progress.has("01"):
			return "夷陵查渡牌"
		if not progress.has("verified"):
			return "江夏查簿或徐州寻印"
	if code == "26" and not Stage.convoy(progress) and not progress.has("06"):
		return wu.shiting.hint()
	if code == "37":
		if not progress.has("06"):
			return "过北桥入行宫" if Stage.convoy(progress) else "北桥入殿或东村护粮"
		if wu.between:
			return "池东寻于吉"
		if not progress.has("07B"):
			return "西市找补网人" if progress.clues else "问送水人或掌灯人"
	if code == "3A" and not progress.has("06"):
		return "与孙权当面对证" if Stage.can_testify(progress) else "入殿劝孙权归汉"
	return ""


func populate(code: String):
	cast.prepare()
	visited.clear()
	if code in ["00", "01"]:
		remove(LU_XUN)
		if (
			not progress.has("01")
			and not progress.has("06")
			and not ui.field.s.flags.get("overseas", false)
		):
			person(LU_XUN, Stage.YILING_BANK, "陆逊").face = Vector2.LEFT
		return
	var key := room_key()
	if key in HOMES:
		var task: Array = HOMES[key]
		if host.people.active.is_empty():
			person(task[0], Vector2i(6, 4) if code == "14" else Vector2i(8, 5), task[1])
		return
	if code == "26":
		wu.shiting.populate()
		return
	if code in STREETS:
		var event: String = STREETS[code]
		if code == "37" and progress.has("06"):
			event = "07A"
		# 同一张王殿在赤壁时另有出场名单，不让早期的周瑜、孙权重叠。
		if code in ["3A", "37"]:
			host.people.clear_residents()
		for slot in {"41": [261], "42": [271, 272, 274], "38": [221, 222]}.get(code, []):
			remove(slot)
		for p in wu.chapter(event).points:
			remove(p.actor)
			if p.actor == LU_XUN or (p.actor == 269 and (progress.has("02") or progress.has("06"))):
				continue
			if p.actor == 231 and progress.has("06"):
				continue
			if p.actor == 209 and code == "37" and not progress.has("06"):
				continue
			if code == "38" and p.actor == 217 and (progress.has("05") or progress.has("06")):
				person(217, original_cell(217), "留守")
			elif code == "37" and p.actor == 211 and progress.has("06"):
				person(211, POND if wu.between else original_cell(211), "于吉" if progress.clues else "补网人")
			else:
				person(p.actor, Vector2i(p.xy[0], p.xy[1]), p.who)
		if code == "37" and wu.between:
			start_rain()
	elif code == "50":
		person(353, original_cell(353), "江夏主簿")


func remove(slot: int):
	var old = host.people.by_slot(slot)
	if old:
		host.people.remove_actor(old)


func person(slot: int, cell: Vector2i, who: String, costume := ""):
	remove(slot)
	var outfit := {}
	if who == "白衣客":
		outfit = cast.merchant(host.people)
	elif who in cast.names:
		outfit = cast.sheet(cast.names[who] if costume.is_empty() else costume)
	return host.people.spawn(
		host,
		slot,
		wu.center(cell),
		{"name": who, "wander": false, "counter": false, "resting": false},
		outfit
	)


func deploy_lu():
	host.people.clear_residents()
	person(LU_XUN, Vector2i(9, 25), "陆逊")
	person(267, Vector2i(7, 26), "韩当").face = Vector2.RIGHT
	person(268, Vector2i(11, 26), "周泰").face = Vector2.LEFT


func can_resume(cell: Vector2i) -> bool:
	if not host.tile_flag(cell) in range(8):
		return false
	var o: Array = host.maps[host.index].origin
	return not host.doors.has(cell + Vector2i(o[0], o[1]))


func ambushers(wave: String) -> Array:
	var group := []
	for route in AMBUSH_EXITS.get(wave, []):
		var actor = host.people.by_slot(route[0])
		if actor and not actor.offstage:
			group.append([route, Vector2i(actor.cell / 16.), actor.data.name, actor.face])
	return group


func withdraw(group: Array):
	# 结算会重新布置本城居民。按开战时的真实位置还原伏兵，不能用固定左右格盖住玩家。
	const SPEED := 4
	const STRIDE := 16 / SPEED
	const GAP := STRIDE + STRIDE / 2
	var walk = ui.campaign.walk_scene
	walk.start()
	var actors := {}
	for item in group:
		var slot: int = item[0][0]
		var resident = person(slot, item[1], item[2])
		resident.face = item[3]
		actors[slot] = resident
	var occupied := {}
	var wait := 12
	for item in group:
		var route: Array = item[0]
		var cell: Vector2i = item[1]
		var actor = actors[route[0]]
		var steps := Exit.plan(host, actor, route[1], route[2])
		# 到镜头外就退场。村东巷口及南郡北门的路线会合流，跟随者留出一格半。
		var path := [cell]
		for letter in steps:
			cell += Exit.DELTA[letter]
			wait = maxi(wait, occupied.get(cell, -GAP) + GAP - path.size() * STRIDE)
			path.append(cell)
			if Exit.outside(host, cell):
				break
		if path.size() == 1:
			host.people.remove_actor(actor)
			continue
		for i in path.size():
			occupied[path[i]] = wait + i * STRIDE
		walk.depart(actor, steps.left(path.size() - 1), wait, SPEED, 1)
		wait += 4
	wu.play_resident_walk()


func end_confession():
	var actor = host.people.by_slot(231)
	if actor:
		host.people.remove_actor(actor)
		host.refresh()


func reveal_ambush():
	var origin := Vector2i(wu.chapter(wu.wave).gate[0], wu.chapter(wu.wave).gate[1])
	var lead = host.people.at_cell(wu.center(origin))
	var shiting: bool = wu.wave == "ST"
	if lead and not shiting:
		var d: Vector2 = lead.face
		host.people.remove_actor(lead)
		person(269, origin, "吕蒙").face = d
	# 南郡、石亭复用两个临时站位。分行显示伏兵台词时，不能把同一队叫出来两次。
	var officers := ["陆逊", "韩当"] if shiting else ["韩当", "程普" if progress.has("CC") else "丁奉"]
	for side in [-1, 1]:
		var slot := 271 if side < 0 else 272
		if host.people.by_slot(slot):
			continue
		_place_flank(origin, side, slot, officers[0 if side < 0 else 1])
	host.refresh()


func _place_flank(origin: Vector2i, side: int, slot: int, who: String):
	# 村道和衙前都要避开同伴、居民、房门和不可通行格。
	for distance in range(1, 6):
		for row in [0, -1, 1, -2, 2]:
			var cell := origin + Vector2i(side * distance, row)
			var point: Vector2 = wu.center(cell)
			if point in host.spots or host.people.occupied(point) or not can_resume(cell):
				continue
			person(slot, cell, who).face = Vector2(-side, 0)
			return


func talk(id: int) -> bool:
	var code: String = ui.campaign.code
	var key := room_key()
	if code == "9A" and id == 479:
		if progress.has("06"):
			wu.quote("军士｜陛下还在殿上，\n正等丞相复命。")
		elif progress.has("05"):
			wu.quote("军士｜柴桑城门已开。\n过北桥便是孙权的行宫。")
		else:
			wu.quote("军士｜出洛阳往西北，\n过荥阳关就是孟津渡。\n船早就备好了。")
		return true
	if key in HOMES and id == HOMES[key][0]:
		resident(HOMES[key][2])
		return true
	if code == "50" and id == 353:
		if progress.has("trial"):
			wu.quote("江夏主簿｜案卷已封好，\n由鲁大夫派人送往洛阳。")
		elif progress.has("06"):
			wu.quote("江夏主簿｜从前汉船、吴船\n分列两册。丞相请看，\n今日只用这一本。")
		elif progress.has("inquest") and progress.has("03") and not progress.has("verified"):
			wu.inquest.verify("江夏主簿")
		elif progress.has("inquest"):
			wu.quote("江夏主簿｜" + wu.inquest.lead())
		else:
			wu.quote("江夏主簿｜这一册记的是过渡粮船。朱笔勾去的，都是今日已放行的。")
		return true
	if code == "37" and progress.has("06"):
		market(id)
		return true
	if code == "37" and id == 213:
		wu.quote("守桥人｜吴侯就在北桥那头的行宫里。军士留步，丞相请过桥。")
		return true
	if code == "3A":
		palace(id)
		return true
	if code == "42":
		if id == 269:
			wu.speak(
				[["白衣客", "客官，北边来的好米，\n分文不取！只求借城里几条船。"], ["军士", "咦？米袋落地，\n怎么有金铁之声？"]],
				func(): wu.ask(wu.chapter("02").prompt, func(): wu.engage("02"), func(): wu.quote(wu.chapter("02").no))
			)
			return true
		if id == 270:
			wu.inquest.boatman()
			return true
		if id == 273 and not progress.has("02") and not progress.has("06"):
			if progress.has("watch"):
				progress.alarm = true
				wu.quote("烽卒｜白衣黑袖口！\n我认得了。你们去查米袋，\n我举火为号，咱们先出手！")
			else:
				wu.quote("烽卒｜衙前多了好些穿白衣的。\n西北角有户渔家，\n朝夕在江上，或许认得。")
			return true
	if code == "41" and id in [262, 263, 265]:
		wu.quote(_yiling(id))
		return true
	if code == "37" and id in [210, 211, 212]:
		match id:
			210:
				if Stage.convoy(progress):
					wu.quote("伙计｜粮车到了！\n陆都督叫我把药锅也腾出来，\n先给孩子们煮粥。")
				elif progress.has("ST"):
					wu.quote("伙计｜夹石道堵了。\n快去城东村西口，\n车夫还守着那几车米呢！")
				else:
					wu.quote("伙计｜有米过了夹石才进得了城。出南门往东走，村里有人接应么？")
			211:
				wu.quote("补网人｜将军若过北桥，烦你瞧一眼池塘。上月水还齐腰，今日只到脚背啦。")
			212:
				if progress.has("inquest"):
					wu.quote("掌灯人｜" + ("船家和父老都在西市等着。过北桥去，请鲁大夫领他们上殿吧。" if Stage.can_testify(progress) else "北桥那头，鲁大夫在殿中等着。船家的事，问他便知。"))
				elif progress.has("banquet"):
					wu.quote("掌灯人｜鲁大夫从江夏归来，\n连佩剑都没带。\n昨夜他一直在劝吴侯。")
				else:
					wu.quote("掌灯人｜江风这样大，\n行宫里的灯还亮着。\n周都督一夜没有出来。")
		return true
	if code == "38" and id in [214, 215, 216, 217]:
		match id:
			214:
				if wu.voyage.blockade():
					wu.quote("船夫｜黄盖挡住了柴桑渡。从火船北面往东划，到芦苇渡向右靠岸，便绕过去了。")
				elif progress.has("04"):
					wu.quote("船夫｜火船散了。\n明早头一班船，\n满载江夏的鱼，送往柴桑！")
				else:
					wu.quote("船夫｜柴桑城开了，\n吴军也把封江的船撤了。")
			215:
				wu.quote("渔翁｜那年赤壁火起，\n我在江上救起过一个北方兵。\n他连水也不会凫。")
			216:
				wu.quote("侍者｜鲁大夫临走还嘱咐我，\n把窗边那张酒案留下。" if progress.has("banquet") else "侍者｜城头的弓手撤了。\n我总算可以出来开门做生意了。")
			217:
				if progress.has("06"):
					wu.quote("留守｜上游送来的第一道令，\n便是叫我们拆去水栅。")
				elif progress.has("05"):
					wu.quote("留守｜鲁大夫已回柴桑。\n若要见他，\n去北桥那头的行宫吧。")
				elif progress.has("banquet"):
					wu.quote("鲁肃｜酒已喝过。纵在柴桑相见，\n肃也决不拔刀。")
				else:
					wu.quote("鲁肃｜江夏既失，肃无话可说。\n只求丞相把城里的粮留给百姓。")
		return true
	if code == "42" and id in [268, 273]:
		if id == 268:
			wu.quote("门卒｜从北门出去是樊城渡。\n要去夷陵，就出城向西走。")
		elif progress.has("02") and not progress.has("06"):
			wu.quote("烽卒｜桥边那位婆婆老往江边跑。她说起儿子，话到嘴边又咽下去了。")
		else:
			wu.quote("烽卒｜往日举火为号，\n叫军船快来。\n如今我守这盏灯，等的是渔船。")
		return true
	return false


func _yiling(id: int) -> String:
	var soaked: bool = progress.water == Water.FLOODED
	var fought: bool = progress.has("01")
	if id == 265:
		return "渡卒｜渡口在夷陵北面。\n城东那片是内湖，\n船开不到江上去。"
	if id == 263:
		if fought:
			if progress.has("inquest") and not progress.has("06"):
				return "伤兵｜那箱渡牌是我扛出来的。\n谁想几片破木头，\n竟能派上大用场！"
			return "伤兵｜那支火箭插在我脚边。\n滋的一声，灭了！" if soaked else "伤兵｜我把同袍背出来，\n他还笑我，\n说我两撇胡子只剩下一撇了。"
		return "伤兵｜大夫说，\n再过两天便能回乡了。" if progress.has("06") else "伤兵｜南街的石板滑得很。\n我摔了一跤，这才闻出是油。"
	if fought:
		if soaked:
			return "樵夫｜幸亏守渠人放了水，\n整条街都保住了！" if progress.has("water_boats") else "樵夫｜幸亏那场雨，\n屋顶上的茅草一根也没烧。"
		return "樵夫｜房梁烧了，\n上山再砍几根便是。\n人都回来了就好。"
	if progress.has("06"):
		return "樵夫｜吴兵撤走了。\n留下的柴，够全街过冬。"
	if soaked:
		return "樵夫｜连最底下那层柴都湿透了。陆逊还在城东湖边。"
	return "樵夫｜陆逊就在城东湖边。昨天吴兵买了我一山的干柴，全堆在南街！你去东南问问守渠人。"


func resident(job: String):
	match job:
		"canal":
			if progress.has("01") or progress.has("06"):
				wu.quote("老水工｜明年开春，我还想把这条沟往田边再挖三尺。")
				return
			if progress.water == Water.FLOODED:
				wu.quote("老水工｜水漫过南街了。\n这回不怕火箭。")
				return
			if progress.water == Water.BOATS:
				wu.quote("老水工｜水船到了，\n去东南那户人家开闸。")
				return
			if progress.water == Water.CHANNEL:
				wu.quote("老水工｜去东南找守渠人吧。\n若有六甲天书，\n孔明先生也可在城东求雨。")
				return
			progress.water = Water.CHANNEL
			wu.speak([["老水工", "我年轻时挖过一条\n暗渠，正从南街的柴垛下头过。\n若能灌满水……"], ["老水工", "去南郡东南找船匠借水船，再叫夷陵东南的守渠人开闸。若有六甲天书，在城东求雨也成。"]])
		"boats":
			if progress.has("01") or progress.has("06"):
				wu.quote("船匠｜听说柴桑落了透雨！\n这批水船又能运粮了。" if progress.has("07B") else "船匠｜这批水船原是运粮的。\n江东闹旱，如今水比米还金贵。")
			elif progress.water == Water.FLOODED:
				wu.quote("船匠｜夷陵的暗渠已经进水啦！")
			elif progress.water in [Water.NONE, Water.CHANNEL]:
				progress.water = Water.BOATS
				wu.quote("船匠｜我叫儿子们把水船\n撑到夷陵。你去东南民居，\n叫守渠人开闸！")
			else:
				wu.quote("船匠｜水船早就开往夷陵了。")
		"sluice":
			sluice()
		"watch":
			if progress.has("02") or progress.has("06"):
				wu.quote("渔妇｜那班白衣人走了。\n你去问问城里那位婆婆吧，\n她家的船，早年常往江东跑。" if not progress.has("06") else "渔妇｜汉家也好，吴地也好，\n卖鱼的早市总是一处。")
			elif progress.has("alarm"):
				wu.quote("渔妇｜烽卒已守在灯旁。\n去衙前查那袋米吧。")
			else:
				progress.watch = true
				wu.quote("渔妇｜那人分明是吴营的水兵！白衣遮得住铠甲，袖口那道黑线却还在。快告诉烽卒！")


# 葫芦谷可以不读天书就取胜。只查现有天书和孔明，沿用队伍的剧情道具查找规则。
func can_pray() -> bool:
	return (
		progress.water != Water.FLOODED
		and 8 in ui.field.s.order
		and ui.field.army.standing(8)
		and ui.campaign.roster.carries(Items.RAIN_BOOK)
	)


func sluice():
	if progress.has("01") or progress.has("06") or progress.water == Water.FLOODED:
		wu.quote("守渠人｜渠水漫进了柴垛。\n连我脚上的鞋都湿透了。" if progress.water == Water.FLOODED else "守渠人｜今年先把渠清一清。\n来年稻田也用得上。")
	elif progress.water == Water.BOATS:
		wu.ask("开闸引水，浸透南街油柴？", flood.bind(false))
	elif can_pray():
		wu.ask("请孔明用六甲天书求雨？", flood.bind(true))
	else:
		progress.water = Water.CHANNEL
		wu.quote("守渠人｜孔明可用六甲天书求雨。没有天书，南郡东南的船匠也能借水船。")


func flood(book: bool, after_rain := Callable()):
	progress.water = Water.FLOODED
	if not book:
		progress.water_boats = true
	host.sfx.play(0x34 if book else host.sfx.TRAVEL)
	if after_rain.is_valid():
		wu.speak([["军士", "雨下来了！\n南街的柴垛全湿透了！"]], after_rain)
		return
	wu.speak(
		[
			["诸葛亮", "六甲天书在此。开闸，接雨！"] if book else ["船匠", "船已排成一线。\n拔掉木塞，开闸！"],
			["守渠人", "水从柴垛底下漫出来了！这回去城东迎陆逊，放不着火了。"]
		]
	)


func palace(id: int):
	var settled: bool = progress.has("06")
	var fed := Stage.convoy(progress)
	match id:
		231:
			if settled:
				return
			if Stage.can_testify(progress):
				wu.speak(
					[
						["鲁肃", "主公，今日西市开仓，\n带粮进城的父老都来了。\n他们愿陪一位老人上殿。"],
						["孙权", "什么人？"],
						["诸葛亮", "当年孙策将军出猎前夜，\n在西门撑船的人。"]
					],
					func(): wu.ask("请船家与江东父老上殿对证？", trial, _parley)
				)
			else:
				_parley()
		232:
			if progress.has("trial"):
				wu.quote("周瑜｜我与伯符同年，\n自幼相交。他的事，\n公瑾要亲自到洛阳作证。")
			elif settled:
				wu.quote("周瑜｜吴侯的剑已入鞘了。丞相，\n且容公瑾送他最后一程。")
			else:
				wu.quote("周瑜｜赤壁那夜，你在岸上，我在船头。若那时有人说你我终有一战，瑜断然不信。")
		233:
			if progress.has("trial"):
				wu.quote("鲁肃｜案卷已封。渡牌、手令和证词，\n一并随船送往洛阳。")
			elif settled:
				wu.quote("鲁肃｜吴侯最后那道撤兵令，\n已传到六郡。今夜，\n汉船吴船可以同泊一处了。")
			elif progress.has("inquest"):
				wu.inquest.ask_su()
			elif progress.has("banquet"):
				wu.quote("鲁肃｜当日江夏席上，一言为定。\n肃决不拔刀。只是殿前宿卫，\n也各有他们的忠义。")
			elif not fed:
				wu.quote("鲁肃｜城东村有三百辆粮车。\n若丞相肯解西市之急，\n陆逊必先去护粮。")
			else:
				wu.quote("鲁肃｜西市有了米，守城的人总算放下心来。若能劝得吴侯回心转意，该有多好。")
		234:
			if settled and progress.has("02"):
				wu.quote("吕蒙｜那把藏在米袋里的短刀，\n我已交给了南郡的烽卒。")
			elif settled:
				wu.quote("吕蒙｜白衣军都已撤回。\n船工的名册也烧了，\n往后不再强征。")
			elif progress.has("02"):
				wu.quote("吕蒙｜南郡失手，蒙无话可说。\n只是今日再战，\n丞相休要把我当作卖米的！")
			else:
				wu.quote("吕蒙｜汉军来得好快！\n南郡的伏兵还没动手，\n丞相已到柴桑了。")
		235:
			if fed:
				wu.quote("陆逊｜粮车已进西市。\n请恕逊先去安顿百姓，\n护驾自有宿卫诸将。")
			elif settled:
				wu.quote("陆逊｜汉吴两军都撤了，夹石道已通。\n我这就派人去接粮车。")
			elif progress.has("01") and progress.water == Water.FLOODED:
				wu.quote("陆逊｜夷陵一场火，\n倒叫丞相先用水破了。\n陆逊输得心服。")
			elif progress.has("01"):
				wu.quote("陆逊｜夷陵那把火没拦住汉军，\n倒烧了百姓的屋子。\n此事是我之过。")
			else:
				wu.quote("陆逊｜我在夷陵备下的兵马，\n竟没能绊住丞相。\n今日只好在这里相候了。")


func _parley():
	wu.speak(
		[
			["孙权", "孤早有回书。\n你我各守一岸，\n岂不两全？"],
			["诸葛亮", "吴侯可知，\n南郡有多少人在江东撑船，\n柴桑有多少人靠荆州的米过活？"],
			["诸葛亮", "陛下有诏，江东官吏各安其职，\n将士愿归田者，悉听自便。\n请吴侯解剑归汉。"],
			["孙权", "这柄剑，父兄传到孤手里。\n孤若不战而降，\n何以见江东父老！"]
		],
		func(): wu.challenge("06")
	)


func trial():
	progress.trial = true
	progress["06"] = true
	wu.speak(wu.chapter("06").settlement, peace)


func peace():
	populate("3A")
	host.refresh()
	wu.speak(cast.after_wu)


func market(id: int):
	if id == 211:
		if progress.has("07B"):
			wu.quote("于吉｜雨来得正好。听听那边，\n米在锅里响了。")
		elif wu.between:
			wu.ask("迎战雨中五影？", func(): wu.engage("07B"))
		elif progress.clues:
			wu.speak(wu.chapter("07A").intro, func(): wu.challenge("07A"))
		else:
			wu.quote("补网人｜小老儿也想讨口水喝。\n劳你问问送水人，\n或是北桥边那个掌灯的。")
		return
	var bit: int = {210: 1, 212: 2}.get(id, 0)
	if bit and not progress.has("07A") and (progress.clues & bit) == 0:
		progress.clues |= bit
		var row: Array = wu.chapter("07A").points.filter(func(p): return p.actor == id)
		wu.speak(
			[[row[0].who, row[0].line]],
			func():
				populate("37")
				host.refresh()
		)
		return
	match id:
		209:
			wu.quote("门吏｜西市往北便是行宫。\n回洛阳复命，须出南门去渡口。")
		213:
			wu.quote("老军｜我替吴侯守了半辈子桥。\n北面便是行宫，\n今日你们只管过去。")
		210:
			if progress.has("07B"):
				wu.quote("送水人｜这回不用我挑水了。\n雨要是再下一阵，\n我得回家补屋顶去！")
			elif wu.between:
				wu.quote("送水人｜老人捧着碗，\n往池塘东边去了。")
			else:
				wu.quote("送水人｜去西市找补网人吧。\n他也许还记得我。")
		212:
			if progress.has("07B"):
				wu.quote("掌灯人｜雨把灯浇灭了。\n孩子们笑着闹着，\n偏不让我再点。")
			elif wu.between:
				wu.quote("掌灯人｜水面上有五个影子。\n快到池东去！")
			else:
				wu.quote("掌灯人｜那四个影子，\n全跟着西市的补网人。")


func start_rain():
	if not rain:
		rain = preload("res://game/battle/battle_rain.gd").new()
		ui.screen.add_child(rain)
		ui.screen.move_child(rain, ui.box.get_index())
	wet_time = 0.


func update_rain(dt: float):
	if not wu.between or ui.campaign.code != "37" or ui.mode not in [ui.Mode.FIELD, ui.Mode.TALK]:
		rain.hide()
		return
	wet_time += dt
	rain.extent = maxf(640., ui.get_viewport().get_visible_rect().size.x / ui.screen.scale.x / 2.)
	rain.advance(wet_time, smoothstep(0., 1.1, wet_time) * .64)
