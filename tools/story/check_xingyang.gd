extends "res://tools/check_chapter_two.gd"
## 荥阳门口、馆驿和出关分支。战斗入口用正常按键，胜利沿用第二章缩短战斗的测试。


func escort(stage: int):
	army.reset(true)
	army.rng.seed = 1227
	f.s.level = 99
	f.s.flags.chapter_one = ChapterOne.Step.COMPLETE
	c.init_chapter_two()
	c.swap_parties()
	c.roster.join(Two.LADY)
	army.grant_red_hare()
	f.s.advisor = 2
	f.s.gold = 300
	f.s.spent = 3
	f.s.flags.done_11 = stage == Step.XINGYANG
	c.set_stage(stage)
	f.update_walk()


func arrive_hu(letter: bool):
	escort(Step.XINGYANG)
	if letter:
		c.roster.give(0x70)
	warp("00", 279, 109)
	walk(Vector2i.UP)
	check(c.code == "1B" and "\f".join(ui.pages) == c.text_for("152"), "gate greeting")
	pages()
	check("\f".join(ui.pages) == c.text_for("153"), "inn greeting")
	check(not ui.busy() and c.actions.is_empty() and cell() == Vector2i(5, 5), "back to field")
	check(app.facing[0] == Vector2.UP and app.people.by_role(270).face == Vector2.LEFT, "only Hu turns")
	check(c.roster.carries(0x70) == letter, "greeting keeps letter")


func ask_hu():
	app.facing[0] = Vector2.RIGHT
	key(KEY_Z)
	check(f.current.get("id") == "confirm" and ui.words.text == "是否使用胡班家书？", "ask directly on a new talk")


func pass_reentry():
	arrive_hu(true)
	go(5, 23)
	check(c.code == "00" and cell() == Vector2i(279, 109) and c.step == Step.XINGYANG, "no passage yet")
	walk(Vector2i.UP)
	check(c.code == "1B" and cell() == Vector2i(5, 22) and not ui.busy(), "no second escort")
	go(5, 5)
	ask_hu()
	key(KEY_Z)
	pages()
	go(5, 4)
	check(c.code == "1F" and c.inn_ambush(), "enter without staying")
	walk(Vector2i.DOWN)
	check(c.code == "1B" and c.step == Step.XINGYANG and app.story_mask == 0, "leave inn, not pass")
	go(5, 23)
	check(c.code == "00" and cell() == Vector2i(279, 108) and c.step == Step.QIN_QI, "pass open")
	check(not Two.won(f.s.flags, 12) and not c.battle_allowed(12), "leaving gives no victory")
	walk(Vector2i.DOWN)
	walk(Vector2i.UP)
	check(c.code == "1B" and app.story_mask != 0 and not app.people.by_role(270), "revisit from world")
	record(8)
	check(
		c.step == Step.QIN_QI and app.story_mask != 0 and not app.people.by_role(270),
		"no rollback on revisit"
	)
	ruins()
	go(5, 23)
	record(9)
	check(c.step == Step.QIN_QI and not c.battle_allowed(12), "outside pass stays cleared")


func ruins():
	check(c.code == "1B" and app.story_mask != 0 and not ui.busy(), "ruined pass")
	check(not app.people.by_role(270) and not app.people.by_role(159), "no Hu Ban or Wang Zhi on the map")
	for door in [Vector2i(9, 17), Vector2i(9, 12), Vector2i(5, 4)]:
		go(door.x, door.y + 1)
		walk(Vector2i.UP)
		check(c.code == "1B" and cell() == door + Vector2i.DOWN, "closed door " + str(door))
	check(c.step == Step.QIN_QI and not c.battle_allowed(12) and c.battle_allowed(13), "only Qin Qi ahead")


func old_inn_saves():
	for door in [Vector2i(5, 4), Vector2i(9, 12), Vector2i(9, 17)]:
		arrive_hu(true)
		go(door.x, door.y)
		check(c.code in ["1F", "14", "S45-12"], "intact doorway " + str(door))
		# 旧版能从废墟穿墙进屋。模拟已经放火、但章节尚在荥阳的记录。
		f.s.flags.hu_warned = true
		check(f.records.write(8) and f.records.restore(8), "restore room in ruined pass")
		check(c.code == "1B" and cell() == door + Vector2i.DOWN and app.valid(app.pos), "safe doorstep")
		check(app.history.size() == 1 and not app.people.by_role(270), "one return to the world")
		check(c.roster.carries(0x70) and not Two.won(f.s.flags, 12), "no false victory or letter use")
		record(9)
		go(5, 23)
		check(c.code == "00" and cell() == Vector2i(279, 108) and c.step == Step.QIN_QI, "exit restored pass")
		if failures:
			return
	for won in [false, true]:
		arrive_hu(false)
		f.s.flags.hu_warned = not won
		f.s.flags.done_12 = won
		check(f.records.write(8) and f.records.restore(8), "restore beside the ruined inn")
		check(cell() == Vector2i(5, 5) and Two.won(f.s.flags, 12) == won, "preserve position and result")
		check(c.goal().contains("孟津"), "no request to find Hu Ban in ruins")
		ruins()
		if failures:
			return


func doorway():
	# 直接到达馆驿前。按正常文字速度读完也必须停在地图上。
	escort(Step.XINGYANG)
	c.roster.give(0x70)
	f.fast_text = false
	warp("1B", 5, 5)
	pages()
	check(not ui.busy() and "\f".join(ui.pages) == c.text_for("153"), "ordinary line at the doorstep")
	f.fast_text = true
	ask_hu()
	key(KEY_X)
	c.roster.remove_item(0x70)
	visit(6, 5)
	check(
		not ui.busy() and "\f".join(ui.pages) == c.text_for("153"), "receipt flag alone cannot offer a letter"
	)


func stay(letter: bool, handed: bool, skip_talk := false):
	arrive_hu(letter)
	if failures:
		return
	if skip_talk:
		check(c.roster.carries(0x70) and not ui.busy(), "walk straight to the counter with the letter")
	elif letter:
		ask_hu()
		key(KEY_X)
		check(not ui.busy() and c.roster.carries(0x70), "cancel is not consent")
		record(9)
		ask_hu()
		if handed:
			key(KEY_Z)
			check("\f".join(ui.pages) == c.text_for("154"), "disclosure after use")
			pages()
			check(not c.roster.carries(0x70) and f.s.flags.hu_letter_used, "one letter handed over")
		else:
			f.current.pos = 1
			key(KEY_Z)
			check(not ui.busy() and c.roster.carries(0x70), "decline retains letter")
	else:
		visit(6, 5)
		check(not ui.busy() and "\f".join(ui.pages) == c.text_for("153"), "no phantom letter")
	record(9)
	check(app.story_mask == 0 and c.battle_allowed(12), "gate and inn still active after reload")
	go(5, 4)
	check(c.code == "1F", "enter inn after speaking to Hu")
	go(12, 5)
	record(9)
	if failures:
		return
	check(c.inn_ambush(), "inn fire pending")
	var before: int = army.maximum(2) - 23
	army.set_troops(2, before)
	var cash: int = f.s.gold
	var spent: int = f.s.spent
	app.facing[0] = Vector2.UP
	key(KEY_Z)
	check(f.current.get("id") == "inn" and f.inn.burning, "innkeeper offers lodging")
	var price: int = f.inn.price
	key(KEY_Z)
	var fire := []
	for tick in 900:
		if not f.inn.active:
			break
		ui.advance(1. / 60.)
		if f.inn.line == f.inn.FIRE and f.inn.ready and f.inn._closing < 0:
			fire.append(ui.words.text)
			key(KEY_Z)
	check(fire == f.inn.FIRE_TEXT and f.combat and f.fight.fixed == 12, "fire pages then Wang Zhi")
	check(
		f.s.gold == cash - price and f.s.spent == spent and army.member(2).hp == before,
		"charged once, no healing"
	)
	check(c.code == "00" and cell() == Vector2i(279, 108) and app.history.is_empty(), "outside pass")
	check(c.goal().contains("王植"), "ambush in progress")
	battle(12, true)
	check(c.step == Step.QIN_QI and Two.won(f.s.flags, 12), "won before moving on")
	record(9)
	check(c.roster.carries(0x70) == (letter and not handed), "unused letter stays in inventory")
	check(f.s.flags.get("hu_letter_used", false) == handed, "fire never hands over a letter")
	check(not c.battle_allowed(12) and c.battle_allowed(13), "no repeat battle")
	walk(Vector2i.DOWN)
	walk(Vector2i.UP)
	ruins()
	print("XINGYANG carried=", letter, " delivered=", handed, " skip_talk=", skip_talk, " -> 12 -> 13")


func banquet_troops(initial: int, cups: int):
	escort(Step.LUO_PASS)
	army.set_troops(2, initial)
	var maximum: int = army.maximum(2)
	var lady: int = army.member(Two.LADY).hp
	warp("1A", 7, 14)
	pages()
	for n in cups:
		yes()
		check(army.member(2).hp == initial >> (n + 1), "halve current troops only")
		check(army.standing(2) and f.s.advisor == 2, "wine preserves active and adviser bits")
	if cups < 3:
		f.current.pos = 1
		key(KEY_Z)
		pages()
	check(ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == 11, "banquet starts battle")
	key(KEY_Z)
	for tick in 400:
		if f.combat:
			break
		ui.advance(1. / 60.)
	var soldiers: int = initial >> cups
	check(f.fight.fixed == 11 and f.fight.live(0).size() == 1 and f.fight.ended.is_empty(), "Guan deployed")
	if failures:
		return
	var guan: Dictionary = f.fight.live(0)[0]
	check(guan.id == 2 and guan.hp == soldiers and guan.max_hp == maximum, "wine reaches battle")
	check(army.member(Two.LADY).hp == lady and f.s.spent == 3, "no change to lady or TP")
	print("BIAN XI start=", initial, " cups=", cups, " deployed=", guan.hp, " max=", maximum)
	# 只验证战斗入场。清理战斗窗口后再建下一份独立队伍。
	f.combat = false
	f.close()
	ui.change(ui.Mode.FIELD)


func flow():
	old_inn_saves()
	if failures:
		return
	pass_reentry()
	if failures:
		return
	doorway()
	if failures:
		return
	for route in [[false, false, false], [true, false, true], [true, false, false], [true, true, false]]:
		stay(route[0], route[1], route[2])
		if failures:
			return
	for cups in 4:
		banquet_troops(923, cups)
		if failures:
			return
	banquet_troops(3, 2)


func defeat_flow():
	pass
