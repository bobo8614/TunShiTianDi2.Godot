extends "res://game/wu/wu_stages.gd".Part
## 各地都能直接发现线索。入城和普通柜台不检查任务进度。
const Stage = preload("res://game/wu/wu_stages.gd")
const SEAL := Vector2i(4, 3)
const ROPE := Vector2i(28, 19)
const ENVOY := 354
const GAN_NING := 486
const BOATMAN := 353
const MOTHER := 61
const CHILD := 225
const Army = preload("res://game/state/army.gd")
const GIFTS := {
	"horse": Army.RED_HARE,
	"bow": Army.LI_GUANG_BOW,
	"reunion": Army.JIN_XIAN_STONE,
	"spear": Army.BLACK_DRAGON_SPEAR
}
const WEAVER := "3C/37/9"


func populate(code: String):
	if code == "39":
		var child = wu.town.person(CHILD, wu.town.original_cell(CHILD), "孩子")
		child.sheet = host.people.frame_set(host.people.cast[60].sheet)
		if progress.has("found_mother"):
			# 团聚后复用城南东侧原居民的格子，不在孩子身旁挤出新站位。
			wu.town.remove(228)
			var mother = wu.town.person(MOTHER, wu.town.original_cell(228), "绣娘")
			mother.face = Vector2.LEFT
			child.face = Vector2.RIGHT
	if wu.town.room_key() == WEAVER and not progress.has("found_mother"):
		wu.town.person(MOTHER, Vector2i(6, 4), "绣娘")
	if code == "57":
		var keeper = host.people.by_slot(373)
		if keeper:
			keeper.data = keeper.data.merged({"wander": false}, true)
	if progress.has("06"):
		return
	if code == "6D" and wu.town.room_key() == "8F/5/5" and not progress.has("CC"):
		wu.town.person(ENVOY, Vector2i(9, 5), "丁奉")
	if code == "9B" and not progress.has("WL"):
		wu.town.person(GAN_NING, wu.town.original_cell(GAN_NING), "甘宁")


func hint(code: String) -> String:
	if progress.has("inquest") and not progress.has("06") and not progress.has("verified"):
		if code in ["38", "50"] and progress.has("03"):
			return "江夏府里查旧簿"
		if code in ["37", "3A"] and Stage.has_record(progress):
			return "行宫请鲁肃验印"
	match code:
		"02", "10", "16", "18", "20":
			if progress.has("copy") or progress.has("06") or progress.has("verified"):
				return ""
			if progress.has("seal"):
				return "冀州大殿核印" if progress.has("03") else "江夏出示印样或冀州核印"
			if progress.has("engraver"):
				return "徐州东巷上屋西北角"
			if progress.has("veteran") or progress.has("clerk"):
				return "徐州东巷访刻印匠"
		"8E", "8F", "80", "6D", "R47-4":
			if progress.has("CC") and can_claim("horse"):
				return "天水东街找茶商"
			if progress.has("courier") and not progress.has("CC") and not progress.has("06"):
				return "陈仓西北仓库追丁奉"
		"45", "46", "47", "43", "9B", "R47-10":
			if progress.has("WL") and can_claim("bow"):
				return "长沙东南找弓匠"
			if progress.has("bells") and not progress.has("WL") and not progress.has("06"):
				return "武陵城东北 · 武陵村访锦帆"
		"4E", "4C", "4B", "57", "94", "93", "86":
			if progress.has("shipment") and not progress.has("plans"):
				return "河坝守闸人处取图"
			if progress.has("plans") and not progress.has("spear"):
				return "汉中大殿交图"
			if progress.has("smith") and not progress.has("shipment"):
				return "河坝问守闸人"
		"39", "23", "24", "25", "3C":
			if progress.has("reunion"):
				return "襄阳城南见孩子" if can_claim("reunion") else ""
			if progress.has("found_mother"):
				return "襄阳报平安"
			if progress.has("weaver") or progress.has("lost_child"):
				return "新野东北布庄寻人"
		"28", "36":
			if wu.voyage.blockade():
				return "柴桑渡西侧截鼓船"
	return ""


func talk(id: int) -> bool:
	var code: String = ui.campaign.code
	var room: String = wu.town.room_key()
	var at_war := not progress.has("06")
	if code == "9A" and id in [480, 481, 482, 483]:
		var news := ""
		match id:
			480:
				if not at_war:
					news = "六郡的图籍刚刚送到。两岸的渡口，往后只用一册了。"
				elif progress.has("inquest"):
					news = wu.inquest.lead()
				elif progress.has("05"):
					news = "柴桑城门已开。吴侯仍在北桥那头的行宫。"
				elif progress.has("03"):
					news = "江夏发来的羽书！粮船已过江口，前面便是柴桑。"
				elif progress.has("01") and progress.has("02"):
					news = "夷陵、南郡都已报捷。听说鲁肃在江夏摆下酒席，等候丞相。"
				else:
					news = "江夏扼住水路。若能先定夷陵和南郡，或可说动鲁肃开城。"
			481:
				news = "涪水那批兵器已运到汉中。" if progress.has("shipment") else "汉中催了三回军械。成都东南那位铁匠，正为此事发愁。"
			482:
				news = _dispatches() if at_war else "方才守关的兄弟问我，家在江东，今后也能告假回去了吧？"
			483:
				if at_war:
					news = _river_report()
				else:
					news = "柴桑下透了雨。早稻还有指望！" if progress.has("07B") else "柴桑还在闹旱。往西市走走，便知他们缺水缺得多厉害。"
		wu.quote("军士｜" + news)
		return true
	if code == "4E" and id == 349 and progress.has("shipment"):
		wu.quote("居民｜铁匠今天睡了个好觉。\n那批兵器终于送出去了。")
		return true
	if at_war and _seal_case(code, room, id):
		return true
	if _convoys(code, room, id, at_war):
		return true
	if _family(code, room, id):
		return true
	if _river(code, room, id):
		return true
	if code == "28" and id == 165 and wu.voyage.blockade():
		wu.quote("渔人｜我在柴桑渡见过那三艘船。西边那艘不装柴，船上只架了一面大鼓。")
		return true
	return false


func _river_report() -> String:
	if wu.voyage.blockade():
		return "黄盖听鼓发船。\n先截最西边的鼓船，\n我们就能抢先出手。"
	if Stage.convoy(progress):
		return "夹石道已通。车夫将三百辆粮车一齐赶过了山口。"
	if progress.has("ST"):
		return "东村西口有急报，太史慈截住了车队！"
	return "运米的车队到了柴桑城东的村子。夹石道险，须防伏兵。"


func _dispatches() -> String:
	if not progress.has("WL"):
		return "长沙有几条运米的船叫锦帆军截走了。往武陵村打听打听。"
	if not progress.has("CC"):
		return "天水的驿卒一路跑来报信，说马都叫人骗到陈仓去了。"
	return "驿马已归天水，粮船也回了长沙。今日总算有两件喜事。"


# 孙刘两家旧日通粮的印信可以说服鲁肃。听过船家往事，方能请人追查另一张手令。
func _seal_case(code: String, room: String, id: int) -> bool:
	if code == "16" and id == BOATMAN:
		if progress.has("seal"):
			progress.copy = true
			if progress.has("inquest") and not progress.has("verified"):
				wu.inquest.verify("书佐")
			elif progress.has("inquest"):
				wu.quote("书佐｜" + wu.inquest.lead())
			elif progress.has("03"):
				wu.quote("书佐｜这缺角的是孙权私印。\n魏军当年截下的吴船关牒，\n我已替你抄好。")
			else:
				wu.speak([["书佐", "印角缺了一点。\n不错，是孙权的私印！"], ["书佐", "当年魏军截下不少吴船关牒。我抄一份给你，去江夏请鲁肃放粮船过江。"]])
		else:
			progress.clerk = true
			wu.quote("书佐｜当年魏军截下的吴船关牒，有好些只剩半枚印。徐州东巷的刻印匠，或许还留着印样。")
	elif code == "18" and id == 94 and not progress.has("copy"):
		progress.veteran = true
		wu.quote("老卒｜徐州城东有两家紧挨着的民房。南边那家住着我兄长，孙家的印便是他刻的。")
	elif room == "02/25/16" and id == 218 and not progress.has("copy"):
		progress.engraver = true
		if not progress.has("seal"):
			wu.quote("刻印匠｜孙家的印样？\n我藏在北边那间屋的西北角了。\n进屋朝墙根的杂物查一查。")
		else:
			wu.quote("刻印匠｜那一点缺口，\n是我手一抖刻出来的。\n拿到冀州大殿，书佐一看便知。")
	elif code == "10" and id == 70 and progress.has("copy"):
		wu.quote("居民｜那位老书佐呀，\n隔着条街认不出自己的儿子，\n却能认出印上那么小的缺口。")
	else:
		return false
	return true


func investigate() -> bool:
	var cell := Vector2i(host.pos / 16.)
	var target := cell + Vector2i(host.facing[0])
	if wu.town.room_key() == "02/25/9" and not progress.has("06") and not progress.has("seal"):
		if target in [SEAL, SEAL + Vector2i.LEFT, SEAL + Vector2i.UP, SEAL + Vector2i.UP + Vector2i.LEFT]:
			progress.seal = true
			host.sfx.play(0x1d)
			var dest := "冀州的书佐或能认出。" if progress.has("03") else "可给鲁肃看，或去冀州核印。"
			wu.quote("旁白｜墙根的油纸里，\n包着一张孙家旧印样。\n" + dest)
			return true
	if ui.campaign.code == "57" and progress.has("shipment") and not progress.has("plans"):
		if cell == ROPE or target in [ROPE, ROPE + Vector2i.UP]:
			progress.plans = true
			host.sfx.play(0x1d)
			wu.quote("旁白｜石壁下露出一卷油纸，\n里面裹着黑龙枪的图纸。\n带去汉中大殿吧。")
			return true
	return false


func _convoys(code: String, room: String, id: int, at_war: bool) -> bool:
	if code == "6D" and id == ENVOY and room == "8F/5/5" and at_war:
		var order := "快把马赶走，回援柴桑！" if progress.has("02") or progress.has("05") else "马都备齐了？今夜便赶往南郡！"
		wu.speak([["丁奉", order], ["驿卒", "将军，\n他拿的渡书去年就作废了！"]], func(): wu.challenge("CC"))
	elif code == "9B" and id == GAN_NING and at_war and not progress.has("WL"):
		wu.speak([["甘宁", "船都藏在芦苇里了。\n你怎知我在此？"], ["军士", "甘将军，你腰间的铃铛，\n隔着江也听得见哪！"]], func(): wu.challenge("WL"))
	elif code == "R47-4" and id == 375 and progress.has("CC"):
		if can_claim("horse"):
			offer("horse", "茶商｜驿马都找回来了。\n只这匹赤兔马，\n谁也驯不了。将军可愿一试？")
		else:
			wu.quote("茶商｜驿马回来了。\n今早送茶的车，\n又赶上了头班船。")
	elif room == "45/23/22" and id == 218 and progress.has("WL"):
		if can_claim("bow"):
			offer("bow", "弓匠｜撑船那小子是我徒弟。他平安回来，这张李广弓便有了主人。将军，收下吧！")
		else:
			wu.quote("弓匠｜粮船靠岸了。\n我那学徒也跟着卸米去了。")
	elif (
		at_war
		and not progress.has("CC")
		and (
			(code == "8F" and id in [435, 437])
			or (code == "8E" and id == 429)
			or (code == "R47-4" and id == 375)
			or (code == "80" and id == 383)
		)
	):
		progress.courier = true
		var news := "丁奉骗走天水的驿马，藏在陈仓西北仓库。"
		if not progress.has("02"):
			news += "截住他，南郡便少一员援将！"
		wu.quote(("茶商｜" if code == "R47-4" else "驿卒｜") + news)
	elif (
		at_war
		and not progress.has("WL")
		and (
			(code == "45" and id == 289)
			or (code == "46" and id == 292)
			or (code == "47" and id == 305)
			or (code == "43" and id == 278)
			or (code == "9B" and id == 488)
			or (room == "45/23/22" and id == 218)
		)
	):
		progress.bells = true
		var news := "藏粮船的地方，就在村东头。仔细听，有铃声！" if code == "9B" else "武陵城东北有个武陵村。甘宁把粮船藏在村东头了！"
		if not progress.has("05"):
			news += "拦住他，柴桑便少一员守将！"
		wu.quote(("弓匠｜" if room == "45/23/22" else "船户｜") + news)
	else:
		return false
	return true


func _family(code: String, room: String, id: int) -> bool:
	if code == "39" and id == MOTHER:
		wu.quote("绣娘｜比我走时高了两寸。\n这件褂子，\n又得把袖口放长些了。" if progress.has("reunion") else "绣娘｜我还没喊他，他就把绣着燕子的袖子举起来了。将军，你也瞧瞧！")
	elif code == "39" and id == CHILD:
		# 曾有一版只记了母子团聚。老记录也可以回来领取当时未发的谢礼。
		if (progress.has("found_mother") or progress.has("reunion")) and can_claim("reunion"):
			offer("reunion", "孩子｜将军，我娘回来了！\n她说你在外头打仗，\n这块金仙石，比留在家里有用。")
		elif progress.has("reunion"):
			wu.quote("孩子｜我在跟娘学织布。\n等我学会了，先给将军织一匹！")
		elif progress.has("found_mother"):
			wu.quote("孩子｜娘回来了！你看，\n她还认得我袖口的燕子。", func(): progress.reunion = true)
		else:
			progress.lost_child = true
			wu.quote("孩子｜我跟娘在江夏走散了。你见过她么？她在我袖子上绣了两只燕子，一大一小。")
	elif code in ["23", "24", "25"] and id in [145, 148, 155] and not progress.has("found_mother"):
		progress.weaver = true
		wu.quote("织户｜会绣燕子的那位大嫂，\n去了新野东北的布庄。\n听说她还在找孩子。")
	elif room == WEAVER and id == MOTHER:
		if not progress.has("lost_child"):
			wu.quote("绣娘｜我儿袖口绣着一对燕子。\n听说襄阳城南有个找娘的孩子，\n我这就去看看！", _leave_shop)
		else:
			wu.quote("绣娘｜袖口绣了燕子，\n一大一小？那是我儿！\n劳烦让一让，我这就去襄阳！", _leave_shop)
	else:
		return false
	return true


func _leave_shop():
	progress.found_mother = true
	var walk = ui.campaign.walk_scene
	walk.start()
	walk.passage(host, [[MOTHER, Vector2i(4, 14), "D"]])
	wu.play_resident_walk(wu.town.remove.bind(MOTHER))


func _river(code: String, room: String, id: int) -> bool:
	if room == "4E/25/37" and id == 218 and not progress.has("shipment"):
		progress.smith = true
		wu.quote("铁匠｜黑龙枪都打好了，运枪的船却困在涪水。涪水城南有个水工，他知道河坝开闸的次序。")
	elif room == "4B/17/20" and id == 218 and not progress.has("shipment"):
		progress.smith = true
		wu.quote("水工｜别看河坝有三道闸。\n先迎落日，再迎朝阳，\n末了那道自会开。")
	elif code == "57" and id == 373:
		if progress.has("spear"):
			wu.quote("守闸人｜河道通了，\n山里的米也能顺水运出去了。")
		elif progress.has("plans"):
			wu.quote("守闸人｜枪送去了，\n图纸也有了。\n快到汉中大殿找督运官吧。")
		elif progress.has("shipment"):
			# 旧记录开过闸但未拾图，原石壁仍可调查，也能直接向守闸人取回。
			progress.plans = true
			wu.quote("守闸人｜开闸冲出的图纸我收好了。带去汉中大殿吧。")
		else:
			progress.smith = true
			wu.speak([["守闸人", "三道闸，先开哪一道？\n涪水南街的水工知道。"]], func(): sluices([]))
	elif code == "94" and id == BOATMAN and not progress.has("spear"):
		if progress.has("plans"):
			if not can_claim("spear"):
				wu.quote("督运官｜黑龙枪的图纸收到了。\n往后军中也能修这杆枪了。", func(): progress.spear = true)
			else:
				offer("spear", "督运官｜接缝和图纸对上了。\n这杆黑龙枪交给你。")
		elif progress.has("shipment"):
			wu.quote("督运官｜枪到了。\n装枪头还缺张图，\n去河坝问问守闸人。")
		else:
			wu.quote("督运官｜成都东南的铁匠说，\n涪水的闸开了，枪就能送来。")
	else:
		return false
	return true


func sluices(order: Array):
	var names := ["西闸", "中闸", "东闸"]
	var left := names.filter(func(s): return s not in order)
	ui.field.start()
	ui.field.go(
		"shop",
		"开闸",
		left,
		func(i):
			ui.field.close()
			order.append(left[i])
			if order.size() < 2:
				sluices(order)
			elif order != ["西闸", "东闸"]:
				wu.quote("守闸人｜快关上，水倒灌了！\n想想看，太阳从哪边落山？")
			else:
				progress.shipment = true
				progress.plans = true
				host.sfx.play(host.sfx.TRAVEL)
				wu.quote("守闸人｜听，中闸也开了！\n船上漏下这卷黑龙枪图纸，\n烦将军捎到汉中大殿去。"),
		{
			"greeting": "守闸人：先开哪一道？" if order.is_empty() else "守闸人：%s开了。下一道呢？" % order[0],
			"cancel": ui.field.close
		}
	)


# 旧版赠品沿用原领取键。reunion 同时表示团聚，只有拾取记录能证明领过谢礼。
func can_claim(key: String) -> bool:
	if key != "reunion" and progress.has(key):
		return false
	return not ui.field.s.found.has("wu_" + key) and not ui.field.army.received_before(GIFTS[key])


func offer(key: String, words: String):
	wu.quote(words, _claim.bind(key))


func _claim(key: String):
	if can_claim(key):
		progress[key] = true
		ui.field.receive_treasure("wu_" + key, GIFTS[key])


# 等本场战利品落袋，再决定是否指路，避免刚掉落李广弓就叫人再去领弓。
func reward_notice(battle: String):
	if battle == "CC" and can_claim("horse"):
		wu.quote("驿卒｜天水东街的茶商，\n替将军留了一匹好马。")
	elif battle == "WL" and can_claim("bow"):
		wu.quote("军士｜长沙东南的弓匠，\n想当面谢你。")
