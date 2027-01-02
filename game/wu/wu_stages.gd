extends RefCounted
## 东征沿用平魏后的章节、城镇和队伍。只有发生过的事进入本格的剧情标记。
const Six = preload("res://game/story/chapter_six.gd")
enum Intel { NONE, TIP, ORDER, SENT }
enum Water { NONE, CHANNEL, BOATS, FLOODED }
const WAVES := ["01", "02", "03", "04", "05", "ST", "JS", "06", "07A", "07B", "CC", "WL"]
const START := {"intel": Intel.NONE, "water": Water.NONE, "clues": 0, "seen": []}
const YILING_BANK := Vector2i(197, 259)
const JIANGXIA_GATE := Vector2i(247, 202)
const CHAISANG_GATE := Vector2i(311, 228)


static func complete(s: Dictionary) -> bool:
	return (
		s.get("chapter") == 6
		and s.get("flags") is Dictionary
		and s.flags.get("chapter_six") == Six.Step.COMPLETE
		and s.flags.get("end_done") == true
	)


static func valid(s: Dictionary) -> bool:
	if not s.flags.has("wu"):
		return true
	var p = s.flags.wu
	if not complete(s) or not p is Dictionary or not p.get("seen") is Array:
		return false
	for key in ["intel", "water", "clues"]:
		if not p.get(key) is int or p[key] < 0 or p[key] > 3:
			return false
	if not p.seen.all(func(k): return k is String):
		return false
	for key in p:
		if not START.has(key) and p[key] != true:
			return false
	if p.has("06") and not p.has("05"):
		return false
	if p.has("water_boats") and p.water != Water.FLOODED:
		return false
	if (p.has("boat_hint") or p.has("inquest")) and not p.has("02"):
		return false
	if p.has("verified") and (not p.has("inquest") or not has_record(p)):
		return false
	# 旧版听审存档没有追查和验印标记，仍按当时的证据及护粮记录读取。
	if p.has("trial") and (not p.has("06") or not convoy(p) or not evidence(p)):
		return false
	if p.has("banquet") and not p.has("03"):
		return false
	if p.has("JS") and (not p.has("ST") or warned(p)):
		return false
	if p.has("ST") and not p.has("oath"):
		return false
	if p.clues and not p.has("06"):
		return false
	if p.has("reported") and not p.has("06"):
		return false
	if p.has("07A") and (not p.has("06") or p.clues == 0):
		return false
	return not p.has("07B") or p.has("07A")


static func warned(p: Dictionary) -> bool:
	return p.intel == Intel.SENT


static func convoy(p: Dictionary) -> bool:
	return p.has("JS") or (p.has("ST") and warned(p))


static func has_record(p: Dictionary) -> bool:
	return p.has("03") or p.has("copy") or p.has("seal")


static func evidence(p: Dictionary) -> bool:
	return p.has("01") and p.has("02") and has_record(p)


static func can_testify(p: Dictionary) -> bool:
	return p.has("05") and p.has("verified") and p.has("inquest") and evidence(p) and convoy(p) and not p.has("06")


static func hint(p: Dictionary, departed: bool) -> String:
	if p.has("06"):
		if p.has("07A") and not p.has("07B"):
			return "柴桑池东寻于吉"
		if not p.has("reported"):
			return "回洛阳向刘备复命" if p.has("07B") else "回洛阳复命或柴桑访雨"
		if not p.has("07B"):
			return "柴桑西市访雨"
		return "南郡探亲" if not p.has("family") else "江东已定"
	if p.has("ST") and not convoy(p):
		return "柴桑东村西口救粮车"
	if p.has("oath") and not p.has("ST"):
		return "柴桑东村会周鲂"
	if p.has("05"):
		return "柴桑入殿或东村护粮" if not convoy(p) else "柴桑过北桥见孙权"
	if p.has("04") or p.has("ferried") or convoy(p):
		return "柴桑南门或城东村"
	if not p.has("01") and p.water > Water.NONE:
		return ["", "南郡借船或夷陵求雨", "夷陵东南开渠", "夷陵城东迎战陆逊"][p.water]
	if p.has("03"):
		return "江夏登船，东往柴桑"
	if p.has("02") and not p.has("01"):
		return "夷陵救火或江夏赴会"
	if p.has("01") and not p.has("02"):
		return "南郡查白衣客或往江夏"
	if p.has("02"):
		return "赴江夏或直取柴桑"
	return "夷陵会陆逊或江夏赴会" if departed else "孟津渡登船"


class Part:
	var ui
	var host:
		get:
			return ui.host
	var wu:
		get:
			return ui.wu
	var progress: Dictionary:
		get:
			return wu.progress
	var cast:
		get:
			return wu.cast
