extends "res://tools/check_system.gd"


func locate(x: int, y: int):
	app.open_map(app.by_code["00"])
	app.place_test(x, y)
	app.fly = false
	app.refresh()


func run():
	shots = "--shots" in OS.get_cmdline_user_args()
	out_folder = "res://build/march_map/menu/"
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	field.encounters = false
	party.reset()
	var m = field.march_map
	locate(321, 118)
	var atlas: Image = app.map_library.images.image("tiles/00.png")
	var source_pixels := atlas.get_data()
	field.open_commands()
	check(field.current.rows == field.COMMANDS and "地图" not in field.current.rows, "locked")
	field.close()
	check(
		party.db.chests.get("59,272", 0) == 110 and party.db.chests.get("312,1879", 0) == 111,
		"original map items"
	)
	party.collect("59,272", 110)
	field.pixel = false
	field.open_commands()
	check(field.current.rows.size() == 9 and field.current.rows[8] == "地图", "map entry")
	field.current.pos = 8
	field.queue_redraw()
	await snap("command")
	key(KEY_Z)
	check(field.current.id == "march_map" and m.item == 110 and m.places.size() == 5, "first map")
	check(m.here == Vector2i(321, 118) and m.marker(m.here) == [139, 64, 0], "Xuzhou")
	check(field.current.title == "地图" and field.current.title == party.item(110).name, "original map label")
	check(m.tiles != atlas and m.tiles.get_format() == Image.FORMAT_RGB8, "卷轴使用独立底图")
	check(atlas.get_format() == Image.FORMAT_RGBA8 and atlas.get_data() == source_pixels, "查看地图后城楼仍透明")
	var first_sheet: Image = m.tiles
	await snap("world")
	key(KEY_RIGHT)
	check(m.selected == 1 and m.town(1) == Vector2i(319, 20), "select Ji")
	key(KEY_SPACE)
	check(field.current.id == "march_map" and m.selected == 1, "no extra map")
	key(KEY_Z)
	check(
		(
			field.current.id == "root"
			and field.current.pos == field.COMMANDS.size()
			and app.pos == Vector2(321, 118) * 16 + Vector2(8, 8)
		),
		"return"
	)
	check(field.s.key_items == [110] and not party.bag(1).any(func(r): return r[0] == 110), "map is shared")
	choose(field.current.rows.find("道具"))
	choose(field.current.rows.find("重要物品"))
	choose(field.current.rows.find("地图"))
	check(field.current.rows == ["查看"], "view only")
	choose(0)
	check(field.current.id == "march_map" and field.s.key_items == [110], "inspect shared item")
	field.close()
	# 在原卡每次写入 $6010 前后检查同一存档中的卷轴和地名上限。
	for row in [
		[1, 0, false, 1, 5],
		[2, 0, false, 1, 5],
		[3, m.Three.Step.VISIT, false, 2, 9],
		[3, m.Three.Step.BOWANG, false, 3, 10],
		[4, 0, false, 3, 10],
		[5, 0, false, 4, 17],
		[6, m.Six.Step.HANZHONG, false, 5, 17],
		[6, m.Six.Step.HANZHONG, true, 6, 24],
		[6, m.Six.Step.BEIFA, false, 6, 24]
	]:
		party.state.chapter = row[0]
		party.state.flags.chapter_three = row[1]
		party.state.flags.chapter_six = row[1]
		party.state.flags.cao_done = row[2]
		field.open_commands()
		choose(field.COMMANDS.size())
		check(m.progress(field.s) == row[3] and m.places.size() == row[4], "stage " + str(row))
		var page: int = [0, 1, 2, 3, 3, 4][row[3] - 1]
		check(m.textures.current == m.textures[page], "parchment " + str(row))
		key(KEY_LEFT)
		check(m.selected == row[4] - 1, "last city " + str(row))
		key(KEY_RIGHT)
		check(m.selected == 0, "wrap " + str(row))
		if row[0] == 3:
			await snap("stage_" + str(row[3]))
		key(KEY_X)
		check(field.current.id == "root", "back")
		field.close()
	party.state.flags.cao_done = true
	party.collect("312,1879", 111)
	locate(55, 161)
	field.pixel = true
	field.open_commands()
	choose(field.COMMANDS.size())
	check(field.pages[0].rows[8] == "地图" and field.current.title == "西蜀地图", "map menu and Shu label")
	check(m.item == 111 and m.places.size() == 8 and not m.marked, "Shu")
	key(KEY_DOWN)
	check(m.item == 110 and m.places.size() == 24, "all locations")
	check(field.current.title == "地图", "world after switching")
	await snap("full")
	key(KEY_UP)
	check(m.item == 111 and field.current.title == party.item(111).name, "swap")
	field.close()
	party.state.flags.tomb_mark = true
	field.open_commands()
	choose(field.COMMANDS.size())
	check(m.marked, "Li Hui")
	check(m.tiles == first_sheet and atlas.get_data() == source_pixels, "切换西蜀地图不改共用图集")
	await snap("shu")
	field.close()
	locate(58, 330)
	check(app.island_view, "island arrival")
	check(field.records.write(13), "write island")
	locate(304, 218)
	check(not app.island_view, "mainland")
	check(
		field.records.restore(13) and app.island_view and app.visual_grid.get_pixel(214, 23).r8 == 0x50,
		"load island"
	)
	field.open_commands()
	choose(field.COMMANDS.size())
	check(
		m.item == 110 and m.sheets == [110, 111] and not m.located(), "island has no sheet or false position"
	)
	key(KEY_DOWN)
	check(m.item == 111 and not m.located(), "only owned scrolls on island")
	key(KEY_DOWN)
	check(m.item == 110 and m.terrain.get_pixel(214, 23).r8 == 0x30, "mainland scroll on island")
	field.close()
	app.open_map(app.by_code["02"])
	app.history = [[app.by_code["00"], Vector2(321, 118) * 16 + Vector2(8, 8), Vector2.DOWN]]
	field.open_commands()
	choose(field.COMMANDS.size())
	check(m.here == Vector2i(321, 118) and not app.island_view, "indoor return position")
	await snap("indoor")
	field.close()
	party.reset()
	field.open_commands()
	check(field.current.rows == field.COMMANDS, "new game relock")
	field.close()
	field.records.erase(13)
	print("MARCH MAP ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
