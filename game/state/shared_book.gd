extends RefCounted
## 共享图鉴只保留已收录的武将快照。绝不把收藏写回队伍、剧情标记或物品栏。
const Book = preload("res://game/state/enemy_book.gd")
const Army = preload("res://game/state/army.gd")
const FILE := "collection.dat"
var folder := ""
var data: Dictionary
var _enemies := {}
var dirty := false


func valid(value, records) -> bool:
	if not value is Dictionary or value.get("version") != 1:
		return false
	return Book.valid(value.get("enemy_book")) and records.valid_allies(value.get("ally_book"), true)


func load_folder(records):
	if folder == records.folder:
		return
	folder = records.folder
	dirty = false
	var file: String = records.collection_path()
	data = records.parse(file, true)
	if data.is_empty():
		data = records.parse(file + ".bak", true)
		dirty = not data.is_empty()
	if data.is_empty():
		data = {"version": 1, "enemy_book": [], "ally_book": {}}
	_enemies.clear()
	for row in data.enemy_book:
		_enemies[records.army.who(row.id)] = row
	flush(records)


func _merge_allies(records, state: Dictionary) -> void:
	var allies: Dictionary = data.ally_book
	var entries := Book.ally_entries(state, Book.waiting_members(state))
	for key in entries:
		if not key is String or not Book.recruitable(int(key), entries[key]):
			continue
		var entry = entries[key]
		if not entry is Dictionary or entry.is_empty():
			continue
		var level = entry.get("level", state.level)
		var tp = entry.get("tp", state.tp)
		if not level is int or level < 1 or level > 99 or not tp is int or tp < 0 or tp > 255:
			continue
		var old: Dictionary = allies.get(key, {})
		if old.get("level", 0) > level:
			continue
		var wear = entry.get("wear", [])
		var snapshot := {
			"level": level,
			"tp": tp,
			"wear": wear,
			"guest": bool(entry.get("guest", int(key) in Book.Rules.LU and state.flags.has("vanguard"))),
			"adopted": key == "9" and state.flags.get("guan_ping_adopted", false)
		}
		if entry.get("surrendered", false):
			snapshot.surrendered = true
		if old != snapshot and records.valid_wear(wear, int(key)):
			snapshot.wear = wear.duplicate(true)
			allies[key] = snapshot
			dirty = true


func _merge_enemies(army, recent: Array) -> void:
	# 战后只更新本次胜场。读档或打开图鉴时合并当前进度，只取更高的胜场数。
	var battle := not recent.is_empty()
	var rows: Array = recent if battle else army.state.get("enemy_book", [])
	var changed := false
	for row in rows:
		var title: String = army.who(row.id)
		var prior: Dictionary = _enemies.get(title, {})
		var wins: int = prior.get("wins", 0)
		if battle:
			wins += 1
		elif wins >= row.wins:
			continue
		var snapshot: Dictionary = row.duplicate(true)
		snapshot.wins = maxi(wins, row.wins)
		_enemies[title] = snapshot
		changed = true
	if changed:
		data.enemy_book = _enemies.values()
		dirty = true


func flush(records):
	if not dirty:
		return
	if records.store_file(folder.path_join(FILE), data, true):
		dirty = false
	else:
		push_warning("共享图鉴暂未写入，下次更新时重试")


func capture(records, recent: Array = []):
	load_folder(records)
	_merge_allies(records, records.army.state)
	_merge_enemies(records.army, recent)
	flush(records)


func collection(records, playing: bool) -> Array:
	if playing:
		capture(records)
	else:
		load_folder(records)
	# 借用只读武将数据库计算图鉴数值，首页不创建游戏进度，也不借用预览队伍。
	var view := Army.new()
	view.db = records.army.db
	view.state = {
		"chapter": 1,
		"flags": {"guan_ping_adopted": data.ally_book.get("9", {}).get("adopted", false)},
		"members": {},
		"order": [],
		"level": 1,
		"tp": 0,
		"enemy_book": data.enemy_book,
		"ally_book": data.ally_book
	}
	return Book.collection(view, records.army if playing else null, true)
