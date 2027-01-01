extends "res://tools/battle/check_stratagems.gd"
## 同一初始状态和随机输入，运行正常的背包、战斗队列和战报。断言不作为计算输入。
var drawn := 0
var scenes := 0
var shown_frames := 0
var reports := 0
var time_limit := 0
var exact := 0
var hp_checks := 0
var audio_checks := 0


class ProbeArmy:
	extends Army

	func maximum(_id: int, _lv := 0, _entry = null) -> int:
		return 7968


class ProbeBattle:
	extends RecordedBattle
	var active := false
	var inputs := []
	var errors := []
	var history := []
	var actual_rolls := []

	func rand(n: int) -> int:
		if not active:
			return super.rand(n)
		if inputs.is_empty():
			errors.append(["unexpected draw", n])
			return 0
		var next: Array = inputs.pop_front()
		if next[0] != n:
			errors.append([n, next])
		return next[1] % n

	func set_hp(u: Dictionary, hp: int, damage := false):
		var old: int = u.hp
		super.set_hp(u, hp, damage)
		if active and old != u.hp:
			history.append((sides[0] + sides[1]).map(func(x): return x.hp))

	func physical(u: Dictionary, v: Dictionary, variation: int, critical: int) -> int:
		actual_rolls.append([v.slot + v.side * 5, variation, critical])
		return super.physical(u, v, variation, critical)


func same(v: Dictionary, key: String, got, want):
	compare(got == want, key, "%s %s vs %s" % [v.name, got, want])


func prepare(v: Dictionary):
	prepare_command(v, b, party)
	same(v, "roster", b.sides[0].map(func(u): return u.id), party.state.order)


# 逻辑与实画面使用相同的设备、队列和随机输入，不从验收结果倒推命令。
static func prepare_command(v: Dictionary, fight_ref: ProbeBattle, army_ref: ProbeArmy):
	army_ref.reset()
	army_ref.state.chapter = 1
	army_ref.state.level = v.level
	army_ref.state.order = v.roster.duplicate()
	army_ref.state.advisor = 0
	army_ref.state.tp = 250
	for id in army_ref.state.order:
		army_ref.state.members[str(id)] = {"hp": 7968, "bag": [], "wear": []}
	fight_ref.active = false
	fight_ref.start(army_ref, 58, 7)
	fight_ref.fixed = v.group
	fight_ref.terrain = v.terrain
	army_ref.state.spent = v.spent
	army_ref.state.advisor = 8
	for side in 2:
		fight_ref.buffs[side] = {"form": v.forms[side]}
		if v.forms[side] == 9:
			fight_ref.buffs[side].gate = v.gate[side]
		if v.forms[side] == 8:
			fight_ref.buffs[side].until = v.until[side]
		for k in v.initial[side][0]:
			fight_ref.buffs[side][k] = true
		for u in fight_ref.sides[side]:
			var i: int = u.slot + 5 * side
			u.hp = v.hp[i]
			u.max_hp = maxi(v.hp[i], v.maximum[i])
			u.strength = v.strength[i]
			u.iq = v.iq[i]
			u.ac = v.ac[i]
			u.guard = bool(v.orders[i] & 128)
			if side == 0:
				army_ref.set_troops(u.id, u.hp)
			else:
				u.sp = 55
			for tag in v.initial[side][1][u.slot]:
				u.status[tag] = true
	fight_ref.sides[0][0].weaponId = v.weapon
	fight_ref.sides[v.caster / 5][0].ap = v.ap
	var who: Dictionary = fight_ref.sides[v.caster / 5][v.caster % 5]
	var aim: int = int(v.target) & 127
	var target: Dictionary = fight_ref.sides[aim / 5][aim % 5]
	if int(v.target) & 128:
		target = {"all": true, "side": aim / 5}
	if v.item:
		army_ref.give(army_ref.bag(who.id), v.item)
	if v.wear >= 0:
		for seed_id in 1000:
			army_ref.rng.seed = seed_id
			if army_ref.rng.randi() % 4 == v.wear:
				army_ref.rng.seed = seed_id
				break
	if v.kind != "expire":
		var cmd := fight_ref.choice(
			"spell" if v.kind == "form" else v.kind, target, v.item if v.item else v.spell
		)
		cmd.prepaid = true
		fight_ref.queue = [{"unit": who, "cmd": cmd}]
	fight_ref.inputs = v.rng.duplicate()
	fight_ref.errors.clear()
	fight_ref.history.clear()
	fight_ref.actual_rolls.clear()
	fight_ref.active = true


func visibility(v: Dictionary):
	var at := 0
	for t in range(v.ticks):
		if at + 1 < v.shown.size() and v.shown[at + 1][0] <= t:
			at += 1
		var got := 0
		for side in 2:
			if b.playback.shown(side, b.buffs[side].form, t):
				got |= 31 << (5 * side)
		shown_frames += 1
		compare(got == v.shown[at][1], "visibility", "%s t%d %d vs %d" % [v.name, t, got, v.shown[at][1]])


static func player_recast(v: Dictionary) -> bool:
	return v.kind == "form" and v.caster < 5 and Army.same_formation(v.spell, v.forms[0])


# 画面和时序检查都先执行我方指令，确保没有扣点、续阵、掷随机数或播放重复动作。
static func check_recast(v: Dictionary, ui, verify: Callable) -> Dictionary:
	var battle = ui.fight
	var before: Dictionary = battle.buffs[0].duplicate(true)
	var spent: int = ui.army.state.spent
	var voice: int = ui.host.sfx._turn
	verify.call(ui.play_action(), v.name + " player command handled")
	verify.call(battle.buffs[0] == before and ui.army.state.spent == spent, v.name + " no renewal or cost")
	verify.call(battle.inputs == v.rng and battle.errors.is_empty(), v.name + " no player rolls")
	verify.call(battle.playback.ticks == 0 and voice == ui.host.sfx._turn, v.name + " no duplicate clip")
	return mirror_formation(v)


static func prepare_playback(v: Dictionary, ui, verify: Callable) -> Dictionary:
	prepare_command(v, ui.fight, ui.army)
	if player_recast(v):
		v = check_recast(v, ui, verify)
		prepare_command(v, ui.fight, ui.army)
	return v


# 玩家不能原地重布本阵。另将原卡的同一条命令换到敌方，保留逐帧显隐、战报和耗时校验。
static func mirror_formation(v: Dictionary) -> Dictionary:
	var enemy := v.duplicate(true)
	enemy.caster += 5
	enemy.target += 5
	for key in ["forms", "until", "gate", "initial", "expected_forms", "expected_until", "expected_status"]:
		enemy[key].reverse()
	for key in ["hp", "maximum", "strength", "iq", "ac", "orders", "expected_hp"]:
		enemy[key] = v[key].slice(5) + v[key].slice(0, 5)
	for visible in enemy.shown:
		visible[1] = ((visible[1] & 31) << 5) | ((visible[1] >> 5) & 31)
	# 预付的敌方指令不花费我方谋略点。
	enemy.expected_spent = v.spent
	return enemy


func exercise(v: Dictionary):
	prepare(v)
	if player_recast(v):
		var before: Dictionary = b.buffs[0].duplicate(true)
		same(v, "recast handled", b.step(), true)
		same(v, "recast state", b.buffs[0], before)
		same(v, "recast hp", snapshot(), v.hp)
		same(v, "recast cost", party.state.spent, v.spent)
		same(v, "recast input", b.inputs, v.rng)
		same(v, "recast errors", b.errors, [])
		same(v, "recast ticks", b.playback.ticks, 0)
		same(v, "recast audio", b.playback.sounds, [])
		same(v, "recast queue", b.queue, [])
		v = mirror_formation(v)
		prepare(v)
	var attack: bool = v.kind == "hit" or v.item in [0x58, 0x5b]
	var pages := []
	var sounds := []
	var hits := []
	var total := 0
	for i in 7:
		if i and b.queue.is_empty():
			break
		if not b.step():
			if v.kind == "expire" and v.pages.is_empty():
				same(v, "no message", b.playback.ticks, 0)
				break
			compare(false, "early end", v.name)
			break
		if group_command(v):
			same(v, "one action", i, 0)
			same(v, "no continuation", b.queue.size(), 0)
			var delta := {}
			for slot in 10:
				if v.hp[slot] != v.expected_hp[slot]:
					delta[slot] = v.expected_hp[slot] - v.hp[slot]
			same(v, "joint changes", b.changes, delta)
		for pair in b.playback.pages:
			if pair.size() > 2:
				pages.append([total + pair[0], pair[2]])
				compare(not "{" in pair[1] and not "}" in pair[1], "placeholder", str(pair))
		for pair in b.playback.sounds:
			sounds.append([total + pair[0], pair[1]])
		for hit in b.strikes:
			hits.append(hit.x)
		total += b.playback.ticks
	drawn += v.rng.size()
	same(v, "inputs", b.errors, [])
	same(v, "unused", b.inputs, [])
	same(v, "sequence", b.queue.size(), 0)
	same(v, "hp", snapshot(), v.expected_hp)
	same(v, "hp order", b.history, v.history)
	hp_checks += v.history.size()
	same(v, "effect", states(), v.expected_status)
	same(v, "spent", party.state.spent, v.expected_spent)
	same(v, "forms", [b.buffs[0].form, b.buffs[1].form], v.expected_forms)
	for side in 2:
		if b.buffs[side].form == 8:
			same(v, "expiry", b.buffs[side].until, v.expected_until[side])
	if v.item:
		var bag: Array = party.bag(v.roster[0])
		same(v, "bag", [0, 0] if bag.is_empty() else bag[0].slice(0, 2), v.expected_item)
		if v.item == 0x5e:
			same(v, "smoke", party.state.smoke, v.expected_smoke)
	if v.kind == "expire" and v.pages.is_empty():
		same(v, "hidden expiry", pages, [])
		same(v, "silent expiry", sounds, [])
		return
	if attack:
		same(v, "attack rolls", b.actual_rolls, v.rolls.map(func(pair): return pair.slice(0, 3)))

	scenes += 1
	v = presentation(v)
	if group_command(v) and not v.hp_frames.is_empty():
		same(v, "single impact frame", b.playback.change_at, v.hp_frames[0])
	if not v.shown.is_empty():
		visibility(v)
	reports += pages.size()
	audio_checks += sounds.size()
	same(v, "pages", pages.map(func(q): return q[1]), v.pages.map(func(q): return q[1]))
	same(v, "sounds", sounds.map(func(q): return q[1]), v.sounds.map(func(q): return q[1]))
	var diff := absi(total - v.ticks)
	for i in mini(sounds.size(), v.sounds.size()):
		diff = maxi(diff, absi(sounds[i][0] - v.sounds[i][0]))
	for i in mini(pages.size(), v.pages.size()):
		diff = maxi(diff, absi(pages[i][0] - v.pages[i][0]))
	exact += int(diff == 0)
	time_limit = maxi(time_limit, diff)
	if "--verbose" in OS.get_cmdline_user_args() and diff:
		print(
			v.name,
			" time ",
			total - v.ticks,
			" vs ",
			v.ticks,
			" pages ",
			pages,
			" vs ",
			v.pages,
			" sounds ",
			sounds,
			" vs ",
			v.sounds
		)
	compare(diff <= 5, "timing", "%s %d" % [v.name, diff])


func _initialize():
	party = ProbeArmy.new()
	party.db = Army.integers(preload("res://data/system.json").data.duplicate(true))
	b = ProbeBattle.new()
	b.jp_orders = true
	var d: Dictionary = Army.integers(
		JSON.parse_string(FileAccess.get_file_as_string("res://tools/fixtures/combat-scenes.json"))
	)
	for v in d.cases:
		exercise(v)
	print(
		"JP REPLAY checks=",
		checks,
		" failures=",
		failed,
		" routes=",
		d.cases.size(),
		" rng=",
		drawn,
		" hp_events=",
		hp_checks,
		" timeline=",
		scenes,
		" veil_frames=",
		shown_frames,
		" pages=",
		reports,
		" sounds=",
		audio_checks,
		" exact=",
		exact,
		" max_delta=",
		time_limit,
		" failures_by_type=",
		kinds
	)
	quit(int(failed > 0))
