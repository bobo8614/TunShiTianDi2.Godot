extends "res://tools/support/play_story.gd"
## 从正常存档走到特殊遭遇。默认在测试里让敌兵归零以检查胜利出口。
## --real 用满级队伍实战，--watch-loss=战号 要求该战确实败北并验证读档后仍可行动。
var wins := []
var injected := []
var played := []
var real := false
var recovered := false
var guard_lost := false
var before_reward := []
var visitor_casts := []
var visitor_wins := []
var visitor_reward := []
var visitor_damage := {}
var scenario := ""
var fallen_trial := 0
var retried := []
var watch_loss := -2
var loss_verified := false
var scene_wins := []


func force_win(group: int):
	var b = f.fight
	if b.fixed != group or b.ended != "":
		return
	for enemy in b.sides[1]:
		b.set_hp(enemy, 0)
	b._check_defeat()
	check(b.ended == "win", "battle winner " + str(group))
	injected.append(group)
	before_reward = [f.s.xp, f.s.gold]
	f.settle()


func observe_defeat(group: int):
	var money := [f.s.gold, f.s.xp]
	var id: int = f.s.flags.recovery
	var point: Dictionary = c.recovery.db.points[id]
	check(f.fight.ended == "lose" and group in played and injected.is_empty(), "unassisted party wipe")
	key()
	respond()
	if stop:
		return
	here("实战败北 %d 复归 %d" % [group, id])
	check(c.code == point.room and cell() == Vector2i(point.at[0], point.at[1]), "party wipe return")
	check(not f.s.flags.get("done_%d" % group, false), "loss not marked as a victory")
	check(not army.active().is_empty() and [f.s.gold, f.s.xp] == money, "no reward on loss")
	reload_here()
	if stop:
		return
	var start := cell()
	for direction in [D, L, R, U]:
		walk(direction)
		if start != cell() or busy():
			break
	check(start != cell() and not busy(), "can move after revival and load")
	if not stop:
		print("RECOVERY ", group, " ", id, " ", point.room, " ", start, " -> ", c.code, " ", cell())
		loss_verified = true
		stop = true


func combat_turn(group: int):
	if scenario == "scenes" and group in [32, 43] and group not in scene_wins and f.current.id == "battle_text":
		# 模拟在放行、诱敌对白期间强制触发胜利。仍应留在原来的剧情回调里。
		var prior := [f.s.xp, f.s.gold, f.fight.message]
		for enemy in f.fight.sides[1]:
			f.fight.set_hp(enemy, 0)
		f.fight._check_defeat()
		check(f.fight.ended == "win", "early scene result")
		f.settle()
		check(f.combat and f.current.id == "battle_text", "scene not replaced by rewards")
		check(prior == [f.s.xp, f.s.gold, f.fight.message], "same scene and rewards")
		scene_wins.append(group)
		return
	if watch_loss == group and f.current.id == "result":
		observe_defeat(group)
		return
	if group == 8 and fallen_trial != 0:
		check(f.fight.sides[0].all(func(u): return u.id != fallen_trial), "fallen guest absent")
		if f.current.id == "result":
			check(f.fight.ended == "lose", "no scripted defeat before guest returns")
			key()
			return
	if group == 8 and f.fight.sides[1][0].id == c.Rift.LIN:
		var b = f.fight
		check(b.sides[1][0].battle_label == "神秘人", "visitor name")
		if f.current.id == "battle_text":
			if b.ended == "baima":
				check(not visitor_casts.is_empty() and b.victim.hp == 0, "guest killed by last spell")
				print("VISITOR ", b.victim.id, " ", visitor_casts, " ", visitor_damage)
				visitor_wins.append(b.victim.id)
				visitor_casts.clear()
				visitor_damage.clear()
			key()
		elif f.current.id == "play":
			check(b.victim.id in [32, 33] and b.actor.id == c.Rift.LIN, "visitor's target")
			check(b.changes.keys() == [b.victim.slot] and b.changes[b.victim.slot] < 0, "one hit")
			check(
				(
					b.tactic
					== [6, 1, 13, 10, 5, 15][
						visitor_casts.size() if visitor_casts.size() < 3 else 3 + visitor_casts.size() % 3
					]
				),
				"water fire rock"
			)
			check(
				b.effect_id() > 0 and b.cue == [0x31, 0x30, 0x32][visitor_casts.size() % 3],
				"effects and sound"
			)
			visitor_damage[visitor_casts.size()] = b.changes[b.victim.slot]
			visitor_casts.append(b.tactic)
			check(visitor_casts.size() <= 12, "visitor timeout")
			ui.advance(3.)
		else:
			check(false, "visitor interrupted")
		return
	# 将受伤队伍第一次见傅干、已经请到华佗后再败北分开，不能靠随机遇敌恰好打赢或打输。
	if scenario == "tian_defeat" and not recovered:
		var first_guard := group == 94 and not guard_lost
		var returning := group == -1 and bool(f.s.flags.get("doctor_arrived", false))
		if (first_guard or returning) and f.current.id in ["battle", "action"]:
			select(0 if f.current.id == "battle" else 4)
			return
		if first_guard and f.current.id == "result":
			check(f.fight.ended == "lose", "first defeat against Fu Gan")
			guard_lost = true
			key()
			return
	if scenario == "tian_defeat" and group == -1 and f.current.id == "result" and f.fight.ended == "lose":
		recovered = true
		key()
		pages()
		here("请到华佗后野战失利")
		check(
			f.s.flags.get("doctor_arrived", false) and not army.active().is_empty(), "doctor visit retained"
		)
		check(c.code == "R47-28" and cell() == Vector2i(13, 4), "recover in Anding")
		reload_here()
		go(5, 14)
		shop(19, 18, [[98, 8, 6]])
		revive()
		stay(19, 22)
		go(25, 29)
		walk(D)
		return
	if group in wins and real and f.current.id in ["battle", "action"]:
		if f.current.id == "battle":
			turns += 1
		# 长沙关黄单挑时总攻不可选。
		if f.fight.duel():
			select(0)
		elif "--orders" in opts or (scenario.begins_with("valley") and not f.fight.jp_orders):
			order_tactics()
		else:
			select(1)
		return
	if group in wins and not real and f.current.id in ["battle", "action", "play"] and f.fight.ended == "":
		force_win(group)
		return
	if group in wins and f.current.id == "result":
		if group in [28, 112]:
			# 提前取胜不应代替孔明用书。赤壁没有点火，葫芦谷也没有降雨。
			check(f.fight.book_slot < 0 and not f.fight.rain_summoned, "no automatic book " + str(group))
			check(f.fight.field_fire == (group == 112), "unmodified fire field " + str(group))
		if group == 8 and "--expect-loss" in opts:
			check(f.fight.ended == "lose", "guest absent, defeated without late gear")
		elif not real or group != 8 or f.fight.ended != "baima":
			check(f.fight.ended == "win", "early victory " + str(group))
		check(not f.fight.result.contains("将军军"), "duplicated army suffix")
		if not real and group in [4, 5, 8, 29, 30, 31, 41, 60, 61, 77, 95]:
			var prize: Array = f.fight.rewards()
			check(f.s.gold == mini(army.GOLD_MAX, before_reward[1] + prize[1]), "gold " + str(group))
			check(f.s.xp == mini(army.GOLD_MAX, before_reward[0] + 8 * prize[0]), "experience " + str(group))
			var settled := [stat(), f.s.armory.duplicate(true)]
			f.fight.finish()
			check(settled == [stat(), f.s.armory], "repeated finish " + str(group))
		print("RESULT ", group, " ", f.fight.result)
		if group == 8:
			visitor_reward = [f.s.gold, f.s.xp, army.member(1).hp, army.member(7).hp]
		key()
		return
	super.combat_turn(group)


func prepare_battle(group: int):
	if group in wins and real and not stop:
		army.gain_exp(army.db.xp[98] - f.s.xp)
		f.s.spent = 0
		if "--gear" in opts:
			for k in [33, 43, 60, 62, 67, 71, 73, 74, 80, 83]:
				army.stash(k, f.s.order.size())
		for id in f.s.order:
			if scenario == "baima_clear" and id in [32, 33]:
				continue
			army.replenish(id)
			if "--gear" in opts:
				army.equip_set(id, true)
		played.append(group)
		# 默认敌将可能在第二回合前暗杀孔明。为不用秘法书的实战样本固定出招随机序列。
		if group == 28 and not f.fight.jp_orders and "--gear" in opts:
			army.rng.seed = 20261227


func fight(group: int):
	# 巴关初战提前击破刘巴不发普通战果。固定后续第二战的抽值序列，仍按实战指令攻关。
	if scenario == "ba" and group == 70 and not f.fight.jp_orders:
		army.rng.seed = 20261225
	var retry_guard := scenario == "tian_defeat" and group == 94 and not guard_lost
	prepare_battle(group)
	super.fight(group)
	if retry_guard and not stop:
		check(
			guard_lost and c.code == "R47-28" and not f.s.flags.get("fu_done", false),
			"Fu Gan remains after defeat"
		)
		check(
			c.roster.carries(0x7e) and not f.s.flags.get("doctor_arrived", false),
			"retain letter without calling doctor"
		)
		reload_here()
		go(5, 14)
		shop(19, 18, [[98, 8, 6]])
		revive()
		stay(19, 22)
		go(25, 29)
		go(161, 138)
		talk(25, 19)
		no()
		super.fight(94)
		check(
			f.s.flags.get("fu_done", false) and c.roster.carries(0x7e),
			"win rematch before presenting the letter"
		)
	if group in wins and not stop:
		if not real and group in [42, 50, 66, 67, 69, 72, 124]:
			check([f.s.xp, f.s.gold] == before_reward, "direct story exit without prize " + str(group))
		print("AFTER ", group, " ", f.fight.ended, " ", stage(), " party=", f.s.order, " mode=", info())
		check(group in played or group in injected, "expected early victory " + str(group))
		if group == 8:
			if visitor_reward:
				check(
					visitor_reward == [f.s.gold, f.s.xp, army.member(1).hp, army.member(7).hp],
					"visitor harms only guest and gives no reward"
				)
				visitor_reward.clear()
			check(f.s.flags.get("yan_fallen", false) and not f.s.members.has("32"), "Yan Liang leaves")
			check(
				f.s.flags.get("done_8", false) == f.s.flags.get("wen_fallen", false),
				"leave 2nd encounter available"
			)
			reload_here()


func reload_here():
	if stop:
		return
	check_field()
	var before := stage()
	var lineup: Array = f.s.order.duplicate()
	var stock: Array = f.s.armory.duplicate(true)
	check(f.records.write(13), "save " + f.records.save_error)
	check(f.records.restore(13), "load")
	check(
		stage() == before and lineup == f.s.order and stock == f.s.armory, "continuation after load " + before
	)


func go(x: int, y: int, beside := false):
	if (
		scenario == "tian_defeat"
		and not recovered
		and not stop
		and c.code == "00"
		and Vector2i(x, y) == Vector2i(203, 144)
		and f.s.flags.get("doctor_arrived", false)
	):
		# 等真实野战时暂停自动补烟遁，已有的烟遁按原来的步数自然消失。
		var was_casting := cast_smoke
		var was_encounters: bool = f.encounters
		f.encounters = true
		cast_smoke = false
		if not f.fight.jp_orders:
			army.rng.seed = 20261227
		for n in 12:
			if recovered or stop:
				break
			if n % 2:
				super.go(161, 139)
			else:
				super.go(202, 144)
		cast_smoke = was_casting
		f.encounters = was_encounters
		check(recovered, "encounter on return from Nanan")
	if scenario == "baima_down" and not stop and Vector2i(x, y) == Vector2i(304, 114):
		var guest := 32 if f.s.members.has("32") else 33
		if guest not in retried:
			retry_baima(guest)
	super.go(x, y, beside)


func revive_by_menu(id: int):
	if stop:
		return
	check(not army.standing(id) and bag_index(1, 98) >= 0, "buy revival medicine")
	f.open_commands()
	select(3)
	select(f.s.order.find(1))
	if stop:
		return
	select(f.current.extra.items.find_custom(func(e): return e.k == 98))
	select(0)
	select(f.s.order.find(id))
	for i in 6:
		if not busy():
			break
		key(KEY_X)
	check(army.standing(id) and army.member(id).hp == mini(400, army.maximum(id)), "revive with item")


func clear_with_fallen(guest: int):
	load_game(1)
	go(16, 8)
	offer_after_talk(7, 5, 0x64)
	for id in [32, 33]:
		go(7, 30)
		ji_inn()
		equip()
		go(15, 29)
		go(320, 29)
		go(7, 30)
		go(286, 72)
		ferry(D)
		if id == 32:
			go(306, 95)
			fight(6)
			go(304, 106)
			fight(7)
		if guest == id or stop:
			break
		revive()
		go(304, 114)
		fight(8)
		go(319, 20)
		go(16, 8)
		meet(7, 5)
		meet(9, 5)
	go(304, 113)
	if stop:
		return
	# 与日版受控样本相同，客将已阵亡。清掉测试档中的药以核对不会补送。
	army.set_troops(guest, 0)
	f.update_walk()
	for rows in [f.s.armory] + f.s.order.map(func(i): return army.bag(i)):
		for i in range(rows.size() - 1, -1, -1):
			if rows[i][0] == 98:
				rows.remove_at(i)
	reload_here()
	wins = [8]
	walk(D)
	prepare_battle(8)
	var start_gold: int = f.s.gold
	super.fight(8)
	if "--expect-loss" in opts:
		check(f.s.gold == start_gold and army.active() == [1], "only Liu Bei restored")
		check(c.code == "16" and cell() == Vector2i(7, 6), "max level defeat returns to Jizhou")
		check(not f.s.flags.get("done_8", false) and not army.standing(guest), "no clear or revival")
		check(f.s.order == [1, 7, guest] and visitor_wins.is_empty(), "guest remains in roster")
		reload_here()
		return
	check(f.fight.ended == "win" and f.s.gold > start_gold, "first victory recorded")
	check(f.s.order == [1, 7] and not f.s.members.has(str(guest)), "fallen guest withdrawn")
	check(cell() == Vector2i(319, 21) and visitor_wins.is_empty(), "no spells on an absent guest")
	if stop:
		return
	here("客将缺席取胜，收兵退回冀州")
	check(not c.roster.carries(98), "no extra medicine")
	var money := [f.s.gold, f.s.xp]
	reload_here()
	check(money == [f.s.gold, f.s.xp], "no repeated reward")
	go(319, 20)
	go(16, 8)
	meet(7, 5)
	if guest == 32:
		meet(9, 5)
		check(f.s.members.has("33") and not f.s.flags.get("done_8", false), "Wen Chou can fight")
	else:
		city("19")
		check(c.view == "guan" and c.step == c.Two.Step.GUAN_LEAVE, "letter reaches Guan Yu")
	reload_here()


func retry_baima(guest: int):
	# 仅构造战前客将阵亡。战斗、败退、购物、复活、再渡河和切换关羽都按正常指令走。
	super.go(304, 113)
	if stop:
		return
	fallen_trial = guest
	army.set_troops(guest, 0)
	f.update_walk()
	reload_here()
	walk(D)
	fight(8)
	fallen_trial = 0
	check(c.code == "16" and cell() == Vector2i(7, 6), "Jizhou after party wipe")
	check(army.active() == [1] and f.s.members.has(str(guest)), "only Liu Bei revived")
	check(not f.s.flags.get("done_8", false), "first battle repeatable")
	if stop:
		return
	here("客将阵亡后团灭，冀州复归")
	reload_here()
	meet(7, 5)
	check(f.s.order == [1, 7, guest] and not army.standing(guest), "audience cannot skip battle")
	go(7, 30)
	city("10")
	shop(7, 22, [[98, 1, 2]])
	revive_by_menu(guest)
	revive_by_menu(7)
	ji_inn()
	reload_here()
	go(15, 29)
	go(320, 29)
	go(7, 30)
	go(286, 72)
	ferry(D)
	check(army.standing(guest) and c.code == "00", "return to Baima with guest")
	retried.append(guest)


func fan():
	load_game(6)
	if scenario == "front":
		wins = [41]
	to_fan()
	if scenario == "bag":
		fetch_stratagem()
		go(17, 0)
		wins = [42]
		contact(241, 230, 42)
	else:
		go(17, 0)
	check(f.s.flags.get("fan_taken", false), "fan gate")
	reload_here()
	go(241, 230)
	city("44")
	go(15, 29)
	cave()
	city("00")


func zhanglu():
	load_game(10)
	to_wang()
	go(7, 29)
	if scenario == "zhang_old":
		go(119, 82, true)
		f.s.flags.done_60 = true
		check(f.records.write(13) and f.records.restore(13), "legacy Zhang Lu victory")
		check(f.s.flags.get("zhanglu_done", false), "legacy entry unlocked")
		go(119, 82)
		city("4C")
		go(15, 29)
	elif scenario == "zhang":
		wins = [60]
		contact(119, 82, 60)
		check(f.s.flags.get("zhanglu_done", false), "first victory opens gate")
	else:
		go(119, 82)
		fight(60)
		wins = [61]
		contact(119, 82, 61)
	no()
	check(
		f.current.get("id") == "confirm" and not f.s.flags.get("yang_invited", false),
		"decline before accepting"
	)
	respond()
	reload_here()
	check(
		f.s.flags.get("zhanglu_done", false) and f.s.flags.get("yang_invited", false),
		"handover and invitation"
	)
	if cell() == Vector2i(119, 82):
		walk(D)
	go(119, 82)
	city("4C")


func anding_ambush():
	if scenario in ["tian_first", "tian_defeat"]:
		contact(193, 123, 95)
		reload_here()
		if not f.fight.jp_orders:
			arrange_line([8, 11, 123, 87, 102, 4, 6])
			advise(87)
	contact(203, 144, 93)
	if scenario == "anding_first":
		contact(193, 123, 95)
		reload_here()
	check(f.s.flags.get("ji_done", false) and f.s.flags.get("done_95", false), "physician enabled")
	check(f.s.flags.recovery == 24, "Anding after both battles")
	go(203, 144)
	go(7, 7)
	city("R47-28")
	check(app.people.by_role(293) != null, "Ji Ping present after victory")
	meet(13, 3)
	check(f.s.flags.get("doctor_letter", false), "received letter after early win")
	reload_here()
	if scenario == "tian_first":
		go(5, 14)
		stay(19, 22)
		if not f.fight.jp_orders:
			advise(8)
		go(7, 7)
		city("R47-28")
	after_doctor()
	if scenario == "tian_defeat":
		check(recovered, "field defeat after doctor")
	reload_here()
	check(f.s.flags.get("mother_done", false) and f.s.order.has(18), "Jiang Wei")


func yuejun():
	load_game(13)
	wins = [77]
	walk(D)
	go(84, 201)
	stay(11, 27)
	go(7, 30)
	contact(87, 185, 77)
	reload_here()
	go(87, 185)
	city("49")
	check(f.s.flags.get("done_78", false), "no second battle")
	meet(15, 12)
	go(15, 0)
	city("00")


func to_lu(book := true):
	super.to_lu(book and scenario != "valley_no_book")


func run():
	for arg in opts:
		if arg.begins_with("--case="):
			scenario = arg.trim_prefix("--case=")
	launch()
	real = "--real" in opts
	watch_loss = opt_number("--watch-loss=", -2)
	match scenario:
		"xu", "retake":
			wins = [4, 5]
			xuzhou()
			reload_here()
			if scenario == "retake":
				walk(D)
				go(321, 118)
				fight(5)
				check(f.s.flags.get("retook_city", false), "retook Xuzhou")
				reload_here()
				go(321, 118)
				city("02")
				go(21, 29)
			north_to_jizhou()
			city("10")
		"baima":
			load_game(1)
			wins = [8]
			baima()
			if not real or "--gear" in opts:
				check(visitor_wins == [32, 33], "both guest challenges")
			check(injected.count(8) + played.count(8) == 2 and c.view == "guan", "two guests resolved")
			reload_here()
		"baima_down":
			load_game(1)
			baima()
			check(retried == [32, 33] and battles.count(8) == 4 and c.view == "guan", "both retries")
			reload_here()
		"baima_clear":
			clear_with_fallen(opt_number("--guest=", 32))
		"passes":
			load_game(1)
			wins = [14, 15]
			part2()
			reload_here()
		"bowang":
			load_game(2)
			wins = [23]
			to_bowang()
			reload_here()
			return_to_xinye()
		"scenes":
			load_game(5)
			wins = [28, 29, 30, 31, 44]
			part6()
			reload_here()
			part7()
			check(scene_wins == [32, 43] and f.s.flags.get("fan_taken", false), "both scenes completed")
			reload_here()
		"red":
			load_game(5)
			wins = [28]
			part6()
			reload_here()
		"pursuit":
			load_game(5)
			wins = [29, 30, 31]
			part6()
			reload_here()
		"front", "bag":
			fan()
		"south":
			load_game(7)
			wins = [48, 50]
			part8()
			reload_here()
		"rebel":
			load_game(8)
			wins = [53]
			part9()
			reload_here()
		"zhang", "zhang_retry", "zhang_old":
			zhanglu()
		"luofeng":
			load_game(11)
			wins = [66, 67]
			part12()
			reload_here()
		"ba":
			load_game(12)
			wins = [69]
			part13()
			reload_here()
		"yuejun":
			yuejun()
		"tian_first", "anding_first", "tian_defeat":
			wins = [95]
			load_game(15)
			part16()
		"street":
			load_game(16)
			wins = [101, 102, 103, 104, 105]
			part17()
			reload_here()
		"capital":
			# 以过河后的实走记录检查连战、宿屋、觐见和片尾。第一阵直连，不结算两次。
			load_game(21)
			wins = [124, 123]
			part22()
			if not real:
				check(injected == wins, "Luoyang waves in order")
			reload_here()
		"valley", "valley_no_book":
			load_game(17)
			wins = [109, 111, 112]
			part18()
			reload_here()
			check(c.roster.carries(0x6a) == (scenario == "valley"), "rain book stays optional")
			check(c.step == c.Six.Step.WEI and f.s.flags.get("lu_report", false), "Lu messenger after victory")
		_:
			check(false, "unknown case")
	if watch_loss != -2:
		print("OBSERVED ", watch_loss, " checks=", checks, " status=", "PASS" if loss_verified else "FAIL")
		quit(int(not loss_verified))
		return
	print(
		"EARLY ",
		scenario,
		" forced=",
		injected,
		" played=",
		played,
		" checks=",
		checks,
		" status=",
		"FAIL" if stop else "PASS"
	)
	quit(int(stop))
