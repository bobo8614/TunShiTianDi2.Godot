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
	match code:
		"02", "10", "16", "18", "20":
			if progress.has("copy") or progress.has("06"):
				return ""
			if progress.has("seal"):
				return "江夏出示印样或冀州核印"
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
	if code == "9A" and id in [480, 481, 482, 483] and not at_war:
		wu.quote(
			{
				480: "军士｜江东的图籍已送进宫了。",
				481: "军士｜涪水的闸放过船了，粮米可以直送汉中。" if progress.has("shipment") else "军士｜汉中还在等涪水的兵器。到成都问问铁匠吧。",
				482: "军士｜江夏来的布，今早才进洛阳。",
				483: "军士｜柴桑报了雨讯。百姓都忙着下田了。" if progress.has("07B") else "军士｜柴桑还在盼雨。西市百姓正到处找水。"
			}[id]
		)
		return true
	if code == "9A" and id in [480, 481, 482, 483] and at_war:
		wu.quote(
			{
				480: "军士｜放行牒上的印，冀州书佐已经验过了。" if progress.has("copy") else "军士｜冀州书佐认得孙家的私印。要查旧案，可去问他。",
				481: "军士｜涪水兵器已运到汉中。" if progress.has("shipment") else "军士｜涪水有批兵器等着放船。可去成都东南找铁匠。",
				482: _dispatches(),
				483: _river_report()
			}[id]
		)
		return true
	if code == "4E" and id == 349 and progress.has("shipment"):
		wu.quote("居民｜铁匠今天睡了个好觉。那批兵器终于送出去了。")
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
		return "军士｜黄盖听鼓放火船。先截最西边的鼓船，我们就能抢先出手。"
	return "军士｜柴桑西市接到粮车了。" if Stage.convoy(progress) else "军士｜柴桑东村的粮车还等着过夹石。"


func _dispatches() -> String:
	if not progress.has("WL"):
		return "军士｜长沙求援，说武陵出了锦帆贼。"
	if not progress.has("CC"):
		return "军士｜天水的驿马被人骗走了。听说往陈仓去了。"
	return "军士｜驿马和粮船都追回来了。"


# 不打江夏，也能凭印样请鲁肃开城或直接赴柴桑作证。
func _seal_case(code: String, room: String, id: int) -> bool:
	if code == "16" and id == BOATMAN:
		if progress.has("copy"):
			wu.quote("书佐｜印样和原牒都在你手里。船家若肯开口，旧案就有了凭据。")
		elif progress.has("seal"):
			progress.copy = true
			wu.speak([["书佐", "印角缺了一点，跟西门的放行牒分毫不差。"], ["书佐", "是孙权的私印。拿原牒去江夏赴席，或直接到柴桑作证吧。"]])
		else:
			progress.clerk = true
			wu.quote("书佐｜这张放行牒只剩半枚印。徐州东巷住着刻印匠，青州的老卒也认识他。")
	elif code == "18" and id == 94 and not progress.has("copy"):
		progress.veteran = true
		wu.quote("老卒｜徐州城东有两间民房。南边那间住着我兄长，孙家的印是他刻的。")
	elif room == "02/25/16" and id == 218 and not progress.has("copy"):
		progress.engraver = true
		wu.quote(
			"刻印匠｜我把印样塞在北边隔壁那屋的西北角。进屋面朝墙根的杂物，查一查。" if not progress.has("seal") else "刻印匠｜把印样交给江夏鲁肃，或到冀州大殿核印。"
		)
	elif code == "10" and id == 70 and progress.has("copy"):
		wu.quote("居民｜书佐说签发的人查到了。他眼睛花了，可那双手还稳得很。")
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
			wu.quote("旁白｜墙根压着一张旧印样。可给江夏鲁肃看，也可去冀州核印。")
			return true
	if ui.campaign.code == "57" and progress.has("shipment") and not progress.has("plans"):
		if cell == ROPE or target in [ROPE, ROPE + Vector2i.UP]:
			progress.plans = true
			host.sfx.play(0x1d)
			wu.quote("旁白｜石壁下露出一卷油纸，里面裹着黑龙枪的图纸。带去汉中大殿吧。")
			return true
	return false


func _convoys(code: String, room: String, id: int, at_war: bool) -> bool:
	if code == "6D" and id == ENVOY and room == "8F/5/5" and at_war:
		wu.speak([["丁奉", "这批驿马，征去南郡运米！"], ["驿卒", "他拿的是去年作废的渡书！"]], func(): wu.challenge("CC"))
	elif code == "9B" and id == GAN_NING and at_war and not progress.has("WL"):
		wu.speak([["甘宁", "芦苇里都找得到我？"], ["军士", "将军腰间的铃铛，隔岸都听得见。"]], func(): wu.challenge("WL"))
	elif code == "R47-4" and id == 375 and progress.has("CC"):
		if can_claim("horse"):
			offer("horse", "茶商｜驿马都回来了。这匹赤兔马，托将军照料了！")
		else:
			wu.quote("茶商｜驿马回来了。今早送茶的车，又赶上了头班船。")
	elif room == "45/23/22" and id == 218 and progress.has("WL"):
		if can_claim("bow"):
			offer("bow", "弓匠｜粮船都回来了。这张李广弓，请将军收下。")
		else:
			wu.quote("弓匠｜粮船靠岸了。我那学徒也跟着卸米去了。")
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
		wu.quote("驿卒｜丁奉拿假渡书骗走驿马，藏在陈仓西北仓库。" if progress.has("02") else "驿卒｜丁奉骗走驿马，藏在陈仓西北仓库。拦住他，南郡就少一军！")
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
		wu.quote("船户｜甘宁还扣着几条粮船，就在武陵村东头。" if progress.has("05") else "船户｜武陵城东北有座武陵村，甘宁就藏在村东头。截住粮船，柴桑就少一员守将！")
	else:
		return false
	return true


func _family(code: String, room: String, id: int) -> bool:
	if code == "39" and id == MOTHER:
		wu.quote("绣娘｜他又长高了，旧衣裳得放出两寸。" if progress.has("reunion") else "绣娘｜他认得我绣的燕子。将军，去问问他吧。")
	elif code == "39" and id == CHILD:
		# 曾有一版只记了母子团聚。老记录也可以回来领取当时未发的谢礼。
		if (progress.has("found_mother") or progress.has("reunion")) and can_claim("reunion"):
			offer("reunion", "孩子｜娘说多亏了你！这块金仙石，是她让我送来的。")
		elif progress.has("reunion"):
			wu.quote("孩子｜娘说等我长大了，就教我织布。")
		elif progress.has("found_mother"):
			wu.quote("孩子｜娘回来了！你看，她还认得我袖口的燕子。", func(): progress.reunion = true)
		else:
			progress.lost_child = true
			wu.quote("孩子｜娘跟着江夏的织户走散了。她会在袖口绣燕子。")
	elif code in ["23", "24", "25"] and id in [145, 148, 155] and not progress.has("found_mother"):
		progress.weaver = true
		wu.quote("织户｜会绣燕子的妇人？她在新野东北角最北边那家布庄，天天打听襄阳的孩子。")
	elif room == WEAVER and id == MOTHER:
		if not progress.has("lost_child"):
			wu.quote("绣娘｜我儿袖口绣着一对燕子。听说襄阳城南有个找娘的孩子，我这就去看看！", _leave_shop)
		else:
			wu.quote("绣娘｜燕子一大一小？那是我儿！我这就去襄阳。", _leave_shop)
	else:
		return false
	return true


func _leave_shop():
	progress.found_mother = true
	var walk = ui.campaign.walk_scene
	walk.start()
	walk.passage(host, [[MOTHER, Vector2i(4, 14), "D"]])
	if walk.paths.is_empty():
		wu.town.remove(MOTHER)
	else:
		wu.walking = true
		ui.change(ui.Mode.APPROACH)
	host.refresh()


func _river(code: String, room: String, id: int) -> bool:
	if room == "4E/25/37" and id == 218 and not progress.has("shipment"):
		progress.smith = true
		wu.quote("铁匠｜黑龙枪要从涪水送去汉中。问涪水城南的水工要开闸口诀，再去河坝。")
	elif room == "4B/17/20" and id == 218 and not progress.has("shipment"):
		progress.smith = true
		wu.quote("水工｜三道闸口，西、东、中。先迎落日，再迎朝阳，最后放中间的船。")
	elif code == "57" and id == 373:
		if progress.has("spear"):
			wu.quote("守闸人｜河道通了，山里的米也能顺水运出去了。")
		elif progress.has("plans"):
			wu.quote("守闸人｜枪送去了，图纸也有了。快到汉中大殿找督运官吧。")
		elif progress.has("shipment"):
			# 旧记录开过闸但未拾图，原石壁仍可调查，也能直接向守闸人取回。
			progress.plans = true
			wu.quote("守闸人｜开闸冲出的图纸我收好了。带去汉中大殿吧。")
		else:
			progress.smith = true
			wu.speak([["守闸人", "三道闸，先开哪一道？涪水南街的水工知道。"]], func(): sluices([]))
	elif code == "94" and id == BOATMAN and not progress.has("spear"):
		if progress.has("plans"):
			if not can_claim("spear"):
				wu.quote("督运官｜黑龙枪的图纸收到了。往后军中也能修这杆枪了。", func(): progress.spear = true)
			else:
				offer("spear", "督运官｜接缝和图纸对上了。这杆黑龙枪交给你。")
		elif progress.has("shipment"):
			wu.quote("督运官｜枪到了。装枪头还缺张图，去河坝问问守闸人。")
		else:
			wu.quote("督运官｜成都东南的铁匠说，涪水的闸开了，枪就能送来。")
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
				wu.quote("守闸人｜水倒灌了！都关上，再来。先迎落日，再迎朝阳。")
			else:
				progress.shipment = true
				progress.plans = true
				host.sfx.play(host.sfx.TRAVEL)
				wu.quote("守闸人｜中闸也开了！这卷黑龙枪图纸请收好，带去汉中大殿。"),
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
		wu.quote("驿卒｜天水东街的茶商，替将军留了一匹好马。")
	elif battle == "WL" and can_claim("bow"):
		wu.quote("军士｜长沙东南的弓匠，想当面谢你。")
