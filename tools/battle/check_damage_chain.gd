extends SceneTree
## 核对伤害乘算、阵形修正和实际扣兵的输入输出。
const Party = preload("res://game/state/army.gd")
const Battle = preload("res://game/battle/battle.gd")
const PATH := "res://tools/fixtures/damage-chain.json"
var party := Party.new()
var b := TraceBattle.new()
var checks := 0
var failures := {}
var count := 0


class TraceBattle:
	extends Battle
	var ops := []
	var before_form := 0
	var before_final := 0
	var spread := 0
	var source_word := 0

	func mul(value: int, factor: int) -> int:
		var result := super(value, factor)
		ops.append([value, factor, result])
		return result

	func formation_damage(hit: int, side: int, own_slot: int, target_slot: int) -> int:
		before_form = hit
		return super(hit, side, own_slot, target_slot)

	func final_loss(side: int, hit: int, after_turn := false) -> int:
		before_final = hit
		return super(side, hit, after_turn)

	func rand(n: int) -> int:
		if n == (1 << 32):
			return source_word
		return spread if n == 32 else n - 1


func compare(kind: String, actual, expected, context: Array):
	checks += 1
	if actual == expected:
		return
	if not failures.has(kind):
		printerr("FAIL ", kind, " got ", actual, " expected ", expected, " ", context)
	failures[kind] = failures.get(kind, 0) + 1


func reset_units():
	b.sides = [[], []]
	for team in 2:
		for i in 5:
			b.sides[team].append(
				{
					"side": team,
					"slot": i,
					"id": 1,
					"status": {},
					"title": "TEST",
					"weaponId": 0,
					"hp": 100,
					"max_hp": 100,
					"guard": false,
					"crit": 0,
					"speed": 30
				}
			)


func strike(row: Array, kit: Dictionary = {}):
	var a: Array = row[0]
	var trace: Array = row[1]
	var side: int = a[0]
	var foe := 1 - side
	var u: Dictionary = b.sides[side][a[9]]
	var v: Dictionary = b.sides[side if a[19] else foe][a[10]]
	b.fixed = a[14]
	b.round_no = a[15]
	b.terrain = a[11]
	b.buffs[side] = {"form": a[7]}
	b.buffs[foe] = {"form": a[8]}
	if a[17]:
		b.buffs[0][42] = true
	if a[18]:
		b.buffs[foe][31] = true
	for actor in b.sides[0]:
		actor.status.clear()
	for actor in b.sides[1]:
		actor.status = {41: true} if a[16] & (1 << actor.slot) else {}
	party.state.level = a[1]
	if a[19] and not (a[16] & (1 << v.slot)):
		v.status[41] = true  # 己方武将的嘲骂位不能用来免除城防。
	u.id = a[20]
	u.weaponId = a[21]
	u.strength = a[3]
	u.hp = a[4]
	u.ap = a[2]
	v.ac = a[5]
	v.guard = bool(a[6])
	v.hp = a[22]
	v.max_hp = v.hp
	b.ops.clear()
	var value: int
	if kit.is_empty():
		# 各特殊战场的战前改值在 check_battle_work 中核验。此处从战前已写好的攻防开始。
		value = b.physical_work(u, v, a[12], a[13], u.ap, v.ac)
	else:
		if side:
			v.ac = kit.ac
		else:
			u.strength = kit.strength
			u.ap = kit.ap
		value = b.physical(u, v, a[12], a[13])
	compare("power", [b.ops[0][0], b.ops[0][2], b.ops[2][2]], [trace[0], trace[1], trace[3]], a)
	compare("pre-form", b.before_form, trace[8], a)
	compare("pre-final", b.before_final, trace[10], a)
	compare("damage", value, trace[11], a)
	compare("troops", maxi(0, v.hp - value), row[2], a)
	count += 1
	if a[19]:
		u.crit = 0
		b.spread = a[12]
		b.strikes.clear()
		var aimed := v
		if a[19] == 1:
			b.buffs[1].gate = 2
			aimed = b.sides[1][3]
			aimed.hp = 100
		else:
			u.status[37] = true
		b.strike(u, aimed, 0, true)
		compare("redirect", v.hp, row[2], a)
		if a[19] == 1:
			compare("reflected target", aimed.hp, 100, a)
	if not kit.is_empty() and not side:
		# 实际出手一击，与卡带 $FEED 截断兵损后的余兵比较。连击次数另验。
		u.crit = 0
		b.spread = a[12]
		b.strikes.clear()
		b.strike(u, v, 0, true)
		compare("deduct", v.hp, row[2], a)


func cast(row: Array):
	var a: Array = row[0]
	var draws: Array = row[1]
	var side: int = a[1]
	var k: int = a[0]
	var u: Dictionary = b.sides[side][1]
	var v: Dictionary = b.sides[1 - side][2]
	u.iq = a[3]
	v.iq = a[4]
	b.buffs[side] = {"form": a[5]}
	b.buffs[1 - side] = {"form": a[6]}
	b.fixed = a[7]
	b.terrain = a[8]
	v.id = a[9]
	b.round_no = a[10]
	b.source_word = a[2]
	var rate: int = b.hit_threshold(k, u.iq, v.iq, a[5], a[6])
	var dice := b.strategy_rolls(k, rate)
	for i in 3:
		if draws[i] >= 0:
			compare("spell roll " + str(i), dice[i], draws[i], a)
	var expected_hit: bool = row[2]
	if k == 35 and v.side == 0 and v.id in b.jp.noKill:
		# 原卡不分阵营，继续核对原记录。我方只要通过三次判定即可命中，未掷的骰为 -1。
		compare("FC assassination", b.hit_result(k, rate, u.iq, v.id, dice.x, dice.y, dice.z), row[2], a)
		expected_hit = draws[0] == 0 and draws[1] >= 0 and draws[1] < rate and draws[2] >= 0 and draws[2] < u.iq
	compare("spell hit", b.succeeds(u, v, k), expected_hit, a)
	if row[3].is_empty():
		return
	var expected: Array = row[3]
	b.source_word = a[15]
	b.spell_reflections = 0
	v.status = {46: true} if a[11] else {}
	if a[12]:
		b.buffs[1 - side][31] = true
	# 命中后按该阵位的一次实际策返、分摊和减策结果扣兵。
	for actor in [u, v]:
		actor.id = 1
		actor.hp = a[14]
		actor.max_hp = a[14]
	compare("spell variation", b.spell_variation(), expected[0], a)
	compare("spell damage", b.spell_damage(u, k, expected[0], a[13], a[14]), expected[1], a)
	b.spell_loss(u, v, k, a[13])
	compare(
		"spell troops",
		[u.hp, v.hp, b.spell_reflections],
		[expected[2], a[14], 1] if a[11] else [a[14], expected[2], 0],
		a
	)


func _initialize():
	party.setup()
	b.army = party
	b.rules = party.db.rules
	var reference := PATH
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--reference="):
			reference = arg.trim_prefix("--reference=")
	if not FileAccess.file_exists(reference):
		printerr("FAIL 缺少伤害计算样本")
		quit(1)
		return
	var data: Dictionary = party.integers(JSON.parse_string(FileAccess.get_file_as_string(reference)))
	reset_units()
	for row in data.gear:
		var k: Array = row[0]
		var kit: Dictionary = party.equipped_stats(party.officer(k[0]), k[2])
		compare("equipment", [kit.strength, kit.iq, kit.speed, kit.ap, kit.ac], k[3], k)
		b.buffs = [{"form": 0}, {"form": 0}]
		compare("hits", b.hit_count({"side": 0, "id": k[0], "weaponId": k[2][0]}), k[4], k)
		strike(row[1], kit)
		strike(row[2], kit)
	for row in data.strikes:
		strike(row)
	reset_units()
	for row in data.spells:
		cast(row)
	if not failures.is_empty():
		printerr("FAIL ", failures)
	print(
		"JP DAMAGE gear=",
		data.gear.size(),
		" attacks=",
		count,
		" spells=",
		data.spells.size(),
		" checks=",
		checks,
		" failures=",
		failures.size()
	)
	quit(int(not failures.is_empty()))
