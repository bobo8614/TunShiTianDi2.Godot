extends "res://tools/support/wu_journey.gd"
## 用原战斗队列逐招结算，每场都从相同整备记录开始。只比较固定样本，不把样本胜率当作玩家的通关率。
const SEEDS := 14
const ASSIST := {
	"01": {"water": Stage.Water.FLOODED},
	"02": {"CC": true, "alarm": true, "watch": true},
	"04": {},  # 截鼓船取决于本场从哪艘船接战。
	"05": {"WL": true, "ST": true, "intel": Stage.Intel.SENT},
	"06": {"03": true, "banquet": true, "ST": true, "intel": Stage.Intel.SENT},
	"ST": {"oath": true, "intel": Stage.Intel.SENT}
}


func run():
	ready_game()
	start_east()
	equip()
	refill()
	var original: Dictionary = field.s.duplicate(true)
	print("BATTLE SAMPLE ", field.s.order, " level ", field.s.level, " advisor ", field.s.advisor)
	for key in Stage.WAVES:
		var outcomes := []
		for help in [false, true] if key in ASSIST else [false]:
			for strategy in [false, true]:
				var wins := 0
				var turns := 0
				var wipeouts := 0
				for sample in SEEDS:
					field.army.state = original.duplicate(true)
					field.army.rng.seed = 91000 + sample
					if help:
						wu.progress.merge(ASSIST[key], true)
					wu.wave = key
					wu.drum_raid = key == "04" and help
					wu.deploy()
					var b = field.fight
					var opening = wu.first_move()
					b.initiative_bonus = opening == wu.Battle.Opening.ALLIES
					for r in 40:
						if b.ended:
							break
						var surprised: bool = r == 0 and opening == wu.Battle.Opening.ENEMIES
						if strategy and not surprised:
							plan_orders()
						b.turn(surprised)
						for tick in 80:
							if not b.step():
								break
						if not r and b.ended == "win":
							wipeouts += 1
					if b.ended == "win":
						wins += 1
						turns += b.round_no
				check(wipeouts == 0, "整队首回合被秒 " + key)
				outcomes.append([wins, turns])
				if strategy and help:
					check(wins > 0, "支援线能打赢 " + key)
		print("WAVES ", key, " ", outcomes)
		check(outcomes[1][0] > 0, "正常路线能打赢 " + key)
		if key in ["01", "06"]:
			check(outcomes[3][0] >= outcomes[1][0], "准备有效 " + key)
	finish()


func equip():
	var a = field.army
	var s = field.s
	if "--story-record" not in OS.get_cmdline_user_args():
		s.level = 99
		s.tp = 255
		s.gold = 500000
	if 18 in s.reserve and 70 in s.reserve:
		for id in [87, 102]:
			ui.campaign.roster.transfer(id, false)
		for id in [18, 70]:
			ui.campaign.roster.transfer(id, true)
		ui.campaign.roster.arrange([18, 11, 6, 5, 70, 8, 123], false)
		s.advisor = 8
	s.form = 4
	for id in s.order.slice(0, 5):
		if not a.bag(id).is_empty():
			for row in a.bag(id):
				a.stash(row[0], row[1])
			a.bag(id).clear()
		var gear = a.gear(id)
		var typ = a.officer(id).weapon
		var store = [0, 56, 58, 66, 76, 35][typ]
		var kit = [store, 42, 48, 75, 0, 81]
		for i in 6:
			if kit[i] and (not gear[i] or (i < 4 and a.item(kit[i]).power > a.item(gear[i]).power)):
				if s.gold >= a.item(kit[i]).price + 22000:
					a.buy(id, kit[i], a.Delivery.WEAR, i)
		for row in a.bag(id):
			a.stash(row[0], row[1])
		a.bag(id).clear()
		for i in 9:
			a.buy(id, 88)
		for i in 4:
			a.buy(id, 98)
		if id == 18:
			a.buy(id, 97)
	check(s.gold >= 0, "军需开支")


func plan_orders():
	var b = field.fight
	var a = field.army
	var foes: Array = b.live(1)
	var friends: Array = b.live(0)
	var skills: Array = b.tactics()
	var victims = foes.duplicate()
	victims.sort_custom(
		func(u, v):
			return (
				u.hp * 10 / u.max_hp - int(u.iq > 220) * 5 - int(u.enemyMagic.has(20)) * 3
				< v.hp * 10 / v.max_hp - int(v.iq > 220) * 5 - int(v.enemyMagic.has(20)) * 3
			)
	)
	var enemy = victims.front()
	var actors = friends.duplicate()
	actors.sort_custom(func(u, v): return u.iq > v.iq)
	var wounded = friends.duplicate()
	wounded.sort_custom(func(u, v): return u.hp * v.max_hp < v.hp * u.max_hp)
	var critical = wounded.front()
	var hurt = wounded.filter(func(u): return u.hp * 4 <= u.max_hp * 3)
	var down = b.sides[0].filter(func(u): return not b.fielded(u))
	var restore = b.buffs[1].has(32) or friends.any(func(u): return b.controlled(u))
	var spent = []
	for u in actors:
		if b.controlled(u):
			continue
		var cmd = b.choice("hit", enemy)
		var can = func(k):
			return k not in spent and k in skills and b.eligible(k) and b.available_tp() >= a.spell(k).cost
		var has = func(k): return a.bag_index(u.id, k) >= 0
		var k = 0
		var target = {}
		if restore and can.call(34) and u.iq >= 170:
			k = 34
		elif u.iq >= 190 and can.call(33) and not b.buffs[0].has(33) and (hurt.size() < 3 or 20 in spent):
			k = 33
		elif u.iq >= 170 and can.call(20) and hurt.size() >= 2:
			k = 20
			target = b.targets(0, "spell", k).units[-1]
		elif u.iq >= 190 and can.call(31) and b.field_fire and not b.buffs[0].has(31):
			k = 31
		elif (
			u.iq >= 185
			and can.call(30)
			and b.buffs[0].form != 9
			and friends.size() == 5
			and not b.field_fire
			and not wu.wave.begins_with("07")
		):
			k = 30
			target = friends[0]
		elif u.iq >= 180 and can.call(48) and b.buffs[1].form and not b.buffs[1].has(46):
			k = 48
		elif u.iq >= 170 and can.call(20) and critical.hp * 2 < critical.max_hp:
			k = 20
			target = critical
		elif down and has.call(98):
			cmd = b.choice("item", down.pop_front(), 98)
		elif down and can.call(52):
			k = 52
			target = down.pop_front()
		elif b.available_tp() < 30 and has.call(97) and not 97 in spent:
			cmd = b.choice("item", {}, 97)
			spent.append(97)
		elif has.call(88):
			cmd = b.choice("item", enemy, 88)
		elif has.call(91):
			cmd = b.choice("item", enemy, 91)
		if k:
			cmd = b.choice("spell", target, k)
			spent.append(k)
		b.plans[u.slot] = cmd
