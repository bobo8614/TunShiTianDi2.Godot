extends RefCounted
## 存档兼容规则集中在这里。迁移只操作本次读取的副本，保存时仍使用同一版本号。
const TILE_SIZE := 16
const HU_LETTER := 0x70


# 在切换当前队伍之前校验整条路线，避免读到一半才发现地图坐标不合法。
# 存档列表、轮换备份和写入时只校验，正式读取时才把旧坐标写回副本。
static func prepare_route(host, record: Dictionary, apply := true) -> bool:
	var previous := ""
	for point in record.trail + [record.at]:
		# 只改从陈仓进入的大殿。南安和长安仍然共用 $96。
		var code: String = "95" if previous == "8F" and point[0] == "96" else point[0]
		previous = code
		var entry: Dictionary = host.maps[host.by_code[code]]
		var x: int = point[1]
		if code == "67":
			var old_origin = record.get("maze_origin", 224)
			if not old_origin is int or old_origin not in [176, 224]:
				return false
			x += (old_origin - int(entry.origin[0])) * TILE_SIZE
		var shape: Vector2i = host.map_library.images.image(entry.grid).get_size()
		if x < 8 or x >= shape.x * TILE_SIZE or point[2] >= shape.y * TILE_SIZE:
			return false
		if apply:
			point[0] = code
			point[1] = x
	return true


# 旧版记录门前一格。只有反推到通往同一房间的门，才把返回点移到门上。
static func history_entry(host, point: Array, next_code: String, index: int, retreat: Array) -> Array:
	var map_index: int = host.by_code[point[0]]
	var origin: Array = host.maps[map_index].origin
	var position := Vector2(point[1], point[2])
	var facing := Vector2(point[3], point[4])
	var world := Vector2i(position / TILE_SIZE) + Vector2i(origin[0], origin[1])
	var on_door: bool = host.doors.has(world)
	var link: Array = host.doors.get(world - Vector2i(facing), [])
	if not on_door and not link.is_empty() and link[2] == next_code and int(link[5]) == 0:
		position -= facing * TILE_SIZE
	var entry := [map_index, position, facing]
	if map_index < 2 and not on_door:
		_append_retreat(host, entry, world, next_code, index, retreat)
	return entry


# 有多个相邻出入口时只能使用存档中明确记录的撤退方向。
static func _append_retreat(
	host, entry: Array, world: Vector2i, next_code: String, index: int, retreat: Array
) -> void:
	var positions := []
	for direction: Vector2 in host.DOOR_FACING:
		if not retreat.is_empty() and retreat[0] == index and direction != Vector2(retreat[1], retreat[2]):
			continue
		var door: Array = host.doors.get(world + Vector2i(direction), [])
		if not door.is_empty() and int(door[5]) != 0 and door[2] == next_code:
			positions.append(entry[1] + direction * TILE_SIZE)
	if positions.size() == 1:
		entry.append(positions.front())


# 返回 true 时应从关羽离府前的房间续接。保留进度修正前的阶段来判定关口朝向。
static func restore_story(army, story, record: Dictionary, stage: int) -> bool:
	var flags: Dictionary = army.state.flags
	var restart_room := false
	if army.state.chapter <= 2 and flags.has("chapter_one") and not flags.has("chapter_two"):
		army.state.chapter = 1
	if army.state.chapter >= 2:
		_restore_baima_gear(army, story, stage)
	if army.state.chapter == 2:
		_restore_chen_deng(army.state, story, stage)
		restart_room = _restore_escort(story, flags, stage, record.at)
	army.remember_gifts()
	# 平魏前保留关羽离府的旧档补发。通关记录若确实没领过赤兔马，留给天水支线。
	if not flags.get("end_done", false) and (
		army.state.chapter > 2 or (army.state.chapter == 2 and stage >= story.Two.Step.SLUICE)
	):
		army.grant_red_hare()
	if army.state.chapter == 2:
		_restore_passes(army.state, story, stage, record.at[0])
	_restore_xingyang_door(story, record)
	# 旧版只凭 bow_found 也能交弓。若只留下开箱记录，允许回西洞重取，
	# 绝不把同名武器转成信物，也不在招募完成后补发。
	if (
		army.state.chapter == 5
		and flags.get("bow_found", false)
		and not flags.get("huangzhong_done", false)
		and not army.state.members.has("70")
		and not story.roster.carries(story.Five.OFFERING_BOW)
	):
		army.state.found.erase("258,1609")
	# 越隽开门与入城是同一段演出。旧档战败后残留的开门标志不能绕过新一轮先锋判定。
	if army.state.chapter == 6 and record.at[0] in ["00", "01"] and not flags.get("done_78", false):
		flags.erase("jiang_gate")
	if flags.get("pass_received", false):
		army.state.found["490,713@22"] = true
	return restart_room


# 旧版缺席取胜后，复活客将也无法再触发收兵。只补这次退场，沿用正常的行装交接。
# 仅有首胜记录且客将健在的更早存档，仍可回白马坡接神秘人演出。
static func resume_baima_retreat(story) -> bool:
	if story.chapter != 2 or story.step != story.Two.Step.AUDIENCE or story.view != "liu":
		return false
	var state: Dictionary = story.field.s
	if not story.Two.won(state.flags, 8):
		return false
	for id in [32, 33]:
		if not state.members.has(str(id)):
			continue
		if state.flags.get("baima_guest_down_at_win", false) or not story.field.army.standing(id):
			story.baima_retreat()
			return true
	return false


# 旧版路昭退场后，行装仍封存在 240。只迁移存档中确有的物品，
# 不从图鉴、武将表或开局数据补发已经还给队伍的行装。
static func _restore_baima_gear(army, story, stage: int) -> void:
	var state: Dictionary = army.state
	var left: Dictionary = state.flags.get("left_gear", {})
	if not left.has("240") or state.members.has("240"):
		return
	if state.flags.get("wen_fallen", false) or state.chapter > 2 or stage > story.Two.Step.AUDIENCE:
		# 白马坡已经结束，旧存档里未交接的路昭行装解封到辎重。刘备此时可能不在队中。
		for row in left["240"]:
			army.stash(row[0], row[1])
		left.erase("240")
		return
	if stage != story.Two.Step.AUDIENCE:
		return
	var id := 32 if state.members.has("32") else (33 if state.members.has("33") else 0)
	if not id:
		if state.flags.get("yan_fallen", false) and not left.has("32"):
			left["32"] = left["240"]
			left.erase("240")
		return
	var rows: Array = left["240"]
	left.erase("240")
	# 旧档里玩家后来穿上的装备优先。宝物与随身道具共享容量。
	for row in rows:
		var k: int = row[0]
		if row[2]:
			var slot: int = row[3] if row.size() == 4 else army.slot(k)
			if slot >= 0 and not army.worn(id, slot) and not army.wear_error(id, k, army.gear(id), slot):
				army.loadout(id).append(army.wear_row(k, slot))
				continue
			army.stash(k, row[1])
		else:
			var count := mini(row[1], army.carry_capacity(id, k))
			for i in count:
				army.give(army.bag(id), k, army.LIMIT, true)
			if count < row[1]:
				army.stash(k, row[1] - count)


# 旧版进入冀州殿时把陈登随关张撤走。必须有留下的行装，才可判定为误撤。
static func _restore_chen_deng(state: Dictionary, story, stage: int) -> void:
	if stage != story.Two.Step.AUDIENCE or story.view != "liu":
		return
	if state.members.has("7") or not state.flags.get("left_gear", {}).has("7"):
		return
	story.roster.join(7)
	var order: Array = state.order
	if 7 in order:
		order.erase(7)
		order.insert(order.find(1) + 1, 7)


static func _restore_escort(story, flags: Dictionary, stage: int, point: Array) -> bool:
	if flags.get("chapter_two_view", "") != "guan" or flags.get("guan_room_started", false):
		return false
	flags.guan_room_started = true
	if stage == story.Two.Step.GUAN_LEAVE:
		return true
	if stage >= story.Two.Step.SLUICE and stage <= story.Two.Step.GUANDING:
		story.roster.join(story.Two.LADY)
		if stage == story.Two.Step.FERRY and point[0] == "00" and point[2] < 80 * TILE_SIZE:
			flags.mengjin_crossed = true
		if story.roster.carries(HU_LETTER):
			flags.hu_letter = true
	return false


static func _restore_passes(state: Dictionary, story, stage: int, code: String) -> void:
	var flags: Dictionary = state.flags
	# 寺内的旧档不会重新触发邀请入室的事件。
	if stage == story.Two.Step.LUO_PASS and code in ["1A", "S41-18"]:
		flags.temple_invited = true
	# 旧档可能已是废墟却仍在等胡班开门。只校正进度，不补记战果、不替玩家交信。
	if stage == story.Two.Step.XINGYANG and story.view == "guan" and story.Two.inn_burned(flags):
		flags.chapter_two = story.Two.Step.QIN_QI
	if story.roster.carries(HU_LETTER):
		flags.hu_letter = true
	if story.Two.won(flags, 18) or stage == story.Two.Step.COMPLETE:
		flags.yuan_permission = true
		if stage == story.Two.Step.ESCAPE:
			flags.chapter_two = story.Two.Step.COMPLETE
	if stage == story.Two.Step.GUANDING and not state.members.has("3") and story.Two.won(flags, 17):
		flags.chapter_two = story.Two.Step.GUCHENG
	if code != "10":
		flags.erase("ji_gate_open")


# 旧版仍能从废墟进屋。在记录副本上退回原门前一格，保留关口到大地图的回程。
static func _restore_xingyang_door(story, record: Dictionary) -> void:
	var inside: bool = (
		record.at[0] in ["1F", "14", "S45-12"]
		and not record.trail.is_empty()
		and record.trail.back()[0] == "1B"
	)
	if record.at[0] != "1B" and not inside:
		return
	if not story.host.story_pages.mask(story, "1B"):
		return
	if inside:
		record.at = record.trail.pop_back()
	var cell := Vector2i(record.at[1], record.at[2]) / TILE_SIZE
	if cell in [Vector2i(5, 4), Vector2i(9, 12), Vector2i(9, 17)]:
		record.at[2] += TILE_SIZE
		record.at[3] = 0
		record.at[4] = 1


# 第四、五章旧档可能在地图洞的守将背后，只把实际被封住的队伍移回门外。
static func move_out_of_sealed_room(host, chapter: int) -> void:
	var cell := Vector2i(host.pos / TILE_SIZE)
	var guard = host.people.by_role(75)
	if chapter < 6 and guard and guard.id == 372 and cell.x >= 20 and cell.x <= 25 and cell.y <= 7:
		host.pos = Vector2(23.5, 8.5) * TILE_SIZE
