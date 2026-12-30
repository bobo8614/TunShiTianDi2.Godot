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
	if code == "26" and not Stage.convoy(progress) and not progress.has("06"):
		return wu.shiting.hint()
	if code == "37":
		if not progress.has("06"):
			return "北桥入殿或东村护粮"
		if wu.between:
			return "池东寻于吉"
		if not progress.has("07B"):
			return "西市找补网人" if progress.clues else "问送水人或掌灯人"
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
			if code == "37" and p.actor == 211 and progress.has("06"):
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
	walk.active = not walk.paths.is_empty()
	if walk.active:
		wu.walking = true
		ui.change(ui.Mode.APPROACH)
	host.refresh()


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
		wu.quote("军士｜洛阳西北，过荥阳关就是孟津渡。")
		return true
	if key in HOMES and id == HOMES[key][0]:
		resident(HOMES[key][2])
		return true
	if code == "50" and id == 353:
		wu.quote("江夏主簿｜值宿簿已封存。再有人来问，请他去洛阳。" if progress.has("06") else "江夏主簿｜西门换防那夜，三名弓手都挂着孙家的腰牌。")
		return true
	if code == "37" and id == 213:
		wu.quote("守桥人｜过北桥便是行宫。")
		return true
	if code == "37" and progress.has("06"):
		market(id)
		return true
	if code == "3A":
		palace(id)
		return true
	if code == "42":
		if id == 269:
			wu.speak(
				[["白衣客", "米袋封了口。客官，万万拆不得。"]],
				func(): wu.ask("挑开米袋？", func(): wu.engage("02"), func(): wu.quote(wu.chapter("02").no))
			)
			return true
		if id == 270:
			family()
			return true
		if id == 273 and not progress.has("02") and not progress.has("06"):
			if progress.has("watch"):
				progress.alarm = true
				wu.quote("烽卒｜我认得这只袖口。白衣人一拔刀，我就起烽火。咱们先出手！")
			else:
				wu.quote("烽卒｜卖米的都穿着白衣。西北角那户渔家认得他们。")
			return true
	if code == "41" and id in [262, 263, 265]:
		wu.quote(_yiling(id))
		return true
	if code == "37" and id in [210, 211, 212]:
		var count := Stage.convoy(progress)
		match id:
			210:
				wu.quote("伙计｜粮车到了。陆都督正挽着袖子卸米呢！" if count else "伙计｜锅烧热了，就差夹石那批米。城东村的车夫等着人去接应。")
			211:
				wu.quote("补网人｜人有了米，还要有水。你听，井底连回声也没有。")
			212:
				wu.quote(
					(
						"鲁肃｜证人都在，我陪你上殿。"
						if count and Stage.evidence(progress)
						else "鲁肃｜夷陵有木牌，南郡有船家，江夏和冀州能验印。还得护住粮车。"
					)
				)
		return true
	if code == "38" and id in [214, 215, 216, 217]:
		match id:
			214:
				if wu.voyage.blockade():
					wu.quote("船夫｜见了火船往东划，芦苇渡能上岸。")
				else:
					wu.quote("船夫｜柴桑渡开了。明早的头班船，满载江夏的鱼。")
			215:
				wu.quote("渔翁｜我用竹竿探过，芦苇边上有条水道，够走一条船。")
			216:
				wu.quote("侍者｜鲁大夫散席前，特意叮嘱我留下那把酒壶。")
			217:
				if progress.has("06"):
					wu.quote("鲁肃｜西门那夜的事，终于有个交代了。")
				elif progress.has("banquet"):
					wu.quote("鲁肃｜酒已喝过。柴桑殿上，我绝不向你拔刀。")
				else:
					wu.quote("鲁肃｜我留下这本簿子，就为等个敢去问孙权的人。")
		return true
	if code == "42" and id in [268, 273]:
		wu.quote("门卒｜北门外通樊城，南门往西去夷陵。" if id == 268 else "烽卒｜如今点这盏灯，只为让夜船看见岸。")
		return true
	return false


func _yiling(id: int) -> String:
	var soaked: bool = progress.water == Water.FLOODED
	var fought: bool = progress.has("01")
	if id == 265:
		return "渡卒｜去夷陵北面的渡口，朝水按确定就能上船。"
	if id == 263:
		if fought:
			return "伤兵｜火箭落进湿柴里，只冒了两缕烟。" if soaked else "伤兵｜活着出来的弟兄，胡子都烧焦了。"
		return "伤兵｜我的伤快好了。明日就能下地。" if progress.has("06") else "伤兵｜我是在南街摔的。石板上全是油。"
	if fought:
		return "樵夫｜好在放了水，整条街都保住了。" if soaked else "樵夫｜房梁烧了，再上山砍几根就是。人回来就好。"
	if progress.has("06"):
		return "樵夫｜吴兵撤走了。留下的柴，够全街过冬。"
	if soaked:
		return "樵夫｜连最底下那层柴都湿透了。陆逊还在城东湖边。"
	return "樵夫｜陆逊在城东湖边。南街满是油柴，东南民居能开渠。"


func resident(job: String):
	match job:
		"canal":
			if progress.has("01") or progress.has("06"):
				wu.quote("老水工｜明年开春，我还想把这条沟往田边再挖三尺。")
				return
			if progress.water == Water.FLOODED:
				wu.quote("老水工｜水漫过南街了。这回不怕火箭。")
				return
			if progress.water == Water.BOATS:
				wu.quote("老水工｜水船到了，去东南那户人家开闸。")
				return
			if progress.water == Water.CHANNEL:
				wu.quote("老水工｜东南民居能开闸。孔明有六甲天书，去城东见陆逊时就能求雨。")
				return
			progress.water = Water.CHANNEL
			wu.speak([["老水工", "南街柴垛下有暗渠。灌满水，就不怕火。"], ["老水工", "守渠人住东南。孔明有六甲天书，到城东就能求雨。也可去南郡东南借水船。"]])
		"boats":
			if progress.has("01") or progress.has("06"):
				wu.quote("船匠｜这批水船原是运粮的。旱了三个月，如今水比米贵。")
			elif progress.water == Water.FLOODED:
				wu.quote("船匠｜听说夷陵的渠里已经有水了。")
			elif progress.water in [Water.NONE, Water.CHANNEL]:
				progress.water = Water.BOATS
				wu.quote("船匠｜我叫儿子们把水船撑到夷陵。你去东南民居，叫守渠人开闸！")
			else:
				wu.quote("船匠｜水船早就开往夷陵了。")
		"sluice":
			sluice()
		"watch":
			if progress.has("02") or progress.has("06"):
				wu.quote("渔妇｜烽台亮了。夜里回来的船，看得见岸了。")
			elif progress.has("alarm"):
				wu.quote("渔妇｜烽卒已守在灯旁。去衙前查那袋米吧。")
			else:
				progress.watch = true
				wu.quote("渔妇｜白衣客袖口缝着黑线。快告诉城里的烽卒！")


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
		wu.quote("守渠人｜渠水漫进了柴垛。连我脚上的鞋都湿透了。" if progress.water == Water.FLOODED else "守渠人｜今年先把渠清一清。来年稻田也用得上。")
	elif progress.water == Water.BOATS:
		wu.ask("开闸引水，浸透南街油柴？", flood.bind(false))
	elif can_pray():
		wu.ask("请孔明用六甲天书求雨？", flood.bind(true))
	else:
		progress.water = Water.CHANNEL
		wu.quote("守渠人｜孔明可用六甲天书求雨。没有天书，南郡东南的船匠也能借水船。")


func flood(book: bool, after_rain := Callable()):
	progress.water = Water.FLOODED
	host.sfx.play(0x34 if book else host.sfx.TRAVEL)
	if after_rain.is_valid():
		wu.speak([["军士", "雨下来了！南街的柴垛全湿透了！"]], after_rain)
		return
	wu.speak(
		[
			["诸葛亮", "六甲天书在此。开闸，接雨！"] if book else ["船匠", "船已排成一线。拔掉木塞，开闸！"],
			["守渠人", "水从柴垛底下漫出来了！这回去城东迎陆逊，放不着火了。"]
		]
	)


func family():
	if progress.has("06"):
		if not progress.has("family"):
			progress.family = true
			wu.speak([["老妪", "昨夜听见门闩响，我还骂呢，谁大半夜的来敲门。"], ["老妪", "一开门，是他爷儿俩。船家说，往后头一网鱼，给将军留着。"]])
		else:
			wu.quote("老妪｜又要出船了。这次他爹掌舵，儿子撒网。")
	elif progress.has("05"):
		wu.quote("老妪｜儿子托人报了平安。等他回来，我给他炖鱼。")
	elif progress.has("02"):
		wu.quote("老妪｜见到火船，向东划到芦苇渡再上岸。" if wu.voyage.blockade() else "老妪｜江面平静了。我儿子还在柴桑吗？")
	else:
		wu.quote("老妪｜寿字船是我家的。衙前那卖米的人，昨夜来翻过我儿的箱子。")


func palace(id: int):
	var peace_now: bool = progress.has("06")
	match id:
		231:
			if Stage.convoy(progress) and Stage.evidence(progress):
				wu.speak(
					[["孙权", "船上几句口供，也能定孤的罪？"], ["鲁肃", "木牌与凭据俱在。运粮的人也到了。"]],
					func(): wu.ask("请江东父老上殿对证？", trial, func(): wu.challenge("06"))
				)
			else:
				wu.speak([["孙权", "孤的印在这里。想拿就拔剑！"]], func(): wu.challenge("06"))
		232:
			if progress.has("trial"):
				wu.quote("周瑜｜我会亲自去洛阳，听仲谋把话说完。")
			elif peace_now:
				wu.quote("周瑜｜我把那柄剑，送回伯符墓前了。")
			else:
				wu.quote("周瑜｜我只想听仲谋亲口说，那天出了什么事。")
		233:
			if peace_now:
				wu.quote("鲁肃｜案卷已送往洛阳。西门那一页，谁也改不了。")
			elif not progress.has("01"):
				wu.quote("鲁肃｜要让群臣信服，先取回陆逊手里的木牌。他在夷陵城东。")
			elif not progress.has("02"):
				wu.quote("鲁肃｜去南郡找那位老妪。她家的船，吴兵找了十几年。")
			elif not Stage.evidence(progress):
				wu.quote("鲁肃｜印信还需查验。江夏的簿子、冀州的旧牒，都能作证。")
			elif not Stage.convoy(progress):
				wu.quote("鲁肃｜粮车还在城东村。护住车队，百姓才肯来作证。")
			else:
				wu.quote("鲁肃｜人证物证都齐了。请吴侯当面对质吧。")
		234:
			if peace_now:
				wu.quote("吕蒙｜封米袋的短刀，我已交给了南郡的烽卒。")
			else:
				wu.quote("吕蒙｜当兵的奉令行事。可那孩子问我，他犯了什么罪？")
		235:
			if Stage.convoy(progress):
				wu.quote("陆逊｜我守西市去。粮车不能再出事了。")
			elif peace_now:
				wu.quote("陆逊｜此后再走夷陵，只运粮，不运油柴。")
			else:
				wu.quote("陆逊｜西市场上的百姓，比我还怕这场仗。")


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
			wu.quote("于吉｜雨来得正好。听听那边，米在锅里响了。")
		elif wu.between:
			wu.ask("迎战雨中五影？", func(): wu.engage("07B"))
		elif progress.clues:
			wu.speak(wu.chapter("07A").intro, func(): wu.challenge("07A"))
		else:
			wu.quote("补网人｜送水人和掌灯人都见过异象。问一个便知。")
		return
	var bit: int = {210: 1, 212: 2}.get(id, 0)
	if bit and not progress.has("07B") and (progress.clues & bit) == 0:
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
			wu.quote("门吏｜西市往北就是行宫。")
		210:
			if progress.has("07B"):
				wu.quote("送水人｜满满一缸！我可有力气挑水了。")
			elif wu.between:
				wu.quote("送水人｜老人捧着碗，往池塘东边去了。")
			else:
				wu.quote("送水人｜去西市找补网人吧。他也许还记得我。")
		212:
			if progress.has("07B"):
				wu.quote("掌灯人｜灯灭了，雨落了。今晚倒能睡个好觉。")
			elif wu.between:
				wu.quote("掌灯人｜水面上有五个影子。快到池东去！")
			else:
				wu.quote("掌灯人｜那四个影子，全跟着西市的补网人。")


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
