extends "res://tools/support/wu_journey.gd"
## 仅用隔离的通关档生成旧节点。验证来源、轮换、分支、回程和二次存读，不读玩家目录。
var parent: Dictionary
var base: Dictionary
var older: Dictionary
var newer: Dictionary


func node(version: int, serial: int, won: int, stage: int, road := "") -> Dictionary:
	var entry := {
		"version": version, "serial": serial, "source": JSON.stringify(parent).sha256_text(),
		"data": {
			"won": won, "stage": stage, "road": road, "victory": false, "clues": 0, "rain": false,
			"cell": [], "seen": ["lu"], "party": parent.duplicate(true)
		}
	}
	if version == 2:
		entry.data.oath = won >= 6
		entry.data.intel = 0
	return entry


func put(entry: Dictionary, name: String):
	check(records.write_document(records.path(1) + ".wu." + name, entry), "旧节点写入 " + name)


func load_point(entry: Dictionary, scene: String):
	put(entry, "a")
	check(records.restore(1), "接续东征 " + scene)
	check(wu.active and code() == scene, "落脚点 " + where())
	check(host.tile_flag(cell()) in range(8) and not host.people.occupied(host.pos), "落脚格 " + where())
	if wu.active:
		reload_here(2)


func branches():
	var battle := node(2, 5, 7, 8)
	battle.data.intel = 3
	load_point(battle, "3A")
	check(wu.progress.has("ST") and not wu.progress.has("JS") and Stage.convoy(wu.progress), "传令免战")
	leave()
	check(code() == "37", "柴桑殿外")
	leave()
	check(code() in ["00", "01"], "柴桑出城")
	battle.data.intel = 2
	load_point(battle, "3A")
	check(wu.progress.has("JS"), "夹石道胜利")
	var old := node(1, 5, 5, 6)
	old.data.erase("road")
	load_point(old, "3A")
	check(wu.progress.has("05") and not wu.progress.has("ST") and not wu.progress.has("06"), "初版抵达行宫")
	old = node(1, 5, 6, 7)
	old.data.clues = 3
	old.data.rain = true
	old.data.cell = [24, 43, 0, -1]
	load_point(old, "37")
	check(wu.roaming and wu.progress.has("07B") and not wu.progress.has("ST"), "初版求雨及复命")
	for test in [
		[0, 1, "hall", "9A"], [0, 1, "luoyang", "8C"], [0, 1, "mengjin", "00"], [0, 1, "yiling", "00"],
		[1, 2, "nanjun", "00"], [2, 3, "fan", "00"], [2, 3, "jiangxia", "00"], [3, 4, "chibi", "00"],
		[4, 5, "chaisang", "00"], [5, 6, "dongcun", "00"], [5, 6, "east_in", "26"],
		[6, 7, "east_guard", "26"], [7, 8, "east_back", "26"], [7, 8, "huichai", "00"], [8, 9, "homeward", "00"]
	]:
		load_point(node(2, 5, test[0], test[1], test[2]), test[3])
	for i in range(1, 10):
		var won := mini(i, 8)
		var town := node(2, 5, won, i)
		town.data.victory = i < 9
		var scene: String = ["", "41", "42", "38", "00", "37", "26", "26", "3A", "37"][i]
		load_point(town, scene)
		if scene != "00":
			leave()
			if scene == "3A":
				leave()
			check(code() in ["00", "01"], "回程 " + scene)


func run():
	ready_game()
	parent = records.read(1)
	parent.erase("difficulty")
	check(records.write_document(records.path(1), parent), "原通关档不含难度")
	base = parent.duplicate(true)
	older = node(2, 1, 2, 3, "jiangxia")
	older.data.cell = [245, 209, 0, 1]
	newer = node(2, 2, 5, 6, "east_in")
	newer.data.party.state.gold -= 10
	var file: String = records.path(1)
	var checksum := FileAccess.get_sha256(file)
	put(older, "a")
	put(newer, "b")
	check(records.read_summary(1).at[0] == "26", "预读正确节点")
	check(records.read_summary(1).difficulty == field.fight.Difficulty.EXPERT, "旧伐吴节点极难")
	check(records.read(1).state.gold == parent.state.gold - 10, "选择最新轮换档")
	check(FileAccess.get_sha256(file) == checksum, "不回写主档")
	var invalid := newer.duplicate(true)
	invalid.data.party.state.order = []
	put(invalid, "b")
	check(records.read(1).at == ["00", 3928, 3352, 0, 1], "损坏的新档回退")
	var damaged := FileAccess.open(file + ".wu.b", FileAccess.WRITE)
	damaged.store_string("incomplete")
	damaged.close()
	check(records.read(1).state.flags.wu.has("02"), "写入中断")
	invalid = newer.duplicate(true)
	invalid.source = "different"
	put(invalid, "b")
	check(records.read(1).state.gold == parent.state.gold, "拒绝他档")
	invalid = older.duplicate(true)
	invalid.serial = 2
	put(invalid, "a")
	check(records.read(1) == base, "轮换位不符")
	put(older, "a")
	check(records.write_document(file + ".bak", parent), "备份")
	damaged = FileAccess.open(file, FileAccess.WRITE)
	damaged.store_string("interrupted")
	damaged.close()
	var backup: Dictionary = records.read(1)
	check(backup.get("from_backup", false) and backup.state.flags.wu.has("02"), "用备份正文匹配")
	check(records.write_document(file, parent), "还原")
	branches()
	put(older, "a")
	put(newer, "b")
	var old_hash := FileAccess.get_sha256(file + ".wu.b")
	check(records.restore(1), "恢复")
	field.s.gold -= 100
	check(records.write(1) and records.restore(1), "普通存档覆盖本格")
	check(field.s.gold == base.state.gold - 110 and wu.active, "普通存档优先")
	check(FileAccess.get_sha256(file + ".wu.b") == old_hash, "保留旧节点")
	# 极短旧存档中有刘关张三位留守者，没有其他将领。
	field.army.reset()
	field.s.chapter = 6
	field.s.flags = {"chapter_six": Six.Step.COMPLETE, "end_done": true}
	var team: Array = field.s.order.duplicate()
	var gear: Dictionary = field.s.members.duplicate(true)
	check(records.write(3) and records.restore(3), "小队通关档")
	check(field.s.order == team and field.s.members == gear and records.write(4), "不可调空队伍")
	finish()
