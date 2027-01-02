extends "res://game/wu/wu_stages.gd".Part
## 船家的旧事只在玩家追问后展开。军情、城门与护粮仍按战局各自推进。
const Stage = preload("res://game/wu/wu_stages.gd")


# 老妪头一次只报家信。再来追问时才有选择，谢绝后仍可回头。
func boatman():
	if progress.has("06"):
		homecoming()
		return
	if not progress.has("02"):
		if progress.has("05"):
			wu.quote("老妪｜儿子托人报了平安。可衙前卖米的还在打听我家的船。")
		else:
			wu.quote("老妪｜我儿和孙儿都叫吴军征去撑船了。衙前卖米的昨日还来问，渡口有几个人守着。")
		return
	if progress.has("inquest"):
		if progress.has("05"):
			wu.quote("老妪｜儿子捎信报了平安。\n他在柴桑西市等着，\n肯把那晚的事当面说清。")
		elif not progress.has("01"):
			wu.quote("老妪｜另一半渡牌收在吴军的旧箱里。听吴兵说，那批箱子都运去夷陵了。")
		else:
			wu.quote("老妪｜两半渡牌合得上。将军，\n见了我儿，叫他别再怕了。")
		return
	if not progress.has("boat_hint"):
		progress.boat_hint = true
		var news := "儿子托人报了平安。多谢将军救了他们父子！" if progress.has("05") else "将军，我儿和孙儿都在柴桑做船工，烦你照看。"
		wu.speak([["老妪", news], ["老妪", "当初我若不叫他去撑那趟夜船……唉，这话说来可就长了。"]])
		return
	wu.ask("细问当年那趟夜船的事？", _listen, wu.quote.bind("老妪｜将军军务在身，\n老婆子不耽搁你了。"))


func _listen():
	progress.inquest = true
	var lines := [
		["老妪", "那一晚，我儿从西门渡了三个带弓的人。天一亮，就传来孙策将军遇刺的消息。"],
		["诸葛亮", "孙伯符出猎遇刺……\n那三个弓手，\n莫非是许贡的门客？"],
		["老妪", "我儿也起了疑心。他留着半片渡牌，藏了这么多年，连亲儿子都没敢告诉。"]
	]
	if progress.has("01"):
		lines.append(["军士", "丞相，\n夷陵收来的渡牌里也有半片。\n您瞧，断口正好合上！"])
	else:
		lines.append(["老妪", "另半片该在吴军手里。\n收渡牌的那几口旧箱，\n陆逊带去夷陵了。"])
	if progress.has("copy"):
		lines.append(["诸葛亮", "冀州抄来的吴军文书里，\n还有几份旧渡牒。\n请子敬在柴桑辨认。"])
	elif progress.has("seal"):
		lines.append(["诸葛亮", "带徐州的印样去冀州找书佐，\n或在柴桑请子敬辨认。"])
	else:
		lines.append(["诸葛亮", "要查那夜是谁放的行，\n得问江夏府里的主簿。\n徐州城东也有位刻印的老师傅。"])
	wu.speak(lines)


# 既可查江夏原簿，也可由冀州核印。先取得凭据后听故事，可在柴桑补验。
func verify(who: String):
	var words: String
	if who == "江夏主簿":
		words = "找到了。孙将军出猎前一夜，西门放过弓手三名。押印的竟是二公子！"
	elif who == "书佐" or progress.has("copy"):
		words = "再看这张旧渡牒。\n出猎前夜，西门放过弓手三名。\n印记与通粮关牒上的一样！"
	elif progress.has("03"):
		words = "江夏交给你的簿册里有一页折了角。你看，西门，弓手三名。落的是仲谋的印。"
	else:
		words = "肃留着一份守门的手令。徐州印样上那个缺角，与令上丝毫不差。那夜放过弓手三名。"
	progress.verified = true
	var rows := [[who, words], ["诸葛亮", "是孙权的印。可是，\n他果真知道三人的来意么？"]]
	rows.append([who, lead()])
	wu.speak(rows)


func lead() -> String:
	if not progress.has("01"):
		return "先找齐两半渡牌。另一半在夷陵，陆逊军中。"
	if not progress.has("verified"):
		if Stage.has_record(progress):
			return "请柴桑的鲁肃辨一辨孙家的印。"
		return "去江夏府里查当夜的簿册，或往徐州城东寻刻印匠。"
	if not progress.has("05"):
		return "撑船的老人还在柴桑城内。须先过周泰这一关。"
	if not Stage.convoy(progress):
		if progress.has("ST"):
			return "太史慈堵住了夹石。村西口一通，护粮的父老便能进城作证。"
		return "船家怕牵连儿孙，不敢独自上殿。请先去城东村接应粮车，西市父老才能来陪他。"
	return "两半渡牌、印信都齐了。西市父老感念送粮之恩，愿陪船家上殿对证。"


func ask_su():
	if not progress.has("verified") and Stage.has_record(progress):
		verify("鲁肃")
	else:
		wu.quote("鲁肃｜" + lead())


func homecoming():
	if not progress.has("family"):
		progress.family = true
		var rows := [
			["老妪", "昨夜有人敲门，\n我还骂呢，\n谁这么晚了还来吵我？"],
			["老妪", "开门一看，是我儿！\n孙儿抱着一尾大鱼，\n说是头一网的，非要留给将军。"]
		]
		if progress.has("trial"):
			rows.append(["老妪", "我儿总算把心里的话说出来了。这一觉，直睡到日头照上床沿。"])
		wu.speak(rows)
	else:
		wu.quote("老妪｜又出船啦。\n这回他爹掌舵，他撒网。")
