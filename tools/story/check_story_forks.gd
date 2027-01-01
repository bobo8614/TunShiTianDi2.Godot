extends "res://tools/support/play_story.gd"
## 从未改写的连续流程存档起步。分支检查点与正式流程分别存放。
var FORKS := flow_root.path_join("forks/")
var branch_name := ""
var saved := {}
var branches := []


func load_game(slot: int):
	super.load_game(slot)
	# 分支要先战败再打赢。仅为这些回归场景固定随机序列，战斗仍走游戏指令。
	if branch_name == "hu" or (f.fight.jp_orders and branch_name == "arrow_last"):
		army.rng.seed = 20261226
	if not f.fight.jp_orders and branch_name == "powder":
		army.rng.seed = 20261227


func fight(expected: int):
	# 分支要重现指定的存活和团灭组合。只固定这些回放的战前随机序列。
	if not stop:
		var jp: bool = f.fight.jp_orders
		if (
			expected in [65, 67]
			and ((jp and branch_name == "arrow_last") or (not jp and branch_name in ["arrow", "arrow_han"]))
		):
			army.rng.seed = 20261225
		if jp and expected == 81 and defeat != 81 and branch_name == "luo":
			army.rng.seed = 20261226
		if expected == 62 and not jp and branch_name in ["zhang_lu", "wang"]:
			army.rng.seed = 20261225
		if expected == 93 and jp and branch_name == "anding":
			army.rng.seed = 20261225
		if expected == 51 and not jp and branch_name == "south_w" and f.s.level <= 37:
			army.rng.seed = 20261225
	super.fight(expected)


func savepoint(slot: int):
	if stop:
		return
	check_field()
	check(f.records.write(slot), "save fork %d " % slot + f.records.save_error)
	saved[slot] = [army.rng.state, stage(), stat()]


func resume_point(slot: int):
	if stop:
		return
	check(f.records.restore(slot), "restore fork " + str(slot))
	if stop:
		return
	army.rng.state = saved[slot][0]
	check(
		stage() == saved[slot][1] and stat() == saved[slot][2],
		"mismatch " + stage() + " expected " + str(saved[slot])
	)


func reload_game():
	savepoint(15)
	resume_point(15)


func mark(label: String):
	if stop:
		return
	here(label)
	branches.append(label)
	trace("fork", label, true)
	pathlog.flush()


func reject():
	if stop:
		return
	pages()
	check(f.current.get("id") == "confirm", "expected question")
	select(1)
	pages()


func through_qin():
	if stop:
		return
	if c.code == "1B":
		go(5, 23)
	city("00")
	check(c.step == c.Two.Step.QIN_QI, "cleared Xingyang")
	check(cell() == Vector2i(279, 108), "north passage")
	reload_game()
	recover()
	# 王植会用减策计。谋略不足时使用关羽随身的赤心丹过孟津。
	for i in 3:
		if stop or army.member(2).hp * 5 >= army.maximum(2) * 4 or bag_index(2, 84) < 0:
			break
		var before: int = army.member(2).hp
		use_pack(2, 84)
		check(army.member(2).hp > before, "medicine before Mengjin")
	go(280, 93)
	fight(13)
	check(c.step == c.Two.Step.FERRY, "Qin Qi")
	go(280, 91)
	ferry(U)
	check(cell() == Vector2i(286, 72), "reached Hebei")


var defeat := -2
var reject_bag := false
var gate_escape := false
var decline_zhou := false


func combat_turn(group: int):
	if group == 15 and decline_zhou and f.current.id == "confirm":
		check(f.current.title == "收周仓为步卒？", "Zhou Cang petition in battle")
		select(1)
		return
	if branch_name == "bow_ambush" and group == 23 and defeat != 23:
		if f.current.id == "result" and f.fight.ended == "lose":
			trace("result", [group, f.fight.ended, stat()])
			key()
			return
		if bow_withdraw and f.current.id == "battle":
			select(5)
			return
		if f.s.advisor == 8 and f.current.id in ["battle", "action"] and f.chosen.id == 8:
			order_tactics()
			return
		if f.current.id in ["battle", "action"] and f.fight.round_no <= 3:
			select(0 if f.current.id == "battle" else 4)
			return
		if f.current.id == "play" and f.fight.story_page and not f.fight.actor.id in bow_relief:
			bow_relief.append(f.fight.actor.id)
	if gate_escape and group == 5 and f.current.id == "result" and f.fight.ended == "lose":
		check(f.fight.round_no == 1, "Cao Cao preemptive attack")
		trace("result", [group, f.fight.ended, stat()])
		key()
		return
	if group == 42:
		check(f.current.id != "confirm", "manual stratagem only")
		if reject_bag:
			check(c.roster.carries(0x77) and f.fight.timed_exit.is_empty(), "keep unopened stratagem")
	# 水门只有两人，张飞持械出击，庞统集中用计。
	if group == 65 and branch_name in ["arrow", "arrow_han"] and f.current.id in ["battle", "action"]:
		if f.chosen.id == 3:
			select(0)
		else:
			order_tactics()
		return
	# 先保住三人，再在北门守军战验证火药壶用过后战败重试。
	if branch_name == "powder" and group == 79 and f.current.id in ["battle", "action"]:
		if f.fight.jp_orders and f.fight.round_no <= 3:
			select(0)
		else:
			order_tactics()
		return
	# 援军独胜时从第一轮起尝试退却，等待火攻取胜。两条败退路线先出击一轮。
	if branch_name == "arrow_last" and group == 67 and f.current.id == "battle":
		select(5)
		return
	if (
		branch_name in ["arrow", "arrow_han"]
		and group == 67
		and f.fight.round_no == 1
		and f.current.id in ["battle", "action"]
	):
		select(0)
		return
	if branch_name == "arrow_han" and group == -1 and f.current.id == "battle" and f.s.order == [3]:
		select(5)
		return
	if defeat != -2 and group == defeat:
		# 首将普攻，后续部将防御。总攻在 8 倍经验下常能先打倒王植，无法触发败退。
		if group in [-1, 12] and f.current.id in ["battle", "action"]:
			select(0 if f.current.id == "battle" else 4)
			return
		if f.current.id == "battle":
			select(5 if group in [18, 23, 42, 53, 62, 67, 69, 70, 71, 73, 80, 81, 123, 124] else 1)
			return
		if f.current.id == "result":
			trace("result", [group, f.fight.ended, stat()])
			if group != -1:
				check(f.fight.ended == "lose", "expected loss " + str(group))
			key()
			return
	if group == 106 and branch_name == "jieting" and f.current.id in ["battle", "action"]:
		select(0)
		return
	if (
		group == 39
		and branch_name == "nan"
		and f.current.id in ["battle", "action"]
		and f.chosen.iq > 145
		and f.fight.available_tp() >= 24
	):
		select(2)
		select(2)
		if f.current.id == "target":
			select(0)
		return
	if (
		(
			group in [33, 34, 38, 39, 54]
			or (branch_name.begins_with("south_") and group in [45, 46, 47, 49, 51, 52, 53, 55])
		)
		and f.current.id in ["battle", "action"]
	):
		order_tactics()
		return
	super.combat_turn(group)


func fire_inn(has_letter: bool):
	if stop:
		return
	check(c.code == "1B" and c.step == c.Two.Step.XINGYANG, "inn accessible")
	var used: bool = f.s.flags.get("hu_letter_used", false)
	go(5, 4)
	city("1F")
	reload_game()
	check(c.inn_ambush() and c.battle_allowed(12), "fire survives indoor save")
	go(12, 5)
	facing(U)
	var cash: int = f.s.gold
	var guan: int = army.member(2).hp
	var spent: int = f.s.spent
	var prior: Dictionary = f.s.flags.duplicate(true)
	for back in [true, false]:
		action()
		check(f.current.get("id") == "inn" and f.inn.burning, "offer before paying")
		if stop:
			return
		if back:
			key(KEY_X)
		else:
			select(1)
		for tick in 250:
			if not f.inn.active:
				break
			ui.advance(TICK)
			if f.inn.ready and f.inn.line == f.inn.REFUSE and f.inn._closing < 0:
				key()
		check_field()
		check(
			c.code == "1F" and c.inn_ambush() and f.s.flags == prior,
			"refusing does not trigger fire or close the inn"
		)
		check(
			f.s.gold == cash and army.member(2).hp == guan and f.s.spent == spent,
			"refusal costs and restores nothing"
		)
	action()
	check(f.current.get("id") == "inn", "inn")
	if stop:
		return
	var price: int = f.inn.price
	check(price == f.town_data().inn * 2, "room for Guan Yu and the ladies")
	select(0)
	var fire := []
	for t in 1000:
		if not f.inn.active:
			break
		ui.advance(TICK)
		if f.inn.line == f.inn.FIRE and f.inn.ready and f.inn._closing < 0:
			trace("fire", ui.words.text, true)
			fire.append(ui.words.text)
			key()
	check(fire == f.inn.FIRE_TEXT.map(f.chinese.display), "burning inn " + str(fire))
	check(
		f.s.gold == cash - price and army.member(2).hp == guan and f.s.spent == spent,
		"exactly one payment, fire before healing"
	)
	check(c.code == "00" and app.history.is_empty() and f.combat and f.fight.fixed == 12, "Wang Zhi ambush")
	fight(12)
	if stop:
		return
	if defeat == 12:
		defeat = -2
		check(not c.Two.won(f.s.flags, 12) and c.step == c.Two.Step.QIN_QI, "one fire, no false victory")
		return
	check(c.Two.won(f.s.flags, 12) and c.roster.carries(0x70) == has_letter, "ambush resolved")
	reload_game()
	check(
		c.roster.carries(0x70) == has_letter and f.s.flags.get("hu_letter_used", false) == used,
		"victory never hands over a letter on reload"
	)
	through_qin()


func pass_after_fire_loss(handed: bool):
	# 主将的第一项是直接攻击，手动卸下装备等待火攻，复活后重新装备。
	army.equip_set(2, false)
	defeat = 12
	fire_inn(false)
	check_field()
	here("火攻战败")
	reload_game()
	check(c.code == "R45-20" and cell() == Vector2i(6, 4), "Hu Hua after defeat")
	check(
		not c.roster.carries(0x70) and f.s.flags.get("hu_letter_used", false) == handed,
		"letter state after defeat"
	)
	# $A198 复活关羽只写 $80，不能沿用阵亡前的军师身份。经行军菜单重新任命后才能施计。
	check(f.s.advisor == 0 and army.member(2).hp > 0, "Guan Yu revived without appointment")
	army.equip_set(2, true)
	advise(2)
	go(9, 15)
	go(24, 30)
	go(274, 123)
	if c.code in ["1A", "P37-5"]:
		go(23, 29)
	go(279, 108)
	pages()
	check_field()
	check(c.code == "1B" and cell() == Vector2i(5, 22) and app.story_mask != 0, "burned pass after defeat")
	go(5, 5)
	reload_game()
	check(not app.people.by_role(270) and not c.battle_allowed(12), "no escort or second fire")
	through_qin()
	check(not c.Two.won(f.s.flags, 12) and c.Two.won(f.s.flags, 13), "Qin Qi after losing to Wang Zhi")


func hu():
	load_game(1)
	f.records.folder = "user://hu_routes"
	baima()
	check(c.code == "00" and c.view == "guan", "at gate")
	savepoint(1)
	for visit in range(3):
		if stop:
			return
		if visit > 0:
			resume_point(1)
			hu_hua(visit == 2)
		else:
			check(not f.s.flags.get("hu_lodged", false), "skip Hu Hua")
		savepoint(2)
		passes()
		select(1)
		leave_temple()
		if visit < 2:
			check_field()
			check(not c.roster.carries(0x70) and not f.s.flags.get("hu_letter", false), "no phantom letter")
			reload_game()
			if visit == 0:
				savepoint(4)
				pass_after_fire_loss(false)
				mark("未持家书战败 → 胡华家读档 → 过荥阳废墟 → 渡河北")
				resume_point(4)
			fire_inn(false)
			mark(["直接过关不拜访胡华", "只借宿不领取家书"][visit] + " → 馆驿火攻 → 战王植 → 渡河北")
		else:
			savepoint(6)
			fire_inn(true)
			mark("持信不再找胡班 → 馆驿火攻 → 战王植 → 渡河北")
			resume_point(6)
			talk(6, 5)
			reject()
			check(c.roster.carries(0x70), "kept letter")
			savepoint(3)
			meet(6, 5)
			check(not c.roster.carries(0x70) and not c.Two.won(f.s.flags, 12), "reoffer letter")
			savepoint(5)
			through_qin()
			mark("先拒交再交信 → 直接出关 → 渡河北")
			resume_point(5)
			fire_inn(false)
			mark("交信后存读 → 馆驿火攻 → 战王植 → 渡河北")
			resume_point(5)
			pass_after_fire_loss(true)
			mark("交信后战败 → 胡华家读档 → 过荥阳废墟 → 渡河北")
			resume_point(3)
			fire_inn(true)
			mark("持信拒交 → 馆驿火攻 → 战王植 → 渡河北")
	for drinks in range(1, 4):
		resume_point(2)
		passes()
		var hp: int = army.member(2).hp
		for i in drinks:
			yes()
			hp = hp >> 1
			check(army.member(2).hp == hp, "wine " + str(i + 1))
		if drinks < 3:
			reject()
		leave_temple()
		meet(6, 5)
		through_qin()
		mark("饮酒%d次 → 击败卞喜 → 交信 → 渡河北" % drinks)


func walk(d: Vector2i):
	if (
		not stop
		and branch_name == "arrow_han"
		and f.s.order == [3]
		and f.s.smoke == 0
		and bag_index(3, 94) >= 0
		and c.code in ["00", "68", "69", "6A"]
	):
		use_pack(3, 94)
	if (
		branch_name == "bow_return"
		and f.s.flags.get("done_23", false)
		and c.step == c.Three.Step.BOWANG
		and not stop
	):
		trace("return_step", dir(Vector2(d)))
	super.walk(d)


func bow_ambush():
	load_game(2)
	f.records.folder = "user://bow_ambush"
	before_bowang()
	savepoint(2)
	# 路上败退时只复归孔明，已布下的伏兵仍在原位，不恢复博望坡前的全队。
	defeat = -1
	for i in 10:
		if stop or c.code != "05":
			break
		go(43 if i % 2 == 0 else 60, 9)
	defeat = -2
	check(c.code == "3F" and cell() == Vector2i(7, 7) and f.s.order == [8, 11], "on the way to Bowang")
	check(army.active() == [8] and army.member(8).hp == army.maximum(8), "Zhuge revived alone")
	check(army.Deployment.ambush(f.s) and not f.s.flags.get("done_23", false), "ambush still arranged")
	reload_game()
	mark("伏兵已就位 → 坡前遇敌团灭 → 新野大殿读档 → 孔明复归，赵云待救")
	# 不救赵云，沿原路回到曹仁面前，不改存档和兵力。
	if stop:
		return
	go(7, 14)
	go(15, 29)
	go(217, 161)
	city("05")
	go(40, 9)
	for id in f.s.order:
		army.equip_set(id, false)
	savepoint(4)
	# 曹仁选择目标有随机性。以正常读档保留已消耗的随机数，检验两种战后阵容。
	var seen_outcomes := {}
	for attempt in 24:
		if attempt:
			check(
				f.records.restore(4) and stage() == saved[4][1] and stat() == saved[4][2], "rematch Cao Ren"
			)
			bow_relief.clear()
		if seen_outcomes.has(false) and not f.fight.jp_orders:
			army.equip_set(8, true)
			advise(8)
		bow_withdraw = not seen_outcomes.has(false)
		talk(39, 9)
		fight(23)
		bow_withdraw = false
		if stop:
			return
		if f.fight.ended == "lose":
			check(
				c.code == "3F" and cell() == Vector2i(7, 7) and not f.s.flags.get("done_23", false),
				"Cao Ren rematch after total defeat"
			)
			continue
		check(bow_relief == [2, 3, 9], "all reinforcements after loss")
		var standing: bool = army.member(8).hp > 0
		var active: Array = [8, 2, 3, 9, 12] if standing else [2, 3, 9, 12]
		check(not army.member(11).hp and army.active() == active, "relief after Zhuge fought alone")
		if not seen_outcomes.has(standing):
			reload_game()
			check(army.active() == active, "injuries survive save and reload")
			mark("不救赵云 → 孔明独自迎敌后存活 → 伏兵归队 → 读档保留伤亡" if standing else "不救赵云 → 孔明独自迎敌后倒下 → 伏兵获胜 → 读档保留伤亡")
			seen_outcomes[standing] = true
		if seen_outcomes.size() == 2:
			break
	check(seen_outcomes.size() == 2, "both Zhuge outcomes")
	resume_point(2)
	bow_relief.clear()
	talk(39, 9)
	fight(23)
	check(
		c.code == "05" and f.s.order == [8, 11, 2, 3, 9, 12] and f.s.flags.get("done_23", false),
		"full reinforcements"
	)
	check(bow_relief == [2, 3, 9], "three volleys " + str(bow_relief))
	reload_game()
	mark("博望守至第三轮 → 关羽、张飞、关平依次现身 → 周仓补入行军队列")


var bow_relief := []
var bow_withdraw := false


func bow_return():
	load_game(2)
	f.records.folder = "user://bow_return"
	disturb_at = 119
	to_bowang()
	savepoint(2)
	resume_point(2)
	check(f.s.order == [8, 11, 2, 3, 9, 12], "before reporting")
	return_to_xinye()
	savepoint(3)
	for pos: Vector2i in [Vector2i(7, 7)]:
		if stop:
			return
		resume_point(3)
		check(1 in f.s.reserve and app.people.by_role(1) != null, "Liu Bei remains")
		go(pos.x, pos.y)
		facing(Vector2i(7, 6) - pos)
		action()
		check(
			(
				c.step == c.Three.Step.COMPLETE
				and f.s.order == [11, 2, 3, 9, 12, 1]
				and army.member(1).hp == army.maximum(1)
			),
			"report " + str(pos)
		)
		var messenger = app.people.by_role(320)
		check(
			(
				messenger != null
				and messenger.id == 257
				and Vector2i(messenger.at / 16) == pos + Vector2i(1, -1)
				and messenger.face == Vector2.LEFT
			),
			"messenger at " + str(pos)
		)
		check(not app.people.by_role(1) and app.people.by_role(272) != null, "garrison")
		reload_game()
		go(7, 14)
		check(c.chapter == 4 and c.code == "3B", "leave hall")
		walk(D)
		go(14, 9)
		city("3F")
		check(
			not app.people.by_role(320) and not app.people.by_role(1) and app.people.by_role(272) != null,
			"fresh hall after return"
		)
		mark("报捷站在" + str(pos) + " → 来使入殿 → 刘备归队 → 读档出入殿")
	resume_point(2)
	go(64, 9)
	city("00")
	for id in f.s.order:
		army.equip_set(id, false)
	defeat = -1
	for t in 12:
		if stop or c.code != "00":
			break
		go(232, 140)
		if c.code == "00":
			go(217, 160)
	defeat = -2
	check(
		(
			c.code == "3F"
			and cell() == Vector2i(7, 7)
			and f.s.flags.get("done_23", false)
			and f.s.order == [8, 11, 2, 3, 9, 12]
		),
		"Bowang recovery after victory"
	)
	reload_game()
	talk(7, 6)
	check(c.step == c.Three.Step.COMPLETE and f.s.order == [11, 2, 3, 9, 12, 1], "report after recovery")
	mark("博望捷报途中团灭 → 新野读档 → 免重复出战 → 正常报捷")


func gucheng_first():
	load_game(1)
	f.records.folder = "user://gucheng_first"
	baima()
	hu_hua()
	passes()
	reject()
	leave_temple()
	meet(6, 5)
	through_qin()
	go(296, 48)
	fight(14)
	recover()
	savepoint(1)
	for refused in [false, true]:
		if stop:
			return
		if refused:
			resume_point(1)
			decline_zhou = true
			contact(296, 48, 15)
			decline_zhou = false
		check(not f.s.members.has("12") and c.Two.won(f.s.flags, 15) == refused, "not yet joined")
		go(353, 35)
		pages()
		check(
			c.code == "00" and c.Two.won(f.s.flags, 16) and app.people.by_role(248) != null and not f.combat,
			"Gucheng challenges without Zhou Cang"
		)
		if stop:
			return
		reload_game()
		talk(350, 36)
		fight(17)
		check(
			c.Two.won(f.s.flags, 17) and c.step == c.Two.Step.BANDITS,
			"Cai Yang defeated, Zhou Cang still missing"
		)
		go(353, 35)
		city("18")
		meet(26, 13)
		reload_game()
		meet(27, 13)
		check(
			c.step == c.Two.Step.BANDITS and 3 in f.s.order and 11 in f.s.order and 12 not in f.s.order,
			"two joined without Zhou"
		)
		equip()
		go(26, 21)
		go(320, 29)
		go(7, 21)
		meet(3, 2)
		check(
			c.view == "guan" and c.step == c.Two.Step.BANDITS and not ui.busy(),
			"Guan Ding still requires all three"
		)
		go(8, 14)
		go(7, 30)
		reload_game()
		go(296, 48)
		if refused:
			city("06")
			visit_zhou()
			go(23, 26)
		else:
			fight(15)
			if not f.s.members.has("12"):
				go(296, 48)
				visit_zhou()
				go(23, 26)
		check(c.step == c.Two.Step.GUANDING and 12 in f.s.order, "Zhou joined last")
		reload_game()
		go(320, 29)
		go(7, 21)
		meet(3, 2)
		city("20")
		check(
			c.view == "liu" and f.s.order == [1, 7, 9] and c.step == c.Two.Step.ESCAPE,
			"message delivered after all three joined"
		)
		mark(("先拒收周仓" if refused else "先不打周仓") + " → 古城战蔡阳 → 收赵云张飞 → 关定等候 → 补收周仓 → 关平送信")


func manor():
	load_game(1)
	f.records.folder = "user://reverse_manor"
	baima()
	hu_hua()
	passes()
	reject()
	leave_temple()
	meet(6, 5)
	through_qin()
	go(296, 48)
	fight(14)
	recover()
	go(296, 48)
	fight(15)
	if not f.s.members.has("12"):
		go(296, 48)
		visit_zhou()
	if c.code == "06":
		go(23, 26)
	go(353, 35)
	pages()
	check(16 not in battles and not f.combat and app.people.by_role(248) != null, "Gucheng dialogue")
	reload_game()
	go(353, 35)
	pages()
	check(16 not in battles and not f.combat and app.people.by_role(248) != null, "Gucheng repeat")
	talk(350, 36)
	fight(17)
	go(353, 35)
	meet(27, 13)
	check(
		c.step == c.Two.Step.GUCHENG and app.people.by_role(11) != null and app.people.by_role(3) == null,
		"Zhang alone"
	)
	reload_game()
	go(26, 21)
	walk(D)
	go(353, 35)
	meet(26, 13)
	check(c.step == c.Two.Step.GUANDING and f.s.order.has(3) and f.s.order.has(11), "both arrived")
	mark("古城只对白 → 读档再问 → 蔡阳战 → 先收张飞 → 离城重进再收赵云")
	equip()
	go(26, 21)
	go(320, 29)
	go(7, 21)
	meet(3, 2)
	city("20")
	check(f.s.order == [1, 7, 9], "messenger and Chen")
	for id in f.s.order:
		check(army.member(id).hp == army.maximum(id), "messenger HP " + str(id))
	go(5, 10)
	meet(15, 27)
	check(not f.s.flags.get("ji_gate_open", false), "permission required")
	go(16, 8)
	meet(7, 5)
	check(not f.combat and f.s.flags.get("yuan_permission", false), "no palace battle")
	reload_game()
	go(7, 30)
	meet(15, 27)
	check(f.s.flags.get("ji_gate_open", false), "guards moved")
	savepoint(14)
	defeat = 18
	go(15, 29)
	city("00")
	fight(18)
	defeat = -2
	check(
		(
			c.code == "13"
			and cell() == Vector2i(3, 3)
			and f.s.flags.get("guo_survived", false)
			and not f.s.flags.has("done_18")
		),
		"Guo Tu loss continues"
	)
	check(army.active() == [1] and army.member(7).hp == 0 and army.member(9).hp == 0, "only Liu Bei recovers")
	reload_game()
	go(6, 2)
	meet(11, 8)
	meet(13, 8)
	check(f.s.order == [1, 7, 9, 2, 12, 3, 11], "order after rescue")
	go(14, 10)
	go(8, 14)
	go(7, 30)
	pages()
	city("21")
	mark("郭图战撤退失败至全灭 → 关定家救醒 → 读档与关张会合 → 正常转入荆州")
	resume_point(14)
	go(15, 29)
	city("00")
	fight(18)
	mark("关平送信 → 守卫先阻拦 → 袁绍辞行后存读 → 开门存读 → 城外迎战郭图")
	go(320, 29)
	go(7, 21)
	go(6, 2)
	meet(13, 8)
	trace("arrival", "张赵归队", true)
	check(f.s.order == [1, 7, 9, 3, 11], "Zhang and Zhao first")
	reload_game()
	go(14, 10)
	meet(3, 2)
	check(not f.s.flags.get("guan_ping_adopted", false), "wait for Guan")
	go(8, 14)
	go(7, 30)
	city("00")
	check(c.chapter == 2, "not a premature transition")
	go(320, 29)
	go(7, 21)
	go(6, 2)
	check(app.people.by_role(3) == null and app.people.by_role(2) != null, "only Guan waiting")
	meet(11, 8)
	trace("arrival", "关周归队", true)
	check(f.s.order == [1, 7, 9, 3, 11, 2, 12], "Guan and Zhou last")
	reload_game()
	mark("关定庄先收张赵 → 半途离村重返 → 关羽周仓排在队尾")
	go(14, 10)
	go(8, 14)
	go(7, 30)
	pages()
	city("21")
	check(
		not f.s.flags.get("guan_ping_adopted", false) and f.s.order == [1, 2, 3, 9, 12, 7, 11],
		"no adoption into Jingzhou"
	)
	reload_game()
	mark("不收关平为义子 → 直接离村 → 荆州殿中重新排队")


func run():
	launch()
	branch_name = "hu"
	for arg in opts:
		if arg.begins_with("--case="):
			branch_name = arg.trim_prefix("--case=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FORKS))
	pathlog = FileAccess.open(FORKS + branch_name + ".jsonl", FileAccess.WRITE)
	call(branch_name)
	pathlog.close()
	print(
		"FORK ",
		branch_name,
		" checks=",
		checks,
		" routes=",
		branches,
		" steps=",
		steps,
		" battles=",
		battles,
		" status=",
		"FAIL" if stop else "PASS"
	)
	quit(int(stop))


func li_hui():
	go(134, 145)
	go(25, 4)
	city("S45-24")


func leave_li():
	go(5, 14)
	go(25, 15)


func open_secret():
	go(137, 125)
	action()
	city("54")
	check(cell() == Vector2i(40, 53) and app.facing[0] == Vector2.RIGHT, "secret stair facing")
	go(14, 55)
	city("55")
	check(app.story_mask == 0, "maze reset")


func maze_in():
	go(54, 38)
	go(54, 30)
	go(25, 23)
	go(59, 8)
	city("56")


func maze_back():
	go(43, 8)
	city("55")
	check(app.story_mask == 0, "fresh maze from treasure")
	go(54, 24)
	go(25, 23)
	go(54, 30)
	go(54, 38)
	go(30, 55)
	go(40, 53)
	city("00")
	check(cell() == Vector2i(137, 125), "secret exit")


func tomb():
	load_game(10)
	f.records.folder = "user://tomb_routes"
	go(7, 30)
	go(15, 29)
	savepoint(1)
	inspect(137, 125)
	check(c.code == "00" and not f.s.flags.get("tomb_mark", false), "cannot enter without mark")
	li_hui()
	talk(13, 3)
	reject()
	check(not f.s.flags.get("tomb_mark", false), "refuse identification")
	reload_game()
	check(not f.s.flags.get("tomb_mark", false) and c.roster.carries(0x6f), "retain unmarked map")
	leave_li()
	inspect(137, 125)
	city("00")
	mark("未获指点、拒绝表明身份 → 读档仍无入口")
	resume_point(1)
	li_hui()
	meet(13, 3)
	check(f.s.flags.get("tomb_mark", false), "mark from Li Hui")
	leave_li()
	go(137, 125)
	savepoint(2)
	open_secret()
	go(54, 38)
	go(54, 30)
	go(25, 23)
	go(24, 21)
	go(39, 21)
	check(f.s.flags.get("tomb_floor", 0) > 0, "walls changed")
	reload_game()
	check(f.s.flags.get("tomb_floor", 0) > 0, "walls after restore")
	magic(51, 0)
	city("00")
	check(not f.s.flags.has("tomb_floor") and cell() == Vector2i(137, 125), "shrink")
	reload_game()
	open_secret()
	mark("二层变墙 → 读档 → 缩地计 → 从入口重进")
	resume_point(2)
	open_secret()
	maze_in()
	go(61, 2)
	check(not c.roster.carries(0x7b), "letter only upon investigation")
	reload_game()
	maze_back()
	check(not c.roster.carries(0x7b), "exit without letter")
	reload_game()
	li_hui()
	meet(13, 3)
	check(not f.s.flags.get("ma_letter", false), "come back empty handed")
	leave_li()
	mark("到血书处未开箱 → 读档原路离开 → 李恢仍等候")
	go(119, 161)
	stay(9, 20)
	go(15, 29)
	reload_game()
	open_secret()
	maze_in()
	inspect(61, 2)
	check(c.roster.carries(0x7b) and f.s.found.has("317,1937"), "earned blood letter")
	reload_game()
	inspect(61, 2)
	check(c.roster.carries(0x7b), "checking twice")
	maze_back()
	li_hui()
	reload_game()
	talk(13, 3)
	check(
		not busy() and f.s.flags.get("ma_letter", false) and c.roster.carries(0x7b),
		"show the letter automatically"
	)
	reload_game()
	talk(13, 3)
	check(
		(
			not busy()
			and f.s.flags.get("ma_letter", false)
			and ui.words.text == c.text_for("424").get_slice("：", 1)
		),
		"Li Hui does not leave twice"
	)
	mark("开箱 → 读档重查 → 李恢见血书劝马超 → 再访不重复")


func jieting():
	load_game(16)
	f.records.folder = "user://ambush_routes"
	ambush_outward()
	mark("街亭南门封路")
	savepoint(1)
	var at: Vector2i = c.FieldEvents.LOCATIONS[101]
	go(at.x, at.y)
	defeat = 101
	fight(101)
	check_field()
	here("街亭团灭")
	check(
		c.code == "98" and cell() == Vector2i(7, 6) and not f.s.flags.get("bo_done", false),
		"return to Tianshui"
	)
	reload_game()
	meet(8, 5)
	check(
		(
			c.roster.carries(0x3f)
			and not f.s.advisor
			and f.s.order.back() == 8
			and 18 in f.s.reserve
			and army.member(8).hp == army.maximum(8)
		),
		"resume normal return"
	)
	mark("街亭张郃伏击团灭 → 天水读档 → 孔明归队授连弩")
	advise(8)
	arrange_line([8, 102, 87, 123, 11, 4, 6])
	go(7, 30)
	shop(19, 22, [[98, 102, 6]])
	revive()
	stay(13, 22)
	go(17, 29)
	sail(29)
	arrange_line([11, 123, 4, 6, 8, 102, 87])
	magic(27, 0)
	contact(153, 93, 106)
	mark("街亭团灭后回师再战")


func luoyang():
	load_game(21)
	f.records.folder = "user://luoyang_routes"
	savepoint(1)
	for lost in [124, 123]:
		if lost == 123:
			resume_point(1)
			prepare_luoyang()
		go(287, 121)
		defeat = lost
		fight(124)
		if lost == 123:
			# 司马兄弟可以打退我军。按实际流程回长安再出兵，直到进入第二场。
			for attempt in 7:
				if stop or c.code != "96":
					break
				luoyang_rematch()
				go(287, 121)
				fight(124)
			fight(123)
		if stop:
			return
		defeat = -2
		check(c.code == "96" and cell() == Vector2i(7, 6) and f.s.flags.recovery == 29, "return to Changan")
		check(
			(
				not f.s.flags.get("done_124", false)
				and not f.s.flags.get("done_123", false)
				and f.s.flags.get("done_122", false)
			),
			"FC $A140 clear both flags"
		)
		reload_game()
		go(7, 30)
		revive()
		stay(25, 22)
		go(23, 40)
		go(237, 102)
		go(128, 34)
		go(242, 76)
		sail(32)
		go(274, 123)
		go(23, 29)
		go(287, 121)
		check(ui.busy(), "second charge")
		check(ui.wipe.group == 124 or (f.combat and f.fight.fixed == 124), "must repeat brothers")
		mark(("司马兄弟" if lost == 124 else "司马懿") + "战败 → 长安读档 → 重渡 → 从司马兄弟重打")
		if lost == 124:
			defeat = 124
			fight(124)
			defeat = -2
			check_field()


func lu_retry():
	load_game(17)
	f.records.folder = "user://lu_retry"
	to_lu()
	go(173, 63)
	defeat = 109
	fight(109)
	defeat = -2
	check(c.code == "98" and cell() == Vector2i(7, 6) and f.s.flags.get("cao_retry", false), "routed at Lu")
	reload_game()
	go(7, 30)
	revive()
	stay(13, 22)
	go(17, 29)
	sail(29)
	go(154, 80)
	go(25, -1)
	go(165, 77)
	go(48, 51)
	xiegu(true)
	camp()
	var pass_tile := Vector2i(169, 43)
	check(
		c.FieldEvents.encounter(c.chapter, c.step, c.code, pass_tile, f.s.flags) == -1,
		"Lu defeat alone cannot open Qishan battle"
	)
	take_lu(true)
	check(
		(
			not f.s.flags.get("lu_reached", false)
			and c.FieldEvents.encounter(c.chapter, c.step, c.code, pass_tile, f.s.flags) == 111
		),
		"Lu retry victory opens Qishan before entering city"
	)
	go(173, 63)
	check(
		c.code == "90" and f.s.flags.get("done_110", false) and f.s.flags.get("lu_reached", false),
		"Lu opens after retry"
	)
	mark("鲁城曹操战败 → 天水读档 → 渡河翻越斜谷 → 迎战第二阵 → 进鲁城")


func chaisang():
	load_game(3)
	f.records.folder = "user://chaisang_routes"
	part4(false)
	reload_game()
	mark("不先议事和询问配方 → 带齐两样材料初见居民 → 再谈制火药")
	part5(false)
	reload_game()
	check(c.step == c.Four.Step.RED and not c.roster.carries(0x75), "ready for Chibi after skipped requests")
	mark("先取箭再见张昭 → 首谈筹箭 → 再谈交箭 → 连环计与赤壁出航")
	load_game(4)
	f.records.folder = "user://chaisang_routes"
	defeat_cai_mao()
	if stop:
		return
	savepoint(12)
	enter_xiangyang_after_fight()
	go(31, 14)
	go(217, 162)
	go(64, 9)
	go(245, 209)
	reload_game()
	check(
		c.ferry_route() == 11 and not c.board_if_ready(Vector2.DOWN),
		"no return route until the upstairs chest"
	)
	mark("击破蔡瑁但空手出城 → 江夏未开返航 → 读档仍须取箭")
	resume_point(12)
	# 首次入襄阳前在野外全灭，复归点仍是柴桑。退回以后须保留前往江夏的航线。
	for id in f.s.order:
		army.equip_set(id, false)
	cast_smoke = false
	defeat = -1
	for n in 80:
		if stop or c.code != "00":
			break
		go(216 if n % 2 == 0 else 204, 162 if n % 2 == 0 else 168)
	defeat = -2
	cast_smoke = true
	city("3A")
	if stop:
		return
	check(
		f.s.flags.done_26 and f.s.flags.arrows_heard and not c.roster.carries(0x75),
		"Cai Mao down but the arrows are upstairs"
	)
	for visit in 2:
		talk(9, 7)
		check_field()
		check(
			c.step == c.Four.Step.ARROWS and "\f".join(ui.pages) == c.text_for("23b"),
			"no delivery, no victory speech"
		)
		reload_game()
	go(7, 30)
	revive()
	equip()
	if not f.s.advisor:
		advise(8)
	go(24, 44)
	go(304, 218)
	ferry(U)
	go(217, 161)
	go(5, 60)
	go(203, 168)
	city("39")
	collect_arrows()
	return_from_xiangyang()
	talk(9, 7)
	check(f.current.get("extra", {}).get("items", []) == [0x75], "offer only after collecting")
	respond()
	check(c.step == c.Four.Step.CHAIN and not c.roster.carries(0x75), "delivered after returning")
	reload_game()
	mark("击破蔡瑁后城外全灭 → 柴桑两次复谈和读档仍在筹箭 → 再渡江取箭交付")


func chibi():
	load_game(5)
	f.records.folder = "user://chibi_routes"
	go(304, 218)
	ferry(U)
	defeat = 28
	fight(28)
	defeat = -2
	check_field()
	check(
		(
			c.roster.carries(0x71)
			and c.step == c.Four.Step.RED
			and not c.ferry.aboard()
			and not f.s.flags.has("pursuit")
		),
		"secret book retained and army restored"
	)
	here("未用秘法书赤壁落败")
	reload_game()
	check(c.code == "3A" and cell() == Vector2i(7, 6), "Chaisang palace")
	go(7, 30)
	revive()
	stay(29, 37)
	go(24, 44)
	part6()
	check(not c.roster.carries(0x71) and f.s.flags.law_done, "reenter Chibi")
	mark("赤壁不用秘法书战败 → 柴桑大殿读档 → 再登船用书 → 江夏会审")


func valley():
	load_game(17)
	f.records.folder = "user://valley"
	to_lu(false)
	check(not c.roster.carries(0x6a), "no book")
	take_lu()
	go(173, 63)
	stay(19, 24)
	go(15, 29)
	qishan_gate()
	qishan(true)
	camp()
	go(200, 45)
	defeat = 112
	fight(112)
	defeat = -2
	check_field()
	here("不取六甲天书")
	check(c.code == "99" and cell() == Vector2i(7, 6) and not f.s.flags.get("done_112", false), "back at Lu")
	reload_game()
	go(7, 30)
	shop(19, 20, [[98, 102, 8]])
	revive()
	stay(19, 24)
	go(15, 29)
	xiegu(false)
	go(203, 84)
	inspect(29, 26)
	go(5, 60)
	check(bag_index(8, 106) >= 0 and 106 not in f.s.key_items, "rain book carried after defeat")
	for id in f.s.order:
		army.equip_set(id, false)
	for id in [8, 11, 123, 87, 102, 4, 6]:
		army.equip_set(id, true)
	xiegu(true)
	qishan(true)
	camp()
	var expedition: Array = f.s.order.duplicate()
	for id in f.s.order:
		army.equip_set(id, false)
	for id in [123, 11, 4, 6, 8, 102, 87]:
		army.equip_set(id, true)
	valley_battle(27 if f.fight.jp_orders else 25)
	check(f.fight.ended == "win", "rain after the detour")
	arrange_line(expedition)
	check(
		c.step == c.Six.Step.WEI and f.s.flags.get("lu_report", false) and c.roster.carries(106),
		"Lu message and book preserved"
	)
	mark("未取六甲天书进葫芦谷 → 团灭回鲁城 → 斜谷回头取书 → 回葫芦谷破火攻")


func temple():
	load_game(1)
	f.records.folder = "user://temple"
	baima()
	passes()
	select(1)
	fight(11)
	var spent: int = f.s.spent
	talk(8, 13)
	reject()
	check(f.s.spent == spent, "no lodge on refusal")
	meet(8, 13)
	check(f.s.spent == 0 and army.member(2).hp == army.maximum(2), "post-Bian rest restores")
	go(7, 15)
	go(23, 29)
	go(279, 108)
	pages()
	check(c.code == "1B", "to Hu Ban")
	mark("卞喜败后僧人借宿 → 先拒绝再休息 → 荥阳")


# 江夏、柴桑取火药后、新野三条不持请帖的提前来访。除随机战外，保留所有门和固定战。
func meng():
	var path: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://build/fc2-run/source/access-tests.json")
	)
	for origin in [6, 4, 9]:
		load_game(origin)
		if stop:
			return
		f.records.folder = "user://meng_early"
		f.encounters = false
		if origin == 4:
			go(304, 218)
			ferry(U)
			go(217, 161)
			go(5, 60)
			go(215, 164)
			face_obstacle(D, 0x74)
			yes()
			check(f.s.flags.get("powder_used", false), "blast before entering the cave")
			go(150, 157)
			go(4, 25)
			go(12, 25)
			go(23, 8)
		else:
			if origin == 6:
				exit_jiangxia()
			else:
				go(7, 30)
				go(24, 44)
			var directions: Array = path.jiangxia if origin == 6 else path.xinye
			for row in directions:
				if stop:
					return
				check(
					c.code == row[0][0] and cell() == Vector2i(row[0][1], row[0][2]),
					"unexpected departure " + str(row)
				)
				walk({"U": U, "D": D, "L": L, "R": R}[row[1]])
				check(
					c.code == row[2][0] and cell() == Vector2i(row[2][1], row[2][2]),
					"unexpected landing " + str(row)
				)
		if stop:
			return
		city("P125-18")
		check(cell() == Vector2i(23, 8), "approach hall")
		check(not c.roster.carries(0x7a) and not f.s.flags.get("invitation", false), "no invitation")
		for visit in 2:
			if visit:
				reload_game()
			var actor = app.people.by_role(75)
			check(
				actor != null and actor.id == 372 and actor.cell == Vector2(23.5, 7.5) * 16,
				"Meng Da guards the Shu map before obtaining the invitation"
			)
			if stop:
				return
			walk(U)
			check(
				cell() == Vector2i(23, 8) and route(Vector2i(24, 4), false).is_empty(),
				"guard blocks the approach"
			)
			key()
			check(
				(
					ui.mode == ui.Mode.TALK
					and ui.talking == 372
					and ui.pages.size() == 2
					and "\f".join(ui.pages) == c.text_for("5e7")
				),
				"Meng Da refusal #5E7"
			)
			pages()
			check_field()
			check(
				(
					not f.s.found.has("312,1879")
					and not c.roster.carries(0x6f)
					and not f.s.flags.get("meng_pass", false)
				),
				"no early map"
			)
			if stop:
				return
		mark(
			{
				6: "赤壁后从江夏走 371 步 → 孟达挡住西蜀地图，读档仍拒绝通行",
				4: "炸开岩石后绕过襄阳 → 孟达守路，无法提前取图",
				9: "新野结盟后先去地图洞 → 未领请帖，仍由孟达挡路"
			}[origin]
		)


func nan():
	load_game(6)
	f.records.folder = "user://nan"
	go(23, 30)
	# 不买情报、不取兵符，先看伊籍不在队时的反应。
	stay(19, 22)
	advise(8)
	equip()
	go(15, 29)
	go(237, 159)
	fight(37)
	revive()
	recover(.88)
	go(237, 159)
	greet(113, false)
	reject()
	greet(113)
	stay(25, 24)
	go(31, 29)
	go(217, 161)
	go(5, 60)
	check(not c.roster.carries(0x76) and not f.s.flags.get("tally_hint", false), "without tally")
	savepoint(1)
	arrange_line([8, 2, 3, 11, 9, 12])
	magic(26, 0)
	contact(203, 168, 39)
	check(f.s.flags.get("done_39", false), "rout Xiangyang guard")
	go(203, 168)
	check(not busy() and not app.people.by_role(108), "no second battle in Xiangyang")
	if stop:
		return
	city("39")
	mark("未买情报不持兵符 → 攻襄阳")
	revive()
	stay(23, 13)
	go(31, 14)
	sail(14)
	contact(189, 262, 33)
	go(189, 262)
	check(not busy() and not app.people.by_role(150), "no second battle in Yiling")
	city("41")
	mark("未持兵符 → 攻夷陵")
	stay(7, 24)
	go(9, 29)
	revive()
	recover()
	contact(247, 247, 38)
	fight(40)
	mark("三郡均下 → 南郡弱阵 → 吕布夺樊城")


func strong():
	load_game(6)
	f.records.folder = "user://nan_strong"
	go(23, 30)
	stay(19, 22)
	advise(8)
	equip()
	go(15, 29)
	go(217, 161)
	go(5, 60)
	for id in f.s.order:
		army.equip_set(id, false)
	for id in [2, 11, 3, 12, 9, 8]:
		army.equip_set(id, true)
	arrange_line([2, 11, 3, 12, 9, 8])
	magic(22, 0)
	advise(11)
	contact(203, 168, 39)
	go(203, 168)
	stay(23, 13)
	go(31, 14)
	sail(14)
	contact(189, 262, 33)
	go(189, 262)
	stay(7, 24)
	go(9, 29)
	for id in f.s.order:
		army.equip_set(id, false)
	for id in [2, 3, 9, 8, 12, 11]:
		army.equip_set(id, true)
	arrange_line([11, 2, 3, 9, 8, 12])
	advise(11)
	if 25 in army.skills(11, true):
		magic(25, 0)
	focus_order[34] = [139, 149, 180, 108, 107]
	contact(247, 247, 34)
	fight(40)
	city("00")
	check(f.s.flags.get("done_34", false) and not f.s.flags.get("done_37", false), "strong Nan without Jing")
	mark("跳过荆州，不拿兵符 → 襄阳和夷陵城门 → 曹仁五将强阵 → 吕布攻城")


func bag():
	load_game(6)
	f.records.folder = "user://bag"
	to_fan()
	go(17, 0)
	go(241, 230)
	defeat = 42
	fight(42)
	check(
		c.code == "5B" and not c.roster.carries(0x77) and not f.s.flags.get("fan_taken", false),
		"Fancheng no bag"
	)
	mark("未取锦囊败退南郡")
	reload_game()
	go(7, 30)
	revive()
	stay(11, 22)
	fetch_stratagem()
	go(17, 0)
	go(241, 230)
	reject_bag = true
	fight(42)
	check(c.code == "5B" and c.roster.carries(0x77), "decline and retain")
	mark("锦囊在身选择不用 → 败后不丢")
	reload_game()
	reject_bag = false
	defeat = -2
	go(7, 30)
	shop(21, 22, [[98, 2, 5]])
	revive()
	stay(11, 22)
	# 改由张飞带锦囊，才能在关羽未出战的两种阵容中实际下令。
	for id in f.s.order:
		if id != 3 and bag_index(id, 0x77) >= 0:
			army.move_item(army.bag(id), bag_index(id, 0x77), 3)
	check(bag_index(3, 0x77) >= 0, "transfer bag to Zhang Fei")
	go(17, 0)
	savepoint(14)
	for outside in [true, false]:
		if stop:
			return
		if outside:
			arrange_line([3, 11, 8, 12, 9, 13, 2])
		else:
			advise(2)
		go(241, 230)
		var at := cell()
		fight(42)
		check(
			(
				c.code in ["00", "01"]
				and cell() == at
				and f.fight.ended == "withdraw"
				and c.roster.carries(0x77)
				and not f.s.flags.get("fan_taken", false)
			),
			"Guan not on battlefield"
		)
		check(not f.fight.sides[0].any(func(u): return u.id == 2), "Guan missing")
		mark(("关羽排在第七" if outside else "关羽担任军师未出阵") + " → 锦囊提示缺关羽 → 回到战前位置，保留锦囊")
		resume_point(14)
	go(241, 230)
	fight(42)
	fight(43)
	fight(44)
	check(f.s.flags.get("fan_taken", false) and not c.roster.carries(0x77), "ambush")
	mark("败退读档 → 用锦囊诱敌出城 → 解锁四郡")


func wang():
	load_game(10)
	f.records.folder = "user://wang"
	to_wang()
	go(7, 6)
	talk(6, 2)
	reject()
	go(9, 15)
	go(7, 29)
	savepoint(1)
	go(119, 82)
	defeat = 60
	fight(60)
	defeat = -2
	check(f.s.flags.get("zhang_retry", false), "siege second setup")
	reload_game()
	mark("没给王平钱 → 汉中城外首战失利 → 读档")
	from_fu()
	go(7, 29)
	go(119, 82)
	fight(61)
	check(f.fight.ended == "escape" and not f.s.flags.get("zhanglu_done", false), "retreat on second setup")
	mark("涪水复归 → 再战张鲁 → 撤退")
	go(114, 99)
	go(7, 6)
	meet(6, 2)
	go(9, 15)
	go(7, 29)
	contact(119, 82, 62)
	go(15, 29)
	respond()
	check(f.s.flags.get("yang_invited", false), "invitation on exit")
	mark("改找王平开门 → 城内击败张鲁 → 杨怀邀约")


func rebels():
	load_game(8)
	f.records.folder = "user://rebels"
	ma_home(true)
	contact(297, 283, 52)
	go(291, 245)
	defeat = 53
	fight(53)
	defeat = -2
	reload_game()
	check(f.s.flags.get("ambush_retry", false), "ambush second setup")
	mark("吕布伏击失利 → 读档")

	go(7, 30)
	city("45")
	revive()
	stay(9, 22)
	go(7, 29)
	contact(291, 245, 54)
	contact(297, 256, 55)
	check(f.s.flags.get("done_54", false) and c.step == c.Five.Step.ALLIANCE, "defeat retry by Changsha")
	mark("长沙复归 → 吕布伏兵第二阵 → 收复零陵")
	cave(false)
	go(247, 247)
	stay(11, 22)
	go(17, 29)
	sail(15)
	go(217, 162)
	go(64, 9)
	go(233, 140)
	city("3C")
	greet(250, false)
	reject()
	check(not f.s.flags.get("chen_returned", false) and app.people.by_role(7) != null, "Chen still there")
	reload_game()
	var prior: Array = f.s.order.duplicate()
	check(prior.size() == 7, "full when Chen returns")
	greet(250)
	check(
		f.s.flags.get("chen_returned", false) and f.s.members.has("7") and not app.people.by_role(7),
		"Chen rejoined"
	)
	check(
		prior == f.s.order and f.s.reserve.count(7) == 1, "Chen stays in reserve without displacing a general"
	)
	mark("新野拒绝陈登 → 读档再招 → 满队进编成所")
	go(23, 11)
	meet(7, 5)
	greet(453)
	greet(454)
	check(
		(
			f.s.flags.get("alliance_done", false)
			and 8 not in f.s.order
			and f.s.members.has("16")
			and f.s.members.has("17")
		),
		"Ma Liang first"
	)
	mark("先马良后马谡 → 水镜来使与孔明留守")


func from_fu():
	check(c.code == "93" and cell() == Vector2i(7, 6) and f.s.flags.recovery == 20, "defeat near Hanzhong")
	go(7, 30)
	check(f.s.advisor == 0, "no adviser after defeat at Hanzhong")
	shop(19, 16, [[98, 3, 5]])
	revive()
	stay(9, 20)
	advise(15)
	go(15, 29)
	go(119, 123)
	go(7, 29)
	go(114, 112)
	go(13, 14)
	go(119, 110)
	go(79, 21)
	walk(R)
	go(114, 99)


func wang_gate():
	load_game(10)
	f.records.folder = "user://wang_gate"
	to_wang()
	go(7, 6)
	meet(6, 2)
	go(9, 15)
	go(7, 29)
	go(119, 82)
	defeat = 62
	fight(62)
	defeat = -2
	check(f.s.flags.get("yang_song_fell", false) and not f.s.flags.get("zhanglu_done", false), "Yang fell")
	reload_game()
	from_fu()
	go(7, 29)
	contact(119, 82, 63)
	respond()
	check(
		f.s.flags.get("zhanglu_done", false) and f.s.flags.get("yang_invited", false),
		"no second Yang Song scene"
	)
	go(119, 82)
	check(c.code == "4C" and f.s.flags.recovery == 22, "new hall checkpoint")
	mark("王平开门后城内兵败 → 涪水读档 → 汉中城外再战 → 不重复杀杨松")


func chen():
	load_game(9)
	f.records.folder = "user://chen_returns"
	go(7, 30)
	city("3C")
	check(7 in f.s.reserve and 7 not in f.s.order and f.s.order.size() < 7, "Chen waits")
	var prior: Array = f.s.order.duplicate()
	var luggage: Array = [army.bag(7).duplicate(true), army.loadout(7).duplicate(true)]
	greet(250, false)
	reject()
	reload_game()
	greet(250)
	check(f.s.order == prior + [7] and not f.s.reserve.has(7) and not app.people.by_role(7), "Chen at tail")
	check(
		army.member(7).hp == army.maximum(7) and luggage == [army.bag(7), army.loadout(7)],
		"restored HP and existing inventory"
	)
	reload_game()
	check(f.s.order == prior + [7] and not app.people.by_role(7), "Chen saved")
	mark("新野空位拒后再招 → 陈登满兵排队尾 → 读档检查原行装")


var disturb_at := -1


func act_scene():
	if c.walk_scene.quiet and disturb_at >= 0:
		var elapsed := disturb_at
		disturb_at = -1
		for j in elapsed:
			ui.advance(TICK)
		check(c.walk_scene.active, "interrupted too late")
		key(KEY_Z)
		if branch_name == "bow_return":
			check(
				ui.mode == ui.Mode.TALK and "\f".join(ui.pages) == c.text_for("1da"),
				"first visit interrupted"
			)
			pages()
			check(not f.s.members.has("8") and c.step == c.Three.Step.VISIT, "still asleep")
			mark("隆中静候第119帧按键打断 → 刘备告退 → 原地再谈等满120帧")
			talk(3, 4)
			select(1)
		pages()
		return
	super.act_scene()


func ba_out():
	city("R56-12")
	go(31, 29)
	go(7, 45)
	check(
		c.code in ["00", "01"] and cell() == Vector2i(134, 204) and f.s.flags.get("pass_clear", false),
		"Ba exit"
	)


func ba():
	for choice in 4:
		if stop:
			return
		load_game(12)
		f.records.folder = "user://ba_alternatives"
		if choice == 0:
			disturb_at = 239
		to_ba()
		check(f.s.flags.get("pass_fire", false) == (choice != 0), "Ba wait")
		reload_game()
		go(7, 35)
		city("R56-12")
		if choice == 0:
			check(not app.people.by_role(252), "no soldier")
		if choice == 1:
			talk(31, 23)
			reject()
		if choice == 3:
			meet(31, 23)
		go(31, 29)
		var group := 70 if choice == 3 else 71
		if choice >= 2:
			defeat = group
		fight(group)
		if choice < 2:
			go(31, 29)
			pages()
			check(c.code == "32" and cell() == Vector2i(7, 33), "burning Ba")
			walk(D)
			pages()
			check(cell() == Vector2i(7, 33), "no south exit through fire")
			reload_game()
			go(7, 14)
			check(c.code in ["00", "01"] and cell() == Vector2i(134, 203), "escape north")
			walk(D)
			go(7, 35)
			ba_out()
			mark(["第239帧打断等待", "听到暗号但拒听守兵"][choice] + " → 巴关火攻 → 读档退回北口再进")
		else:
			defeat = -2
			check(c.code == "95" and cell() == Vector2i(7, 6), "Ba hall")
			reload_game()
			go(7, 30)
			revive()
			stay(17, 24)
			go(13, 29)
			go(134, 204)
			go(7, 35)
			fight(73 if group == 70 else 72)
			go(7, 35)
			if group == 71:
				meet(31, 23)
				contact(31, 29, 70)
			ba_out()
			mark(["未听守兵败于火计 → 巴城 → 再战并采纳暗号", "听从守兵仍败退 → 巴城 → 第二阵通关"][choice - 2])


func spring():
	load_game(18)
	f.records.folder = "user://spring"
	go(15, 29)
	xiegu(false)
	go(180, 81)
	check(not c.roster.carries(0x6c), "no kettle yet")
	talk(16, 22)
	reject()
	meet(16, 22)
	check(
		not c.roster.carries(0x6c) and not f.s.flags.get("spring_water", false), "cannot draw before kettle"
	)
	reload_game()
	mark("尚未领壶 → 先后拒绝、同意打水均无法装水")


func lightning():
	load_game(19)
	f.records.folder = "user://lightning"
	go(209, 78)
	thunder(116, false, true)
	check(
		c.code == "6F" and cell() == Vector2i(2, 6) and f.s.flags.get("spell_done", false),
		"wrong counter respawn"
	)
	reload_game()
	leave_huang()
	arrange_line([8, 11, 123, 102, 5, 6, 87])
	magic(22, 0)
	go(209, 78)
	thunder(116, true)
	fight(117)
	check(c.step == c.Six.Step.LAST and f.s.flags.get("done_117", false), "correct counter")
	mark("反咒末键输错 → 黄石公床前读档 → 重试成功")
	camp()
	go(209, 78)
	go(14, 14)
	go(212, 85)
	city("67")
	for i in 19:
		walk(D)
	for i in 20:
		walk(R)
	check(cell() == Vector2i(73, 34), "stone marker")
	walk(D)
	check(cell() == Vector2i(73, 34), "no exit before medicine")
	reload_game()
	go(53, 14)
	check(c.code == "00" and cell() == Vector2i(212, 85), "north entrance")
	go(234, 68)
	go(19, 19)
	meet(13, 3)
	check(not f.s.flags.get("bagua_done", false), "no medicine")
	mark("未买药走到石阵出口被挡 → 存读盘原路返回 → 无药见赤松子")


func zhang_lu():
	load_game(10)
	f.records.folder = "user://zhang_lu"
	to_wang()
	go(7, 29)
	go(119, 82)
	fight(60)
	check(f.fight.ended == "escape", "retreat 60")
	reload_game()
	mark("未见王平 → 汉中首阵撤退")
	go(119, 82)
	fight(61)
	check(f.fight.ended == "escape" and not f.s.flags.get("zhanglu_done", false), "retreat 61")
	go(114, 99)
	go(7, 6)
	meet(6, 2)
	go(9, 15)
	go(7, 29)
	contact(119, 82, 62)
	go(15, 29)
	respond()
	check(f.s.flags.get("yang_invited", false), "Yang after Wang")
	mark("连续两次撤退 → 找王平开门 → 杨怀邀宴")


func revisit_hanzhong():
	go(119, 123)
	go(7, 29)
	go(114, 112)
	go(13, 14)
	go(119, 110)
	go(79, 21)
	walk(R)
	go(114, 99)
	go(7, 29)
	go(119, 82)
	city("4C")
	check(f.s.flags.recovery == 22, "register Hanzhong")
	go(15, 29)
	south_from_han()
	mark("庞统在队时重访汉中 → 复归点改为汉中 → 绕过涪水城门前往水门")


func south_from_han():
	go(114, 99)
	go(7, 29)
	go(122, 110)
	go(0, 21)
	walk(L)
	go(114, 112)
	go(13, 14)
	go(119, 123)
	go(7, 29)


func arrow_han():
	load_game(11)
	f.records.folder = "user://arrow_han"
	luofeng(true, false, revisit_hanzhong, func(): shop(19, 16, [[94, 3, 5]]))
	check(f.s.flags.recovery == 22 and f.s.order == [3], "last registered town before retreat")
	defeat = 67
	fight(67)
	defeat = -2
	city("94")
	check(
		cell() == Vector2i(7, 6) and app.people.by_role(277) == null and not f.s.flags.get("done_67", false),
		"return to Hanzhong after loss"
	)
	reload_game()
	mark("涪水追兵战全灭 → 回到汉中大殿 → 读档")
	go(7, 30)
	equip()
	go(15, 29)
	south_from_han()
	go(119, 161)
	city("4B")
	go(14, 11)
	city("93")
	meet(8, 5)
	check(f.s.order == [3, 8, 11, 2] and c.step == c.Six.Step.YAN, "relief on foot")
	mark("从汉中步行回涪水 → 城门无追兵 → 殿内会合")


func locked_gate():
	savepoint(14)
	check(not c.roster.carries(0x7c), "no key")
	contact(102, 121, 65)
	go(102, 121)
	city("57")
	go(41, 20)
	check(ui.mode == ui.Mode.TALK and "\f".join(ui.pages) == c.text_for("46c"), "locked floodgate")
	pages()
	check(
		(
			cell() == Vector2i(41, 21)
			and not f.s.flags.get("dam_key", false)
			and not f.s.flags.get("dam_open", false)
		),
		"cannot walk through"
	)
	reload_game()
	go(41, 20)
	check(ui.mode == ui.Mode.TALK and "\f".join(ui.pages) == c.text_for("46c"), "still locked")
	pages()
	go(21, 29)
	city("00")
	mark("未取青铜钥匙先打水门 → 门锁住 → 存读档后依然无法通过")
	resume_point(14)


func arrow_last():
	load_game(11)
	f.records.folder = "user://arrow_last"
	focus_order[65] = [94, 80, 93, 252]
	luofeng(true, true, locked_gate)
	check(f.s.order == [3, 87], "only Zhang Fei and Fa Zheng on the field")
	fight(67)
	check(f.fight.ended == "win", "Kongming won the battle")
	city("93")
	check(f.s.flags.get("done_67", false) and not f.s.flags.get("rein_done", false), "reinforcement wins")
	check(
		army.active().is_empty() and army.marching() == [3] and app.walk_count == 1,
		"Zhang Fei alone stands up in hall"
	)
	trace("arrival", "援军独胜", true)
	var footprints = app.spots.duplicate()
	reload_game()
	check(app.spots == footprints, "reserve positions survive a solo reload")
	check(
		f.s.order == [3, 87] and army.active().is_empty() and army.marching() == [3],
		"no substitutes or healing"
	)
	meet(8, 5)
	check(app.party_member_visible(2), "third visible follower")
	check(
		(
			c.step == c.Six.Step.YAN
			and f.s.order == [3, 87, 8, 11, 2]
			and army.marching() == [3, 8, 11, 2]
			and 15 not in f.s.order + f.s.reserve
		),
		"reinforcements arrived"
	)
	reload_game()
	mark("张飞法正全倒 → 孔明独胜 → 殿内张飞带队 → 读档与援军会合")
	go(7, 30)
	city("4B")
	var cash: int = f.s.gold
	var cost: int = army.db.town[0x4b].inn * 4
	stay(9, 20)
	check(f.s.gold == cash - cost, "charged for Zhang Fei and three relief officers")
	check(
		army.member(3).hp == army.maximum(3) and not army.standing(87),
		"Fushui forced leader is healed, Fa Zheng stays down"
	)
	check(
		not f.s.flags.has("fushui_lead") and army.marching() == [3, 8, 11, 2],
		"field leader is now a normal survivor"
	)
	reload_game()
	check(army.standing(3) and not army.standing(87), "Fushui inn survives reload")
	mark("援军会合后涪水住宿 → 带队张飞恢复，阵亡法正仍须复活 → 读档")


func arrow():
	load_game(11)
	f.records.folder = "user://arrow"
	luofeng(true)
	check(15 not in f.s.order + f.s.reserve and 8 not in f.s.order, "withdraw without Pang Tong or Zhuge")
	defeat = 67
	fight(67)
	defeat = -2
	city("93")
	check(f.s.flags.get("done_66", false) and not f.s.flags.get("done_67", false), "defeat is not a victory")
	check(
		cell() == Vector2i(7, 6) and f.s.order == [3] and army.member(3).hp == army.maximum(3),
		"revive Zhang Fei"
	)
	trace("arrival", "涪水战败", true)
	reload_game()
	check(c.goal() == "涪水大殿 · 与孔明会合" and app.people.by_role(277) != null, "awaiting relief after loss")
	mark("落凤坡中箭 → 涪水追兵战全灭 → 张飞在殿内复归 → 读档")
	check(
		app.spots == [app.pos, app.pos + Vector2.DOWN * 16, app.pos + Vector2.DOWN * 32],
		"line from defeated army, also after reload"
	)
	walk(R)
	facing(U)
	action()
	check(f.s.order == [3, 8, 11, 2] and c.step == c.Six.Step.YAN, "direct relief after loss")
	mark("战败后从南侧直接见孔明 → 依次接入孔明、赵云、关羽")
	resume_point(15)
	go(7, 29)
	walk(D)
	check(c.code == "93" and cell() == Vector2i(7, 29), "cannot leave before relief")
	meet(6, 5)
	meet(9, 5)
	check(c.step == c.Six.Step.LUOFENG and f.s.order == [3], "Zhao Yun and Guan Yu wait for Kongming")
	meet(8, 5)
	check(
		c.step == c.Six.Step.YAN and f.s.order == [3, 8, 11, 2] and not f.s.flags.get("done_67", false),
		"join without a second fight"
	)
	reload_game()
	mark("殿门封闭 → 先问赵云、关羽 → 见孔明会合 → 读档")
	go(7, 30)
	go(21, 11)
	go(8, 7)
	for id in [87, 124, 123]:
		if stop:
			return
		transfer_officer(1, id)
		check(id in f.s.order, "called in " + str(id))
	go(8, 15)
	stay(9, 20)
	equip()
	go(15, 29)
	check(cell() == Vector2i(119, 161), "Fushui gate")
	walk(L)
	walk(R)
	city("4B")
	check(
		not f.combat and f.s.order == [3, 8, 11, 2, 87, 124, 123] and 15 not in f.s.order + f.s.reserve,
		"no second ambush"
	)
	mark("编成七人 → 出城折返 → 无需重打涪水追兵")


func anding():
	load_game(15)
	f.records.folder = "user://anding"
	shop(25, 13, [[98, 11, 8]])
	revive()
	stay(19, 20)
	advise(8)
	go(15, 29)
	contact(140, 106, 91)
	camp()
	var before: Array = f.s.order.duplicate()
	arrange_line([123, 4, 6, 11, 102, 87, 8])
	contact(161, 138, 92)
	arrange_line(before)
	go(193, 123)
	fight(95)
	check(not f.s.flags.get("ji_done", false) and not c.roster.carries(0x7e), "no rescue before Anding")
	reload_game()
	mark("未先收安定 → 天水遇伏 → 无吉平救治")
	check(c.code == "94" and cell() == Vector2i(7, 6), "Hanzhong after ambush")
	go(7, 30)
	stay(19, 20)
	go(15, 29)
	if not f.fight.jp_orders:
		arrange_line([123, 4, 6, 11, 102, 87, 8])
		advise(87)
	anding_ambush()
	check(
		f.s.flags.get("ji_done", false) and f.s.flags.get("doctor_arrived", false) and 18 in f.s.order,
		"return from Hanzhong"
	)
	reload_game()
	mark("汉中住宿 → 攻安定 → 天水二次遇伏 → 吉平救治 → 华佗到诊 → 收姜维")


func gate():
	load_game(13)
	f.records.folder = "user://gate"
	walk(D)
	go(84, 201)
	stay(11, 27)
	go(7, 30)
	go(87, 185)
	fight(77)
	check(f.fight.ended == "escape" and not f.s.flags.get("jiang_gate", false), "no gate")
	reload_game()
	mark("已收蒋琬但没换队首 → 越隽撤退 → 读档")
	go(87, 185)
	defeat = 77
	fight(77)
	defeat = -2
	reload_game()
	mark("强攻越隽兵败 → 读档")
	ba_retry()
	go(84, 201)
	exchange(25, 23, 124, 102)
	revive()
	stay(11, 27)
	go(7, 30)
	first(102)
	pass_gate()
	mark("兵败回巴城 → 换蒋琬领队 → 开关迎战")


func luo():
	load_game(13)
	f.records.folder = "user://luo_gate"
	to_firepot()
	check(c.roster.carries(0x7d) and not f.s.flags.get("done_80", false), "not yet burned")
	go(71, 123)
	city("4A")
	check(cell() == Vector2i(15, 28) and f.s.flags.recovery == 21, "Luo cannot change Ba as the return point")
	for side in 2:
		if stop:
			return
		reload_game()
		if side:
			walk(L)
		walk(U)
		check(cell() == Vector2i(15 - side, 28), "blocked after reload")
		key()
		check(
			ui.mode == ui.Mode.TALK and ui.talking == 326 - side and "\f".join(ui.pages) == c.text_for("4cb"),
			"Luo guard #4CB after reload"
		)
		pages()
		walk(D)
		check(
			(
				c.code == "00"
				and cell() == Vector2i(71, 124)
				and app.facing[0] == Vector2.DOWN
				and app.history.is_empty()
			),
			"Japanese south landing"
		)
		if not side:
			walk(U)
	check(c.roster.carries(0x7d), "the early visit keeps the fire pot")
	mark("绵竹放火前 → 读档后左右门卫都拦路 → 两次都退回雒城南一格")
	# 退回巴城后仍须保留绵竹战果，按正常道路再次追击张任。
	load_game(13)
	f.records.folder = "user://luo_gate"
	to_mianzhu()
	fight(80)
	go(7, 0)
	walk(U)
	go(71, 123)
	defeat = 81
	fight(81)
	defeat = -2
	if stop:
		return
	check(
		c.code == "95" and cell() == Vector2i(7, 6) and f.s.flags.recovery == 21, "Luo defeat returns to Ba"
	)
	reload_game()
	check(
		(
			f.s.flags.get("done_80", false)
			and not f.s.flags.get("done_81", false)
			and not c.roster.carries(0x7d)
		),
		"fire remains spent and Luo remains undefeated"
	)
	mark("雒城追击战团灭 → 回巴城大殿 → 读档保留绵竹战果")
	ba_retry()
	go(87, 185)
	stay(11, 18)
	go(15, 0)
	go(72, 148)
	go(7, 0)
	walk(U)
	contact(71, 123, 81)
	go(71, 123)
	city("4A")
	check(not app.people.by_role(252) and f.s.flags.get("done_81", false), "no gate guards after victory")
	reload_game()
	walk(D)
	check(
		(
			c.code in ["00", "01"]
			and cell() == Vector2i(71, 123)
			and app.facing[0] == Vector2.DOWN
			and app.history.is_empty()
		),
		"normal gate landing"
	)
	mark("不再点火 → 重新追击张任 → 雒城守兵退场 → 读档后出城回门格")


func powder():
	load_game(13)
	f.records.folder = "user://powder"
	to_mianzhu(true)
	defeat = 80
	fight(80)
	defeat = -2
	check(f.s.flags.get("resume_fight", 0) == 80, "Mianzhu fight saved")
	reload_game()
	mark("点火后阵亡 → 读档保留绵竹守关战")
	check(not c.roster.carries(0x7d), "firepot already used")
	check(c.goal().contains("北门再战"), "return via north gate without a new firepot")
	ba_retry()
	go(87, 185)
	stay(11, 18)
	go(15, 0)
	go(72, 148)
	check(cell() == Vector2i(7, 28), "south guards")
	meet(7, 27)
	go(7, 29)
	go(81, 151)
	go(0, 5)
	walk(L)
	go(72, 148)
	check(cell() == Vector2i(7, 0), "north unguarded")
	advise(8)
	go(7, 4)
	walk(R)
	fight(80)
	check(not f.s.flags.has("resume_fight") and f.s.flags.get("done_80", false), "firepot not needed twice")
	go(7, 0)
	walk(U)
	city("00")
	mark("南门拦截 → 绕洞进北门 → 不重复取火药壶 → 赢守关战过北门")


func ba_retry():
	check(c.code == "95" and cell() == Vector2i(7, 6), "Ba defeat")
	go(7, 30)
	stay(17, 24)
	equip()
	go(13, 29)
	go(134, 204)
	go(7, 35)
	ba_out()
	go(91, 219)
	go(15, 14)


func pass_gate():
	go(87, 185)
	pages()
	walk(U)
	pages()
	fight(78)
	check(c.code == "49" and f.s.flags.get("done_78", false), "Yuejun taken")


func south_l():
	southern_orders("零陵")


func south_g():
	southern_orders("桂阳")


func south_w():
	southern_orders("武陵")


func south_c():
	southern_orders("长沙")


func southern_orders(initial: String):
	load_game(7)
	f.records.folder = "user://" + branch_name
	arrive_south()
	savepoint(1)
	var all := {"零陵": 46, "桂阳": 48, "武陵": 49, "长沙": 51}
	for second in all:
		if second == initial:
			continue
		for third in all:
			if third in [initial, second]:
				continue
			var route_names := [initial, second, third]
			route_names += all.keys().filter(func(k): return k not in route_names)
			resume_point(1)
			var won := []
			for place in route_names:
				if stop:
					return
				if detail:
					print("TRY ", route_names, " ", place)
				match place:
					"零陵":
						lingling()
						revive()
						go(297, 256)
						stay(17, 22)
						go(11, 29)
					"桂阳":
						guiyang(true)
					"武陵":
						wuling()
					"长沙":
						changsha(true)
				if stop:
					return
				won.append(place)
				reload_game()
				for name in all:
					check(
						bool(f.s.flags.get("done_" + str(all[name]), false)) == (name in won),
						"save " + name + " " + str(won)
					)
				check(
					(
						(c.step == c.Five.Step.REBEL) == (won.size() == 4)
						and not f.s.flags.get("lv_rebel", false)
					),
					"revolt stage " + str(won)
				)
				if won.size() == 3:
					ma_home()
					check(not f.s.flags.get("lv_rebel", false), "no report with 3 cities")
			ma_home(true)
			check(f.s.flags.get("lv_rebel", false), "Ma house report")
			contact(297, 283, 52)
			if not f.fight.jp_orders:
				go(297, 283)
				stay(25, 22)
				go(14, 29)
			contact(291, 245, 53)
			contact(297, 256, 55)
			check(c.step == c.Five.Step.ALLIANCE and not f.s.members.has("67"), "no second rebellion")
			mark(" → ".join(route_names) + " → 吕布败亡")


func xu_defeat():
	f.records.folder = "user://xu_defeat"
	xuzhou(false)
	check(not c.has_escorts() and c.has_map() and c.step == c.Step.LETTER, "three brothers only")
	reload_game()
	mark("拒绝护卫 → 三人征袁术 → 无辞行演出 → 陈登同行")
	# 日版 $97A1 只禁止 4、28、112 组先攻。徐州再入的 5 组在下令前也会致命。
	gate_escape = true
	for attempt in 5:
		var issued := turns
		walk(D)
		walk(U)
		fight(5)
		if stop or f.fight.ended == "escape":
			break
		check(
			(
				c.code == "1E"
				and cell() == Vector2i(8, 4)
				and turns == issued
				and not f.s.flags.get("retook_city", false)
			),
			"defeat before any choice"
		)
		mark("再攻徐州，曹军抢先出击 → 未下令即团灭 → 郑玄家复归")
		# 用普通读档重试，保留已消耗的随机数，不能每次都走同一个先攻分支。
		check(
			f.records.restore(15) and stage() == saved[15][1] and stat() == saved[15][2], "retry before gate"
		)
	gate_escape = false
	check(f.fight.ended == "escape" and not f.s.flags.get("retook_city", false), "retreat outside Xuzhou")
	reload_game()
	mark("兄弟分散 → 反攻徐州 → 先撤退")
	go(321, 118)
	defeat = 5
	fight(5)
	defeat = -2
	check(not f.s.flags.get("retook_city", false), "defeat without recapture")
	reload_game()
	mark("再攻徐州 → 团灭复归 → 读档")
	check(c.code == "1E" and cell() == Vector2i(8, 4), "Zheng Xuan after losing to Cao Cao")
	from_teacher()
	check(c.step == c.Step.COMPLETE and c.code == "10", "no escorts to Jizhou")
	mark("郑玄门下取信 → 渡河北上 → 进入冀州城")
	go(16, 8)
	offer_after_talk(7, 5, 0x64)
	check(
		c.chapter == 2 and f.s.order == [1, 7, 32] and army.member(7).hp == 0,
		"inactive Chen Deng stays on roster"
	)
	reload_game()
	mark("陈登阵亡仍在册 → 袁绍收信 → 颜良排在陈登后 → 读档")
