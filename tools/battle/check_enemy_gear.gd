extends SceneTree
## 逐将、逐兵种对照原表。传 -- --shots 时同时走战斗菜单，保存敌方部将页。
const Army = preload("res://game/state/army.gd")
var army := Army.new()
var battle := preload("res://game/battle/battle.gd").new()
var errors := 0
var checked := 0
var used := {}
var trials := 0


func _initialize():
	call_deferred("run")


func check(ok: bool, why: String):
	if not ok:
		errors += 1
		printerr("FAIL ", why)


func audit(u: Dictionary):
	var raw := army.officer(u.id)
	var ap: int = raw.ap
	var ac: int = raw.ac
	if u.id >= 251:
		var line: Dictionary = army.db.troops[army.state.chapter]
		ap = line.ap
		ac = line.ac[u.id - 251]
	var label := "ch%d #%d %s" % [army.state.chapter, u.id, u.title]
	checked += 1
	check(u.ap == ap and u.ac == ac, label + " expected %d/%d got %d/%d" % [ap, ac, u.ap, u.ac])
	check(u.gear.size() == Army.GEAR.size(), label + " gear slots")
	if u.id >= 251:
		check(
			u.gear.slice(Army.TREASURE) == [0, 0] and army.item(u.weaponId).power == ap,
			label + " troops must get all attack from their weapon"
		)
		if army.state.chapter in [3, 5]:
			check(u.weaponId == (258 if army.state.chapter == 3 else 263), label + " troop sword")
	else:
		check(u.weaponId not in [258, 263], label + " troop-only weapon")
	if not raw.weapon:
		check(u.gear.count(0) == Army.GEAR.size(), label + " unarmed")
		return
	var total := [0, 0]
	for slot in u.gear.size():
		var k: int = u.gear[slot]
		if not k:
			continue
		check(army.slot(k) == slot and army.compatible(u.id, k), label + " incompatible " + str(k))
		if slot == Army.TREASURE:
			check(k == 0x53, label + " unexpected gloves")
			total[0] += 20
		else:
			check(slot < 4, label + " unexpected accessory")
			total[int(slot != 0)] += army.item(k).power
		used[k] = true
	check(total == [ap, ac] and u.weaponId == u.gear[0], label + " equipment sum")
	if u.hp > 0:
		var legacy := u.duplicate(true)
		legacy.weaponId = 0
		legacy.ap = ap
		legacy.ac = ac
		var saved := army.rng.state
		var target_id: int = battle.sides[0][0].id
		var hp: int = army.member(target_id).hp
		for seed_value in range(1, 17):
			check(
				strike_sample(legacy, seed_value) == strike_sample(u, seed_value),
				label + " changed attack effect"
			)
			trials += 1
		army.rng.state = saved
		army.member(target_id).hp = hp


func strike_sample(source: Dictionary, seed_value: int) -> Array:
	var u := source.duplicate(true)
	var target: Dictionary = battle.sides[0][0].duplicate(true)
	target.hp = 65535
	target.max_hp = 65535
	target.ac = 100
	army.rng.seed = seed_value
	battle.strikes.clear()
	battle.changes.clear()
	battle.strike(u, target)
	return [target.hp, u.crit, battle.strikes.duplicate(), army.rng.state]


func run():
	army.db = Army.integers(preload("res://data/system.json").data.duplicate(true))
	army.reset()
	army.rng.seed = 20261224
	var names := {}
	check(Army.EnemyGear.ITEMS.size() == 35, "enemy-only item count")
	for obj in army.db.items:
		names[obj.name] = true
	for obj in Army.EnemyGear.ITEMS.values():
		check(not names.has(obj.name), "duplicate " + obj.name)
		names[obj.name] = true
	var before := army.state.duplicate(true)
	for group in army.db.battles.size():
		battle.start(army, group, 0)
		for u in battle.sides[1]:
			audit(u)
			check(u.max_sp == u.sp, "initial strategy points " + str(group))
	battle.start(army, 14, 0)
	check(battle.sides[1][0].max_sp == 0, "scripted zero strategy points")
	battle.start(army, 123, 0)
	var sima: Dictionary = battle.sides[1][0]
	battle.magic(sima, sima, 32)
	check(sima.sp == 310 - army.db.rules.enemySP[32] and sima.max_sp == 310, "strategy cost preserves maximum")
	battle._apply_strategy(battle.sides[0][0], sima, 44)
	check(sima.sp == 310 - army.db.rules.enemySP[32] - 20 and sima.max_sp == 310, "draining points preserves maximum")
	check(army.state == before, "battle initialization changed party inventory or members")
	for id in range(1, 251):
		if not army.officer(id).is_empty():
			audit(battle.unit(id, 1, 0))
	for ch in range(1, 7):
		army.state.chapter = ch
		for id in range(251, 256):
			audit(battle.unit(id, 1, 0))
		for id in army.db.patrols[ch]:
			audit(battle.unit(id, 1, 0))
		for land in [0, 1, 3]:
			battle.start(army, -1, land)
			for u in battle.sides[1]:
				audit(u)
	for k in Army.EnemyGear.ITEMS:
		check(used.has(k), "unused item " + str(k))
	check(used.has(0x53), "missing Xiang Yu gloves")
	# 改动内存中的旧攻防列，确认实战属性已与它们脱钩。
	army.officer(26).ap = 1
	army.officer(26).ac = 1
	army.db.troops[6].ap = 1
	army.db.troops[6].ac[1] = 1
	var liang := battle.unit(26, 1, 0)
	var soldier := battle.unit(252, 1, 1)
	check([liang.ap, liang.ac, soldier.ap, soldier.ac] == [15, 12, 90, 120], "legacy stats leaked")
	army.item(44).power += 1
	check(battle.unit(26, 1, 0).ac == 13, "equipment change ignored")
	if "--shots" in OS.get_cmdline_user_args():
		await screenshots()
	print(
		"ENEMY GEAR units=",
		checked,
		" groups=",
		army.db.battles.size(),
		" officers=",
		Army.EnemyGear.OFFICERS.size(),
		" troop kits=30 new items=",
		Army.EnemyGear.ITEMS.size(),
		" strike pairs=",
		trials,
		" errors=",
		errors
	)
	quit(int(errors > 0))


func screenshots():
	var out := "res://build/enemy-gear-35/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	app.front.xuzhou()
	app.front.change(app.front.Mode.FIELD)
	var field = app.front.field
	field.army.reset()
	field.begin_combat(0)
	for row in [
		[1, 0, 1, 26],
		[3, 0, 3, 252],
		[5, 0, 3, 252],
		[1, 3, 0, 241],
		[5, 50, 0, 106],
		[6, 123, 0, 177],
		[6, 124, 0, 246]
	]:
		field.army.state.chapter = row[0]
		field.fight.start(field.army, row[1], 0)
		field.battle_root()
		field.combat_command(3)
		if field.fight.duel():
			# 单挑禁用部将指令。只在截图用例中直接打开黄忠的资料页。
			check(field.current.id == "battle", "duel keeps inspect disabled")
			field._inspect_unit(field.fight.sides[1][row[2]])
		else:
			field.current.pos += row[2]
			field.accept()
		check(
			field.current.id == "inspect" and field.current.extra.units[field.current.pos].id == row[3],
			"inspect " + str(row)
		)
		for frame in 3:
			await RenderingServer.frame_post_draw
		check(
			root.get_texture().get_image().save_png(out + "ch%d_enemy_%d.png" % [row[0], row[3]]) == OK,
			"screenshot"
		)
	app.queue_free()
	await process_frame
