extends "res://tools/check_system.gd"
const Book = preload("res://game/state/enemy_book.gd")


func settle_group(group: int, outcome := "win", wipe := true):
	field.begin_combat(group)
	var fight = field.fight
	if wipe:
		for u in fight.sides[1]:
			fight.set_hp(u, 0)
	fight.ended = outcome
	field.show_result()
	var snapshot: Array = party.state.get("enemy_book", []).duplicate(true)
	Book.record(fight, "重复")
	check(party.state.get("enemy_book", []) == snapshot, "one settlement")
	field.combat = false
	field.close()


func home_book():
	ui.home()
	var title = ui.title_screen
	check(title.rows.has("武将图鉴") and not title.rows.has("武将介绍"), "collection stays on title")
	title.cursor = title.rows.find("武将图鉴")
	key(KEY_Z)
	check(
		ui.mode == ui.Mode.COMMAND and field.home_load and field.current.id == "enemy_book",
		"collection from title"
	)


func run():
	shots = DisplayServer.get_name() != "headless"
	out_folder = "res://build/enemy_book/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	home_book()
	check(field.current.extra.positions.is_empty(), "preview party is not collected")
	await snap("empty")
	key(KEY_X)
	check(
		ui.mode == ui.Mode.MENU and ui.title_screen.rows[ui.title_screen.cursor] == "武将图鉴",
		"return to title cursor"
	)
	await snap("title")
	party.reset()
	ui.change(ui.Mode.FIELD)
	ui.xuzhou()
	field.remember = false
	check(field.records.write(1), "old slot")
	key(KEY_X)
	check("武将图鉴" not in field.current.rows, "no field collection")
	await snap("menu")
	key(KEY_X)
	ui.home()
	await snap("resume")
	home_book()
	check(
		(
			field.current.id == "enemy_book"
			and field.current.title == "武将图鉴"
			and field.current.extra.positions == [0, 1, 2]
		),
		"starting team"
	)
	check(
		field.current.rows.size() == 201 and field.current.rows.slice(0, 3) == ["刘备", "关羽", "张飞"],
		"one combined collection"
	)
	check(field.current.rows.slice(3).all(func(r): return r == "？？？"), "locked names")
	check(field.current.extra.units.slice(3).all(func(u): return u.is_empty()), "no leaked stats")
	await snap("starting")
	for i in 3:
		key(KEY_DOWN)
	key(KEY_Z)
	check(field.current.id == "enemy_book", "locked slot cannot open details")
	key(KEY_LEFT)
	check(field.current.pos == 200, "wrap to last page")
	key(KEY_UP)
	check(field.current.pos == 199, "previous row")
	key(KEY_X)
	check(ui.mode == ui.Mode.MENU, "title return")
	ui.resume_game()
	check(not party.state.has("enemy_book"), "no free unlocks")
	settle_group(0, "lose")
	settle_group(0, "win", false)
	settle_group(27)
	settle_group(16)
	settle_group(8, "baima")
	settle_group(14, "passage")
	settle_group(50, "win", false)
	settle_group(29)
	settle_group(30)
	settle_group(31)
	var fight = field.fight
	fight.start(party, -1, 0)
	fight.ended = "escape"
	Book.record(fight, "野外")
	check(not party.state.has("enemy_book"), "loss, escape, survivors, animals, no-fight and pursuit")
	settle_group(0)
	check(party.state.enemy_book.map(func(r): return r.id) == [25, 26, 27], "no soldiers")
	settle_group(1)
	settle_group(2)
	settle_group(3)
	var rows: Array = party.state.enemy_book
	check(
		rows.size() == 11 and rows[0].id == 241 and rows[2].id == 105 and rows[2].wins == 2,
		"merge duplicate Ji Ling"
	)
	check(field.records.write(2), "save book")
	await collection_files()
	check(field.records.restore(1) and Book.units(party).is_empty(), "old save stays empty")
	home_book()
	check(
		field.current.extra.positions.size() == 14 and field.current.extra.units[6].wins == 2,
		"restore earlier keeps collection"
	)
	field.close()
	ui.resume_game()
	check(field.records.restore(2) and party.state.enemy_book == rows, "restore order and values")
	var seed_before = party.rng.state
	home_book()
	check(field.current.id == "enemy_book", "open")
	check(field.current.extra.positions.size() == 14 and field.current.rows.size() == 201, "14/201")
	check(
		field.current.rows[6] == "纪灵" and field.current.rows[16] == "车胄" and field.current.rows[17] == "？？？",
		"stable order"
	)
	check(
		field.current.extra.units[6].id == 105 and field.current.extra.units[6].wins == 2,
		"latest version in permanent slot"
	)
	key(KEY_DOWN)
	check(field.current.pos == 1, "down")
	await snap("book")
	field.pixel = true
	field.queue_redraw()
	await snap("pixel")
	key(KEY_RIGHT)
	check(field.current.pos == 9, "next page")
	for i in 7:
		key(KEY_DOWN)
	await snap("mixed")
	key(KEY_DOWN)
	await snap("locked")
	key(KEY_Z)
	check(field.current.id == "enemy_book", "mixed page locked")
	key(KEY_UP)
	key(KEY_Z)
	key(KEY_RIGHT)
	check(
		(
			field.current.id == "enemy_detail"
			and field.current.extra.units.size() == 14
			and field.current.pos == 0
		),
		"skip locked slots in details"
	)
	key(KEY_X)
	check(field.current.pos == 0, "return to first collected slot")
	key(KEY_DOWN)
	key(KEY_Z)
	check(field.current.id == "enemy_detail", "details")
	await snap("details")
	key(KEY_Z)
	check(field.current.id == "enemy_detail" and field.current.extra.art_page == 1, "next look")
	key(KEY_Z)
	check(field.current.extra.art_page == 2, "show skills after both Guan Yu looks")
	key(KEY_Z)
	check(field.current.extra.art_page == 0, "back to action frames")
	key(KEY_RIGHT)
	key(KEY_X)
	check(field.current.id == "enemy_book" and field.current.pos == 2, "remember selection")
	check(party.rng.state == seed_before, "read does not consume battle RNG")
	field.close()
	party.reset()
	check(Book.units(party).is_empty(), "independent new game")
	settle_group(3)
	home_book()
	check(
		field.current.extra.positions.size() == 14 and field.current.extra.units[16].wins == 2,
		"shared win across restart"
	)
	field.current.pos = 16
	key(KEY_Z)
	key(KEY_RIGHT)
	key(KEY_LEFT)
	key(KEY_X)
	check(field.current.id == "enemy_book" and field.current.pos == 16, "sparse selection preserved")
	field.close()
	party.reset()
	var ids := {}
	for team in party.db.battles + party.db.patrols:
		for id in team:
			if id:
				ids[id] = true
	for id in ids:
		var unit: Dictionary = fight.unit(id, 1, 0)
		unit.hp = 0
		fight.sides[1] = [unit]
		fight.ended = "win"
		fight.done = false
		fight.fixed = -1
		Book.record(fight, "野外")
	var seen := {}
	for u in Book.units(party):
		check(
			(
				u.id not in [3, 14, 29, 35]
				and u.id < 249
				and u.max_hp > 0
				and party.face(u.id) != null
				and party.sheet(u.id).flat != null
			),
			"named portrait and sprite"
		)
		check(not seen.has(party.who(u.id)), "unique names")
		seen[party.who(u.id)] = true
		check(
			(
				u.sp == party.officer(u.id).enemyTP
				and u.gear == party.EnemyGear.slots(u.id, u.chapter)
				and u.gear.size() == 6
			),
			"gear and TP"
		)
	check(Book.valid(party.state.enemy_book) and not Book.valid([{"id": 251}]), "book schema")
	check(field.records.write(3) and field.records.restore(3), "stress save")
	check(seen.size() == 173, "all unique battle and patrol names covered")
	for chapter in Book.ALLIES:
		for id in chapter:
			ui.campaign.roster.join(id)
			check(
				party.face(id) != null and party.sheet(id).flat != null, "ally portrait and sprite " + str(id)
			)
	var complete := Book.collection(party)
	check(complete.size() == 201 and complete.all(func(u): return not u.is_empty()), "complete collection")
	check(complete.filter(func(u): return u.side == 0).size() == 44, "all allies")
	check(complete.filter(func(u): return u.has("defeated")).size() == 16, "merged victories")
	check(complete.map(func(u): return party.who(u.id)).count("黄忠") == 1, "Huang Zhong one slot")
	var gallery := preload("res://game/ui/book_gallery.gd")
	var paired := 0
	for officer in complete:
		var drops: Dictionary = gallery.drops(party, officer)
		if officer.side or officer.has("defeated"):
			check(not drops.is_empty() and drops.size() <= 6, "enemy base drops")
		else:
			check(drops.is_empty(), "no dummy drops for a party-only entry")
		var looks: Array = gallery.styles(officer)
		check(looks.front().id == officer.id, "default appearance")
		paired += looks.size() - 1
	check(paired == 20 and gallery.ZOOM == 4, "distinct appearances and common scale")

	home_book()
	key(KEY_LEFT)
	check(field.current.pos == 200, "last slot")
	await snap("complete")
	key(KEY_DOWN)
	check(field.current.pos == 0, "wrap to first slot")
	field.close()
	await check_guests()
	for i in [1, 2, 3, 4, 5]:
		field.records.erase(i)
	print("ENEMY BOOK ", checks, " checks, ", failed, " failures")
	quit(1 if failed else 0)


func check_guests():
	var roster = ui.campaign.roster
	party.reset(true)
	party.state.level = 8
	party.state.chapter = 2
	party.state.flags = {"chapter_two": 0, "chapter_two_view": "liu"}
	roster.join(2)
	roster.join(3)
	roster.join(7)
	roster.join(32)
	roster.join(250)
	var before := Book.collection(party)
	check(before[22].id == 32 and before[23].is_empty(), "Yan joins, Wen locked")
	check(before.filter(func(row): return not row.is_empty()).size() == 5, "no noncombat escort")
	roster.leave([250])
	party.state.flags.left_gear.erase("250")
	var yan_ap = before[22].ap
	party.state.flags.yan_joined = true
	ui.campaign.baima_retreat()
	roster.join(33)
	party.state.flags.wen_joined = true
	field.pixel = false
	home_book()
	field.current.pos = 22
	field.queue_redraw()
	await snap("yan_wen")
	key(KEY_Z)
	check(
		field.current.id == "enemy_detail" and field.current.extra.units[field.current.pos].id == 32,
		"Yan after death"
	)
	await snap("yan_detail")
	key(KEY_RIGHT)
	key(KEY_X)
	check(field.current.pos == 23 and field.current.rows[23] == "文丑", "Wen next")
	field.pixel = true
	field.queue_redraw()
	await snap("wen")
	field.close()
	ui.campaign.baima_retreat()
	party.state.level = 13
	check(field.records.write(4) and field.records.restore(4), "departed guest save")
	var guests := Book.collection(party)
	check(guests[22].level == 8 and guests[22].ap == yan_ap and guests[23].level == 8, "last stats")
	check(guests[22].status == "阵亡" and guests[23].status == "阵亡", "two fallen guests")
	check(guests[3].is_empty() and guests[4].is_empty(), "declined escorts stay locked")
	party.reset(true)
	roster.join(201)
	roster.join(240)
	roster.leave([201, 240])
	roster.join(7, 201)
	var escorts := Book.collection(party)
	check(escorts[3].id == 201 and escorts[4].id == 240, "gear transfer preserves both escorts")
	check(field.records.write(5) and field.records.restore(5), "preserve archived allies")
	check(Book.collection(party)[3].id == 201, "inherited gear preserves original officer")
	party.reset(true)
	check(
		Book.collection(party).filter(func(row): return not row.is_empty()).size() == 1, "fresh game cleanup"
	)


func collection_files():
	# 共享图鉴与各个存档独立。空文件夹不会主动扫描 15 个槽位。
	var r = field.records
	var folder: String = r.folder
	var dest := folder.path_join("collection_files")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dest))
	var src: String = r.path(2)
	for name in ["01.sav", "15.sav.bak"]:
		check(
			(
				DirAccess.copy_absolute(
					ProjectSettings.globalize_path(src), ProjectSettings.globalize_path(dest.path_join(name))
				)
				== OK
			),
			"copy " + name
		)
	r.folder = dest
	var original = FileAccess.get_sha256(r.path(1))
	var session: Dictionary = party.state.duplicate(true)
	var b = r.shared
	var legacy := {"level": 47, "tp": 160, "wear": [], "guest": false}
	var archive := {"01": legacy}
	var shared := {"version": 1, "enemy_book": [], "ally_book": archive}
	check(r.valid_allies(archive), "legacy ally key without adoption flag")
	check(not b.valid(shared, r), "shared book requires canonical ally keys")
	shared.ally_book = {"1": legacy}
	check(not b.valid(shared, r), "shared book requires adoption flag")
	legacy.adopted = false
	check(b.valid(shared, r) and not b.valid(shared.merged({"ally_book": archive}, true), r), "shared ally schema")
	legacy.level = 100
	check(not r.valid_allies(archive) and not b.valid(shared, r), "reject invalid levels in both books")
	var empty: Array = b.collection(r, false)
	check(
		r._verified.is_empty() and empty.all(func(row): return row.is_empty()),
		"no folder scan or invented encounters"
	)
	b.capture(r)
	var entries: Array = b.collection(r, false)
	check(entries[6].wins == 2 and r._verified.is_empty(), "only current game contributes to the collection")
	check(
		original == FileAccess.get_sha256(r.path(1)) and session == party.state,
		"collection leaves saves and party alone"
	)
	for slot in [1, 15]:
		check(r.erase(slot), "delete isolated slot")
	var fresh = load("res://game/state/shared_book.gd").new()
	var reopened: Array = fresh.collection(r, false)
	check(reopened == entries, "collection survives deletion and restart")
	check(
		(
			DirAccess.copy_absolute(
				ProjectSettings.globalize_path(dest.path_join(b.FILE)),
				ProjectSettings.globalize_path(dest.path_join(b.FILE + ".bak"))
			)
			== OK
		),
		"copy backup"
	)
	var damaged = FileAccess.open(dest.path_join(b.FILE), FileAccess.WRITE)
	damaged.store_string("bad")
	damaged.close()
	var recovery = load("res://game/state/shared_book.gd").new()
	check(recovery.collection(r, false) == entries and not recovery.dirty, "recover collection backup")
	r.folder = folder
