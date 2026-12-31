extends RefCounted
## 1.0.5 及以前的伐吴记录单独轮换。只在读档副本上接续，覆盖存档时走原有的备份流程。
const Wu = preload("res://game/wu/wu_stages.gd")
const Army = preload("res://game/state/army.gd")
const GUESTS := [43, 228, 229, 233, 234, 235, 236, 238, 239]
const ROADS := {
	"hall": 1, "luoyang": 1, "mengjin": 1, "yiling": 1, "nanjun": 2, "fan": 3,
	"jiangxia": 3, "chibi": 4, "chaisang": 5, "dongcun": 6, "east_in": 6,
	"east_guard": 7, "east_back": 8, "huichai": 8, "homeward": 9
}
# 旧版的地图栈是出征前的栈。根据实际行军段还原本城的回程门，不能直接沿用。
const DOORS := {
	"9A": ["8C", 23, 9], "8C": ["00", 287, 121], "41": ["00", 189, 262],
	"42": ["00", 247, 247], "38": ["00", 247, 202], "37": ["00", 311, 228],
	"26": ["00", 360, 222], "3A": ["37", 22, 8]
}
const TOWNS := [
	[], ["41", 9, 28], ["42", 17, 28], ["38", 15, 28], ["00", 245, 209],
	["37", 24, 43], ["26", 16, 7], ["26", 21, 7], ["3A", 7, 29], ["37", 24, 43]
]
const BANKS := {
	"mengjin": [287, 122], "yiling": [196, 259], "nanjun": [189, 263], "fan": [247, 248],
	"jiangxia": [245, 209], "chibi": [245, 209], "chaisang": [304, 218], "dongcun": [311, 229],
	"huichai": [360, 223], "homeward": [311, 229]
}


static func resume(records, file: String, saved: Dictionary) -> Dictionary:
	if saved.is_empty() or not Wu.complete(saved.state) or saved.state.flags.has("wu"):
		return saved
	var paths := [file + ".wu.b", file + ".wu.a"]
	if not FileAccess.file_exists(paths[0]) and not FileAccess.file_exists(paths[1]):
		return saved
	# 外层备份提示在算来源时还未加上。只接受同槽且来源正文相同的节点。
	var source := JSON.stringify(saved).sha256_text()
	var latest := 0
	var result := saved
	for part in 2:
		var entry: Dictionary = records.read_document(paths[part]).get("data", {})
		if entry.get("version") not in [1, 2] or entry.get("source") != source:
			continue
		if not entry.get("serial") is int or entry.serial <= latest or entry.serial % 2 != part:
			continue
		var data = entry.get("data")
		if not data is Dictionary or not _valid(records, data, entry.version):
			continue
		var record: Dictionary = data.party
		record.state.flags.wu = _progress(data)
		record.state.flags.erase("deferred_wu")
		_position(records.host, record, data)
		if records.valid(record):
			latest = entry.serial
			result = record
	return result


static func _valid(records, d: Dictionary, version: int) -> bool:
	for key in ["won", "stage", "clues"]:
		if not d.get(key) is int:
			return false
	if not d.get("victory") is bool or not d.get("rain") is bool:
		return false
	if d.won < 0 or d.won > (6 if version == 1 else 8) or d.stage < 1 or d.stage > d.won + 1:
		return false
	if d.victory and d.stage > d.won:
		return false
	# 初版没有石亭、夹石两战。只换算抵达位置，不能替玩家补记战果。
	if version == 1:
		if d.won == 6:
			d.won = 8
		if d.stage >= 6:
			d.stage += 2
		d.intel = 0
		d.oath = false
		d.get_or_add("road", "")
	if not d.get("intel") is int or d.intel not in range(4) or not d.get("oath") is bool:
		return false
	if d.clues not in range(4) or (d.clues and d.won < 8) or (d.rain and d.clues != 3):
		return false
	if not d.get("road") is String or (d.road and (d.victory or ROADS.get(d.road) != d.stage)):
		return false
	if not d.get("seen") is Array or d.seen.size() > 14 or not d.seen.all(func(k): return k is String):
		return false
	var cell = d.get("cell")
	if not cell is Array or cell.size() not in [0, 4] or not cell.all(func(k): return k is int):
		return false
	if cell.size() == 4 and (
		cell[0] not in range(448) or cell[1] not in range(360)
		or cell[2] not in [-1, 0, 1] or cell[3] not in [-1, 0, 1] or absi(cell[2]) + absi(cell[3]) != 1
	):
		return false
	if not records.valid(d.get("party")) or not Wu.complete(d.party.state) or d.party.state.flags.has("wu"):
		return false
	for id in d.party.state.order:
		if id in GUESTS or id == Army.LADY:
			return false
	return true


static func _progress(d: Dictionary) -> Dictionary:
	var p := Wu.START.duplicate(true)
	p.seen = d.seen
	p.clues = d.clues
	p.intel = d.intel
	for i in mini(5, d.won):
		p["%02d" % (i + 1)] = true
	if d.oath:
		p.oath = true
		if d.won >= 6:
			p.ST = true
		if d.won >= 7 and not Wu.warned(p):
			p.JS = true
	if d.won == 8:
		p["06"] = true
		# 旧市也允许不求雨就离开。只有完成返程的旧节点才标记复命。
		if d.stage == 9 and not d.road and d.cell == [24, 43, 0, -1]:
			p.reported = true
	if d.rain:
		p["07A"] = true
		p["07B"] = true
	return p


static func _position(host, record: Dictionary, d: Dictionary) -> void:
	var road: String = d.road
	var site: Array = TOWNS[d.stage]
	var cell: Array = d.cell
	if road == "hall":
		site = ["9A", 7, 6]
	elif road == "luoyang":
		site = ["8C", 23, 10]
	elif road in ["east_in", "east_guard", "east_back"]:
		site = ["26", 16, 7]
	elif BANKS.has(road):
		site = ["00", BANKS[road][0], BANKS[road][1]]
	elif d.stage == 4:
		# 旧版自动航线没有可复用的水上坐标。由江夏渡或柴桑渡继续操船。
		site = ["00", 304, 218] if d.victory else ["00", 245, 209]
		cell = []
	elif not d.victory and d.stage in [1, 3, 5]:
		site = {1: ["00", 196, 259], 3: ["00", 247, 203], 5: ["00", 311, 229]}[d.stage]
		cell = []
	var code: String = site[0]
	var entry: Dictionary = host.maps[host.by_code[code]]
	var grid: Image = host.map_library.images.image(entry.grid)
	var point := Vector2i(site[1], site[2])
	var face := Vector2i.UP
	if cell.size() == 4:
		var old := Vector2i(cell[0], cell[1])
		if grid and Rect2i(Vector2i.ZERO, grid.get_size()).has_point(old) and grid.get_pixelv(old).g8 < 8:
			point = old
			face = Vector2i(cell[2], cell[3])
	record.erase("retreat")
	record.erase("visit")
	record.erase("canal")
	record.at = [code, point.x * 16 + 8, point.y * 16 + 8, face.x, face.y]
	record.trail = []
	record.state.flags.recovery = {"41": 12, "42": 13, "38": 9, "37": 10, "3A": 10, "26": 10}.get(code, 4)
	while DOORS.has(code):
		var gate: Array = DOORS[code]
		record.trail.push_front([gate[0], gate[1] * 16 + 8, gate[2] * 16 + 8, 0, 1])
		code = gate[0]
