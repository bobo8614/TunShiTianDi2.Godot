extends SceneTree
## 用真实武将和计策表验证敌军的决策、资源限制与结算边界。
const Army = preload("res://game/state/army.gd")
const Battle = preload("res://game/battle/battle.gd")
const Guide = preload("res://game/battle/strategy_guide.gd")
var party := Army.new()
var b := Battle.new()
var checks := 0
var errors := 0
var decisions := 0
var ids := {}


class PatrolProbe:
	extends "res://game/battle/battle.gd"
	var roll := 0

	func rand(n: int) -> int:
		return roll % n


func check(ok: bool, label: String):
	checks += 1
	if not ok:
		errors += 1
		if errors <= 12:
			printerr("FAIL ", label, " group=", b.fixed, " round=", b.round_no)


func setup(group: int, chapter := 5, land := 0):
	party.reset()
	party.state.chapter = chapter
	party.state.level = 55 if chapter == 6 else 38
	party.state.tp = 160
	party.state.order = [2, 3, 11, 70, 8]
	party.state.advisor = 8
	for id in party.state.order:
		var gear := [41, 72, 55] if chapter == 6 else [40, 48, 54]
		var wear := gear.map(func(k): return [k, 1, true])
		party.state.members[str(id)] = {"hp": party.maximum(id), "bag": [], "wear": wear}
	b.start(party, group, land)


func adaptive_order(u: Dictionary):
	var rng_state := party.rng.state
	var remaining: int = u.sp
	var cmd := b.opponent(u)
	decisions += 1
	ids[u.id] = true
	check(remaining == u.sp and party.rng.state == rng_state, "decision cannot roll for or pay for an action")
	var v: Dictionary = cmd.target
	if cmd.action == "hit":
		check(v.side == 0 and b.fielded(v), "live attack target")
		return
	if cmd.action == "guard":
		check(b.buffs[0].has(32), "guard only when attacks are blocked")
		return
	var k: int = cmd.k
	check(cmd.action == "spell" and not b.duel() and k > 0 and k in u.enemyMagic, "known tactics only")
	check(u.sp >= b.rules.enemySP[k] and b.eligible(k, 1), "cost and terrain")
	var f := party.spell(k)
	if f.kind == 4:
		check(b.live(1).size() == 5 and b.buffs[1].form != k - 21, "formation available")
		if k == 30:
			check(v.side == 1 and b.fielded(v), "live gate")
		return
	check(not b.buffs[0].has(33) or k == 34, "magic immunity")
	check(b.buffs[1].form != 8 or b.buffs[0].form == 8 or k not in b.rules.stop, "veil")
	check(v.side == int(b.rules.enemyTarget[k] == 1), "correct team")
	check(not v.get("all", false) or k <= 20, "group targeting")
	var targets: Array = b.live(v.side) if v.get("all", false) else [v]
	if f.kind == 3:
		check(targets.any(func(t): return t.hp < t.max_hp), "useful recovery")
	else:
		check(
			targets.any(func(t): return b.hit_threshold(k, u.iq, t.iq, b.buffs[1].form, b.buffs[0].form) > 0),
			"legal hit"
		)
		if k <= 15 or k == 47:
			check(targets.all(func(t): return not t.status.has(46)), "avoid reflection")
		if k == 35:
			check(not b.assassination_immune(v.id, v.side), "assassination immunity")


func patrol_order(u: Dictionary):
	# 同一组随机数必须得到原卡指令、目标、扣费和下一次掷骰位置。
	var before := party.rng.state
	var sp: int = u.sp
	var expected := Battle.JPCommands.choose(b, u)
	var after := party.rng.state
	var paid: int = u.sp
	party.rng.state = before
	u.sp = sp
	var actual := b.opponent(u)
	decisions += 1
	ids[u.id] = true
	check(actual == expected, "field order and target match FC")
	check(party.rng.state == after and u.sp == paid, "field RNG and prepayment match FC")


func sweep():
	for group in party.db.battles.size():
		for mode in 4:
			setup(group)
			check(b.enemy_squad != null, "fixed battle uses adaptive orders")
			if b.ended != "":
				continue
			b.near_water = mode == 1
			b.near_trees = mode == 2
			if mode == 1:
				b.set_form(0, 3)
			if mode == 2:
				b.sides[0][0].status[46] = true
				b.buffs[0][32] = true
				b.sides[1].back().hp = 1
			if mode == 3:
				b.buffs[0][33] = true
				b.set_form(1, 8)
				if b.live(1).size() == 5:
					b.set_hp(b.sides[1].back(), 0)
			for u in b.live(1):
				adaptive_order(u)
	for chapter in range(1, 7):
		for terrain in [0, 1, 3]:
			for i in 30:
				setup(Battle.RANDOM_ENCOUNTER, chapter, terrain)
				check(b.enemy_squad == null and not b.jp_orders, "patrol only changes enemy orders")
				b.near_water = terrain == 3
				b.near_trees = terrain == 1
				for u in b.live(1):
					patrol_order(u)
		# 同一武将既能守城也能在野外带队。巡逻表单独核验，不能跳过守城时已见的武将。
		for id in party.db.patrols[chapter]:
			var leader := b.unit(id, 1, 0)
			leader.sp = leader.enemyTP
			b.sides[1][0] = leader
			patrol_order(leader)
	# 古城张飞是一条零兵力的地图事件，不能给他添加战斗回合。
	setup(16, 2)
	check(b.ended == "win" and b.live(1).is_empty(), "Gucheng event has no active opponent")
	for group in party.db.battles.size():
		if group == 16:
			continue
		for id in party.db.battles[group]:
			if id:
				check(ids.has(id), "all active enemies " + str(id))
	for id in range(251, 256):
		check(ids.has(id), "every patrol type")


func patrol_queue():
	setup(123, 6)
	party.state.advisor = 0
	var probe := PatrolProbe.new()
	probe.start(party, Battle.RANDOM_ENCOUNTER, 0)
	var soldier := probe.unit(252, 1, 0)
	soldier.sp = 0
	probe.sides[1] = [soldier]
	var team := probe.live(0)
	check(team.size() == 5, "five field targets")
	probe.set_hp(team[4], 1)
	# $9AAE 五人健在。即使最后一人只剩一兵，选人仍按原表，允许随机重复。
	var slots := [0, 1, 2, 3, 4, 0, 1, 2, 3, 4, 0, 1, 2, 0, 0, 0]
	for roll in slots.size():
		probe.roll = roll
		probe.turn(true)
		var cmd: Dictionary = probe.queue[0].cmd
		check(cmd.action == "hit" and is_same(cmd.target, team[slots[roll]]), "FC field target " + str(roll))
	# 最后一轮已选中首位，若其倒下，普攻顺延至下一位。
	probe.set_hp(team[0], 0)
	check(probe.step() and is_same(probe.victim, team[1]), "retarget fallen field target")

	# 荀彧按原卡在排队时付火神计的费用，执行时不能再扣一次。
	probe.roll = 0
	var caster := probe.unit(140, 1, 0)
	caster.sp = caster.enemyTP
	probe.sides[1] = [caster]
	probe.turn(true)
	var order: Dictionary = probe.queue[0].cmd
	var remaining: int = caster.enemyTP - probe.rules.enemySP[5]
	check(order.k == 5 and order.get("prepaid", false) and caster.sp == remaining, "field spell prepaid")
	check(probe.step() and probe.tactic == 5 and caster.sp == remaining, "field spell paid only once")


func siege_targets():
	# 鲍隆守城。最后一人只余一兵，强 AI 会收尾，抽到原版选人时仍能攻击其他阵位。
	setup(47)
	party.state.advisor = 0
	b.start(party, 47, 0)
	var team := b.live(0)
	var guard: Dictionary = b.live(1).back()
	check(b.city_siege and team.size() == 5, "five defenders' targets")
	b.set_hp(team[4], 1)
	var combat_state := party.rng.state
	var rolls := RandomNumberGenerator.new()
	rolls.seed = 7231
	b.enemy_squad.target_rng.seed = rolls.seed
	for lost in [2, 0, 3, 1, 4]:
		var alive := b.live(0)
		var seen := {}
		for i in 160:
			var expected: Dictionary = team[4]
			if alive.size() > 1 and rolls.randi_range(0, 99) < 40:
				expected = Battle.JPCommands.target_at(b.jp, alive, rolls.randi_range(0, 15))
			var cmd := b.opponent(guard)
			check(
				cmd.action == "hit" and is_same(cmd.target, expected),
				"siege weight with gaps " + str(alive.size())
			)
			seen[cmd.target.slot] = true
		check(seen.size() == alive.size(), "every live siege target reachable")
		b.set_hp(team[lost], 0)
	check(party.rng.state == combat_state, "siege selection leaves combat rolls intact")

	setup(123, 6)
	var caster: Dictionary = b.sides[1][0]
	caster.enemyMagic = [5]
	b.buffs[0][32] = true
	b.sides[0][0].status[46] = true
	b.sides[0][2].status[39] = true
	b.set_hp(b.sides[0][1], 1)
	var targets := {}
	for i in 96:
		var spell := b.opponent(caster)
		check(
			spell.k == 5 and spell.target.slot not in [0, 2], "siege avoids reflection and disabled targets"
		)
		targets[spell.target.slot] = true
	check(targets.size() > 1, "siege damage spell can change target")
	var state: int = b.enemy_squad.target_rng.state
	caster.enemyMagic = [19]
	var hurt: Dictionary = b.sides[1][1]
	b.set_hp(hurt, 1)
	var heal := b.opponent(caster)
	check(
		heal.k == 19 and is_same(heal.target, hurt) and state == b.enemy_squad.target_rng.state,
		"siege healing keeps its target"
	)
	b.buffs[0].erase(32)
	b.set_form(0, 9, 1)
	b.enemy_squad.exposed = 1
	caster.sp = 0
	check(
		b.opponent(caster).target.slot == 1 and state == b.enemy_squad.target_rng.state,
		"respect discovered gate"
	)
	setup(50)
	check(b.duel() and not b.city_siege, "a duel at the gate is not a siege")


func switch_battles():
	setup(Battle.RANDOM_ENCOUNTER, 4)
	party.state.flags.changban = {}
	for group in [Battle.Changban.WEST, Battle.Changban.EAST, Battle.Changban.BRIDGE, 27, 79, 124, 123]:
		b.start(party, group, 0)
		b.turn(true)
		check(
			b.enemy_squad != null and b.enemy_squad.focus == -1, "fresh shared tactics for scripted battles"
		)
		check(b.city_siege == (group in [124, 123]), "siege only in city battles")
		check(
			not b.queue.is_empty() and b.queue.all(func(row): return row.cmd.action == "enemy"),
			"choose on action"
		)
		b.start(party, Battle.RANDOM_ENCOUNTER, 0)
		b.turn(true)
		check(not b.city_siege, "leave city behind")
		check(
			b.enemy_squad == null and b.queue.all(func(row): return row.cmd.action in ["hit", "spell"]),
			"back to FC patrols"
		)


func focus_and_retarget():
	setup(0)
	b.turn(true)
	var weak: Dictionary = b.sides[0][3]
	var other: Dictionary = b.sides[0][1]
	b.set_hp(weak, 1)
	b.set_hp(other, 2)
	other.status[39] = true
	check(b.step() and is_same(b.victim, weak), "finish exposed target after initiative")
	b.set_hp(weak, 0)
	other.status.clear()
	check(b.step() and is_same(b.victim, other), "change target after loss")
	setup(0)
	b.turn(true)
	var controlled: Dictionary = b.queue[0].unit
	controlled.status[39] = true
	check(b.step() and b.strikes.is_empty() and b.changes.is_empty(), "control overrides AI")
	b.buffs[0][32] = true
	check(b.step() and b.actor.guard, "no futile strike into immunity")
	setup(0)
	b.set_form(0, 9, 3)
	var u: Dictionary = b.sides[1][0]
	var gate: Dictionary = b.sides[0][3]
	b.enemy_squad.rng.seed = 41
	var old := b.opponent(u)
	b.set_form(0, 9, 1)
	b.enemy_squad.rng.seed = 41
	check(is_same(b.opponent(u).target, old.target), "no knowledge of hidden gate")
	b.set_form(0, 9, 3)
	b.queue = [{"unit": u, "cmd": b.choice("hit", gate)}]
	party.rng.seed = 343
	check(b.step() and b.changes.has(gate.slot), "successful probe")
	for soldier in b.sides[1]:
		check(is_same(b.opponent(soldier).target, gate), "share discovered gate")
	b.set_form(0, 9, 0)
	check(b.enemy_squad.exposed == -1, "forget on recast")
	check(
		b.enemy_squad.last_gate == gate.slot and is_same(b.opponent(u).target, gate),
		"recheck last gate without reading new position"
	)
	b.sides[0][0].status[39] = true
	b.enemy_squad.tried = 30
	check(b.opponent(u).target.slot == 0, "the only untested gate may also be disabled")


func tactics():
	setup(1, 1)
	var yuan: Dictionary = b.sides[1][0]
	var hurt: Dictionary = b.sides[1][1]
	b.set_hp(hurt, 1)
	var cmd := b.opponent(yuan)
	check(cmd.k == 16 and is_same(cmd.target, hurt), "single emergency heal")
	b.set_hp(hurt, hurt.max_hp)
	check(b.opponent(yuan).k != 16, "no overheal")
	for a in b.sides[1]:
		b.set_hp(a, a.max_hp - 25)
	cmd = b.opponent(yuan)
	check(cmd.k == 16 and cmd.target.get("all", false), "group recovery")
	yuan.sp = 1
	check(b.opponent(yuan).action == "hit", "respect remaining SP")
	setup(110, 6)
	var cao: Dictionary = b.sides[1][0]
	b.sides[1][1].status[38] = true
	b.buffs[0][33] = true
	b.buffs[0][32] = true
	check(b.opponent(cao).k == 34, "restore allies and dispel immunities")
	setup(123, 6)
	b.set_form(0, 9, 3)
	check(b.opponent(b.sides[1][0]).k == 48, "break opposing bagua")
	b.set_form(0, 0)
	b.buffs[0][42] = true
	check(b.opponent(b.sides[1][1]).k == 34, "recover siege defense")
	setup(65)
	var deng: Dictionary = b.sides[1][1]
	b.near_water = true
	b.enemy_squad.rng.seed = 113
	var decision := b.opponent(deng)
	b.plans[0] = b.choice("spell", b.sides[0][0], 28)
	b.enemy_squad.rng.seed = 113
	check(b.opponent(deng) == decision, "unexecuted plans remain private")
	b.set_form(0, 7)
	check(b.opponent(deng).k != 28, "resolved backwater is visible")
	setup(7, 1)
	var cheng: Dictionary = b.sides[1][2]
	b.buffs[0][32] = true
	b.set_form(1, 3)
	for i in 5:
		b.enemy_squad.observe_player(b.sides[0][0], b.choice("spell", cheng, 1), cheng, {})
	check(b.opponent(cheng).k == 31, "counter repeated offensive spells")
	b.buffs[1][31] = true
	check(b.opponent(cheng).k != 31, "do not duplicate defense")


func countermeasures():
	setup(109, 6)
	party.state.armory.clear()
	# 使用实际物品入口。无论是丹还是石，武将使用后都应当被视为持续物理威胁。
	for pair in [[2, 68], [3, 67], [11, 64], [70, 71], [8, 59]]:
		party.stash(pair[1])
		party.equip(pair[0], party.loadout(pair[0]).size())
	party.stash(78)
	party.equip(11, party.loadout(11).size())
	party.stash(83)
	party.equip(70, party.loadout(70).size())
	b.start(party, 109, 0)
	var cao: Dictionary = b.sides[1][0]
	var zhao: Dictionary = b.sides[0][2]
	var huang: Dictionary = b.sides[0][3]
	check(zhao.iq == 220 and huang.ap == 160, "book and gloves applied")
	var risk: float = b.enemy_squad.weapons
	for item in [0x58, 0x5b]:
		var u := zhao if item == 0x58 else huang
		check(party.give(party.bag(u.id), item), "give focus item")
		var target: Dictionary = b.live(1).back()
		b.queue = [{"unit": u, "cmd": b.choice("item", target, item)}]
		check(
			b.step() and not b.strikes.is_empty() and b.strikes[0].x == 0x21 and b.enemy_squad.weapons > risk,
			"recognize critical item as attack"
		)
		# $38:A413 只让第一击进入第一档。黄忠有弓，第二击走正常连击判定。
		check(u.crit == 1 if b.strikes.size() == 1 else u.crit in [0, 1, 2], "first item hit sets rank one")
		risk = b.enemy_squad.weapons
	check(party.bag(11).is_empty(), "pill consumed")
	b.queue = [{"unit": zhao, "cmd": b.choice("hit", b.live(1).back())}]
	var next := RandomNumberGenerator.new()
	next.state = party.rng.state
	var expected := 1 if next.randi() % 256 < 12 else (2 if next.randi() % 8 < 4 else 0)
	check(b.step() and zhao.crit == expected, "test next hit from rank one")
	check(b.opponent(cao).k == 32, "protect the whole force against lethal chains")
	b.buffs[1][32] = true
	check(b.opponent(cao).k != 32, "reuse active protection")
	setup(109, 6)
	cao = b.sides[1][0]
	b.sides[1][1].status[37] = true
	b.sides[1][2].status[37] = true
	check(b.opponent(cao).k == 34, "free confused officers")
	setup(0)
	check(
		b.enemy_squad.controller == -1 and b.enemy_squad.last_gate == -1 and b.enemy_squad.weapons == 0.5,
		"reset observations"
	)

	setup(119, 6)
	var zhang: Dictionary = b.sides[1][0]
	var caster: Dictionary = b.sides[0][1]
	b.set_form(0, 9, 0)
	b.enemy_squad.observe_player(caster, b.choice("spell", zhang, 38), zhang, {})
	b.sides[0][3].crit = 5
	check(
		b.enemy_squad.controller == caster.slot and b.opponent(zhang).k == 29,
		"failed control does not prevent defensive formation"
	)
	setup(107, 6)
	var zhen: Dictionary = b.sides[1][0]
	var he: Dictionary = b.sides[1][2]
	he.status[37] = true
	var ai := Battle.EnemyAI.new()
	ai.choose(b, zhen)
	ai.score = 0.0
	ai.formation(29)
	check(ai.score > 0, "confused ally cannot dispel")
	he.status.clear()
	b.sides[1][3].status[37] = true
	ai = Battle.EnemyAI.new()
	ai.choose(b, zhen)
	ai.score = 0.0
	ai.formation(29)
	check(ai.score == 0, "leave dispel available to a capable ally")
	he.sp = 0
	ai.formation(29)
	check(ai.score > 0, "exhausted ally cannot dispel")


func assassination_sides():
	setup(123, 6)
	var probe := PatrolProbe.new()
	probe.difficulty = Battle.Difficulty.EXPERT
	probe.start(party, 123, 0)
	var caster: Dictionary = probe.sides[1][0]
	var ai := Battle.EnemyAI.new()
	ai.choose(probe, caster)
	# 同一编号、同一掷骰，只有作为敌将时才免疫。张鲁也可通过书信入队。
	for id in [78, 119, 135, 177, 187, 246, 247]:
		var enemy := probe.unit(id, 1, 0)
		var ally := enemy.duplicate()
		ally.side = 0
		check(not probe.succeeds(probe.sides[0][4], enemy, 35), "enemy immunity " + enemy.title)
		check(probe.succeeds(caster, ally, 35), "ally can be assassinated " + ally.title)
		check(ai.chance(ally, 35) > 0., "AI can target " + ally.title)
		check(Guide.preview(probe, caster, 35, ally).value > 0., "ally preview " + ally.title)
		check(Guide.preview(probe, probe.sides[0][4], 35, enemy).value == 0., "enemy preview " + enemy.title)


func _initialize():
	party.db = Army.integers(preload("res://data/system.json").data.duplicate(true))
	b.difficulty = Battle.Difficulty.EXPERT
	party.rng.seed = 830242
	sweep()
	patrol_queue()
	siege_targets()
	switch_battles()
	focus_and_retarget()
	tactics()
	countermeasures()
	assassination_sides()
	print(
		"ENEMY AI ",
		checks,
		" checks, ",
		decisions,
		" choices, ",
		ids.size(),
		" enemy IDs, ",
		errors,
		" failures"
	)
	quit(int(errors > 0))
