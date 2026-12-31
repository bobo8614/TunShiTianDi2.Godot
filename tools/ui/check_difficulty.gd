extends "res://tools/check_system.gd"
## 用实际选令队列比较同一时点布阵前后的反应，观察不会替换选招及结算。
const Battle = preload("res://game/battle/battle.gd")
const Difficulty = Battle.Difficulty


class Probe extends Battle:
	var decisions := 0
	var played := {}

	func opponent(unit: Dictionary) -> Dictionary:
		decisions += 1
		return super.opponent(unit)

	func _perform_action(unit: Dictionary, target: Dictionary, cmd: Dictionary) -> void:
		played = cmd
		super._perform_action(unit, target, cmd)


func squad():
	party.reset()
	party.state.order = [8, 2, 11, 3, 18, 16]
	party.state.advisor = 16
	party.state.level = 48
	party.state.tp = 240
	party.state.chapter = 6
	for id in party.state.order:
		party.state.members[str(id)] = {"hp": party.maximum(id), "bag": [], "wear": []}
	party.rng.seed = 231211


func stage(level: int, group := 0) -> Probe:
	squad()
	var b := Probe.new()
	b.difficulty = level
	b.start(party, group, 0)
	return b


func tactical_case(level: int, spell: int, first: bool):
	var b := stage(level)
	var enemy: Dictionary = b.sides[1][0]
	b.sides[1] = [enemy]
	enemy.enemyMagic = [spell, 0, 0, 0, 0, 0]
	enemy.sp = 100
	enemy.iq = 255
	enemy.ap = 1
	enemy.strength = 1
	if first:
		if spell == 48:
			b.set_form(0, 9, 3)
		else:
			b.buffs[0][32] = true
	b.turn(true)
	var early := level == Difficulty.HARD
	check(b.decisions == int(early), "只有困难在回合开始时选招")
	check((b.queue[0].cmd.action == "enemy") == (not early), "极难延迟选招")
	check(enemy.sp == 100, "权重评估不提前扣点")
	if spell == 48:
		b.set_form(0, 0 if first else 9, 3)
	elif first:
		b.buffs[0].erase(32)
	else:
		b.buffs[0][32] = true
	check(b.step(), "敌将行动")
	var use_spell := first == early
	var expected := spell if use_spell else 0
	check(b.decisions == 1 and b.played.k == expected, "按正确时机决定解阵或解策")
	check(enemy.sp == 100 - (int(b.rules.enemySP[spell]) if use_spell else 0), "只在实际施计时扣一次")
	print("时机 ", Difficulty.NAMES[level], " ", spell, " 初始有效=", first, " 指令=", b.played.action, " ", b.played.k)


func verify_orders():
	for level in [Difficulty.EASY, Difficulty.HARD, Difficulty.EXPERT]:
		for group in [Battle.RANDOM_ENCOUNTER, 0, 28, 123, 124, Battle.Changban.WEST]:
			var b := stage(level, group)
			var fc: bool = group == Battle.RANDOM_ENCOUNTER or level == Difficulty.EASY
			check((b.enemy_squad == null) == fc and not b.jp_orders, "难度不改原卡核对开关")
			var count: int = b.live(1).size()
			b.turn(true)
			var late: bool = not fc and level == Difficulty.EXPERT
			check(b.queue.size() == count and b.decisions == (0 if late else count), "排队时机 " + str([level, group]))
			for event in b.queue:
				check((event.cmd.action == "enemy") == late, "按难度锁定或延后")
		var patrol := stage(level, Battle.RANDOM_ENCOUNTER)
		var rng: int = party.rng.state
		var ordered := []
		for unit in patrol.live(1):
			var sp: int = unit.sp
			var order: Dictionary = Battle.JPCommands.choose(patrol, unit)
			ordered.append([unit.slot, order, unit.sp])
			unit.sp = sp
			patrol.rand(16)
		var after: int = party.rng.state
		party.rng.state = rng
		patrol.turn(true)
		check(party.rng.state == after, "野战随机数流不变")
		for event in patrol.queue:
			var expected: Array = ordered[event.unit.slot]
			check(event.cmd == expected[1] and event.unit.sp == expected[2], "野战逐将保持原版指令与扣点")
		var skipped := stage(level)
		skipped.initiative_bonus = true
		skipped.turn()
		check(skipped.decisions == 0 and skipped.queue.all(func(e): return e.unit.side == 0), "先手不为敌方排队")
		for spell in [34, 48]:
			if level != Difficulty.EASY:
				tactical_case(level, spell, false)
				tactical_case(level, spell, true)
	var b := stage(Difficulty.HARD)
	var target: Dictionary = b.sides[0][1]
	var attacker: Dictionary = b.sides[1][0]
	b.sides[1] = [attacker]
	attacker.sp = 0
	b.set_hp(target, 1)
	b.turn(true)
	check(is_same(b.queue[0].cmd.target, target), "困难在回合开始选取残兵")
	b.set_hp(target, target.max_hp)
	b.set_hp(b.sides[0][2], 1)
	check(b.step() and is_same(b.played.target, target) and b.decisions == 1, "难不因当回合回复改选目标")
	b = stage(Difficulty.EXPERT)
	b.turn(true)
	b.queue[0].unit.status[39] = true
	check(b.step() and b.decisions == 0, "极难受控时不额外评估")
	b = stage(Difficulty.EXPERT, 29)
	b.turn()
	check(b.decisions == 0 and b.queue.all(func(e): return e.unit.side == 0), "赤壁追击不为逃军选招")


func menus():
	check(Difficulty.NAMES == ["简单", "困难", "极难"], "三档显示名称")
	var menu = ui.title_screen
	field.prefs = field.records.folder + "/difficulty.cfg"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(field.records.folder))
	var cfg := ConfigFile.new()
	for value in [null, -1, 3, 99, "hard", true]:
		cfg.set_value("ui", "difficulty", value)
		check(Difficulty.read(cfg) == Difficulty.EASY, "无效配置回退简单")
	check(field.fight.difficulty == Difficulty.EASY and not field.fight.jp_orders, "默认简单")
	ui.home()
	key(KEY_ENTER)
	check(menu.difficulty_cursor == 0 and ui.mode == ui.Mode.MENU, "开始选择难度")
	await snap("start")
	key(KEY_UP)
	ui.advance(40.)
	check(menu.difficulty_cursor == 2 and ui.mode == ui.Mode.MENU, "选择时不进入待机列传")
	key(KEY_ESCAPE)
	check(menu.difficulty_cursor == -1 and field.fight.difficulty == 0, "取消不改难度")
	menu.cursor = menu.rows.find("游戏设置")
	key(KEY_Z)
	choose(field.current.rows.find("游戏难度"))
	check(field.current.id == "difficulty" and field.current.pos == 0, "标题设置的难度页")
	key(KEY_DOWN)
	await snap("setting")
	key(KEY_Z)
	check(field.current.id == "config" and field.fight.difficulty == 1, "应用难度返回上级")
	key(KEY_X)
	menu.cursor = 0
	key(KEY_ENTER)
	check(menu.difficulty_cursor == 1, "沿用上次设置")
	key(KEY_DOWN)
	await snap("expert")
	key(KEY_ENTER)
	check(ui.mode == ui.Mode.PROLOGUE and field.fight.difficulty == 2, "开局确认后进入序章")
	check(cfg.load(field.prefs) == OK and Difficulty.read(cfg) == 2, "保存已确认的难度")
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	party.reset()
	field.open_commands()
	choose(field.current.rows.find("设置"))
	await snap("field-settings")
	choose(field.current.rows.find("游戏难度"))
	check(field.current.pos == 2, "行军设置显示当前难度")
	key(KEY_UP)
	key(KEY_X)
	check(field.fight.difficulty == 2, "设置取消不写入")
	key(KEY_Z)
	key(KEY_UP)
	key(KEY_Z)
	check(field.fight.difficulty == 1, "行军中切换")
	field.fight.difficulty = 0
	field.load_prefs()
	check(field.fight.difficulty == 1, "重启时读取难度")
	field.close()
	ui.home()
	key(KEY_ENTER)
	check(field.current.id == "confirm" and field.current.pos == 0, "已有进度保留重新开始确认")
	choose(1)
	check(menu.difficulty_cursor == 1, "重新开始也需确认难度")
	key(KEY_X)
	key(KEY_ESCAPE)
	check(ui.mode == ui.Mode.FIELD and field.fight.difficulty == 1, "取消重开保留进度")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(field.prefs))


func save_levels():
	var r = field.records
	var original: int = field.fight.difficulty
	for mode in [Difficulty.EASY, Difficulty.HARD, Difficulty.EXPERT]:
		field.fight.difficulty = mode
		check(r.write(mode + 1), "写入不同难度")
	var legacy: Dictionary = r.snapshot()
	legacy.erase("difficulty")
	check(r.write_document(r.path(4), legacy), "生成不含难度的旧档")
	var hash_before := FileAccess.get_sha256(r.path(4))
	field.fight.difficulty = Difficulty.EASY
	field.saved_slot = 1
	field.open_commands()
	choose(field.current.rows.find("保存"))
	check(field.current.id == "slots" and field.slots[3].difficulty == Difficulty.EXPERT, "存档页旧档极难")
	await snap("save-levels")
	key(KEY_X)
	choose(field.current.rows.find("读取"))
	check(field.current.id == "slots", "读取列表")
	await snap("load-levels")
	for i in 4:
		var expected := mini(i, Difficulty.EXPERT)
		check(field.slots[i].difficulty == expected and r.read_summary(i + 1).difficulty == expected, "存读列表档位")
	check(field.fight.difficulty == Difficulty.EASY, "浏览不会改难度")
	for n in 3:
		key(KEY_DOWN)
	check(field.current.pos == 3, "翻到旧档")
	await snap("load-old")
	key(KEY_Z)
	key(KEY_X)
	check(field.fight.difficulty == Difficulty.EASY, "取消读取不改难度")
	field.close()
	for i in [4, 2, 3, 1]:
		check(r.restore(i) and field.fight.difficulty == mini(i - 1, Difficulty.EXPERT), "按存档恢复实战难度")
	check(not r.restore(15) and field.fight.difficulty == Difficulty.EASY, "读取失败保留难度")
	check(FileAccess.get_sha256(r.path(4)) == hash_before, "不改写旧档")
	for value in [-1, 9, null, true, "1", 0.5]:
		check(Difficulty.saved({"difficulty": value}) == Difficulty.EXPERT, "异常难度容错")
	field.fight.difficulty = original


func run():
	AudioServer.set_bus_mute(0, true)
	for option in OS.get_cmdline_user_args():
		if option.begins_with("--output="):
			out_folder = option.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(out_folder)
			shots = true
	load_game()
	await process_frame
	await menus()
	await save_levels()
	verify_orders()
	print("DIFFICULTY ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
