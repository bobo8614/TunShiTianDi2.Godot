extends "res://tools/check_system.gd"
## 只在独立存档目录中操作，覆盖首次启动、局中返回、备份和损坏的记录。

const EMPTY_MENU := ["开始游戏", "读取记录", "武将图鉴", "游戏设置", "退出游戏"]
const SAVED_MENU := ["开始游戏", "读取记录", "删除存档", "武将图鉴", "游戏设置", "退出游戏"]


func pad(button: JoyButton):
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	app._input(event)


func tap_point(point: Vector2, twice := false):
	var event := InputEventScreenTouch.new()

	event.position = field.get_global_transform() * point
	event.pressed = true
	event.double_tap = twice
	app._input(event)
	event.pressed = false
	app._input(event)


func swipe(from: Vector2, to: Vector2, cancel := false):
	var transform: Transform2D = field.get_global_transform()
	var start := InputEventScreenTouch.new()
	start.position = transform * from
	start.pressed = true
	app._input(start)
	var drag := InputEventScreenDrag.new()
	drag.position = transform * to
	app._input(drag)
	var finish := InputEventScreenTouch.new()
	finish.position = transform * to
	finish.canceled = cancel
	app._input(finish)


func check_slot_pages():
	var index: int = field.current.pos
	for button in [KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D]:
		key(button)
		check(field.current.pos == index, "ignore horizontal key " + str(button))
	for button in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_LEFT]:
		pad(button)
		check(field.current.pos == index, "ignore horizontal pad " + str(button))
	ui.touch_key(KEY_RIGHT, false)
	ui.touch_key(KEY_LEFT, true)
	check(field.current.pos == index, "ignore touch horizontal and hold")
	key(KEY_PAGEDOWN)
	check(field.current.pos == (index + 3) % 15, "page down")
	key(KEY_PAGEUP)
	check(field.current.pos == index, "page up")
	for i in 15:
		key(KEY_DOWN)
		check(field.current.pos == (index + i + 1) % 15, "reach next slot " + str(i))
	for i in 15:
		key(KEY_UP)
		check(field.current.pos == wrapi(index - i - 1, 0, 15), "reach previous slot " + str(i))
	var middle := Vector2(640, 361)
	for delta in [Vector2.RIGHT * 175., Vector2.UP * 125., Vector2.DOWN * 125., Vector2.ZERO]:
		swipe(middle, middle + delta)
		check(field.current.id == "slots" and field.current.pos == index, "slot touches ignored")
	swipe(middle, middle + Vector2.DOWN * 150., true)
	tap_point(Vector2(640, 43))
	tap_point(Vector2(640, 682))
	check(field.current.id == "slots" and field.current.pos == index, "no tap paging")


func select_menu_row(index: int):
	var menu = ui.title_screen
	var before: int = menu.cursor
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.pressed = down
		event.position = menu.get_global_transform() * menu.row_rect(index).get_center()
		app._input(event)
	await process_frame
	check(ui.mode == ui.Mode.MENU and menu.cursor == before, "no direct menu selection")
	for i in wrapi(index - before, 0, menu.rows.size()):
		key(KEY_DOWN)
	key(KEY_ENTER)


func open_delete():
	var menu = ui.title_screen
	check(ui.mode == ui.Mode.MENU and "武将介绍" not in menu.rows, "automatic introduction only")
	for i in 2:
		key(KEY_DOWN)
	check(menu.cursor == 2 and menu.rows == SAVED_MENU, "delete is third with saves")
	key(KEY_ENTER)
	check(
		(
			ui.mode == ui.Mode.COMMAND
			and field.home_load
			and field.current.id == "slots"
			and field.current.title == "删除存档"
		),
		"title delete panel"
	)
	check(field.current.rows.size() == 15, "all 15 slots")


func check_prompt(n: int):
	check(field.current.id == "confirm" and field.current.title.contains("存档 %d " % n), "confirm slot %d" % n)
	check(field.current.rows == ["取消", "删除"] and field.current.pos == 0, "default cancel")


func run():
	AudioServer.set_bus_mute(0, true)
	shots = "--shots" in OS.get_cmdline_user_args()
	out_folder = "res://build/title_delete/preview"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			out_folder = arg.trim_prefix("--output=")
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	load_game()
	await process_frame
	var folder := "user://title_delete_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	field.records.folder = folder
	key(KEY_Z)
	var menu = ui.title_screen
	check(ui.mode == ui.Mode.MENU and menu.rows == EMPTY_MENU, "no delete entry on first boot")
	await snap("empty-menu")
	key(KEY_UP)
	check(menu.rows[menu.cursor] == "退出游戏", "exit stays last")
	key(KEY_Z)
	check(field.current.id == "confirm" and field.current.rows == ["取消", "退出"] and field.current.pos == 0, "exit defaults to cancel")
	await snap("confirm-exit")
	key(KEY_Z)
	check(ui.mode == ui.Mode.MENU and menu.rows[menu.cursor] == "退出游戏", "cancel exit restores cursor")
	key(KEY_UP)
	check(menu.rows[menu.cursor] == "游戏设置", "settings before exit")
	await select_menu_row(2)
	check(ui.mode == ui.Mode.COMMAND and field.current.id == "enemy_book", "third command opens collection")
	key(KEY_X)
	check(menu.rows[menu.cursor] == "武将图鉴", "restore collection cursor")
	key(KEY_UP)
	key(KEY_Z)
	check(field.current.title == "读取记录" and not field.show_slots, "load list still accessible without saves")
	await snap("load-slots")
	check_slot_pages()
	key(KEY_X)
	check(menu.rows == EMPTY_MENU and menu.rows[menu.cursor] == "读取记录", "restore load cursor")
	# 制作两份有效进度，第二份为双份存档。另留一格只有备份，一格校验失败。
	party.reset()
	field.update_walk()
	ui.xuzhou()
	field.start()
	field.record_panel(true)
	await snap("save-slots")
	check_slot_pages()
	check(not field.records.exists(1) and field.current.title == "保存记录", "paging never saves")
	key(KEY_X)
	check(field.records.write(14), "first save")
	ui.home()
	check(menu.rows == SAVED_MENU, "first save enables delete")
	var only_backup: String = field.records.path(14)
	check(DirAccess.rename_absolute(only_backup, only_backup + ".bak") == OK, "backup only fixture")
	ui.home()
	check(menu.rows == SAVED_MENU, "backup alone enables delete once")
	key(KEY_UP)
	key(KEY_UP)
	ui.advance(menu.IDLE_TICKS / 60.)
	check(ui.mode == ui.Mode.ATTRACT, "idle with settings selected")
	check(
		DirAccess.rename_absolute(only_backup + ".bak", only_backup + ".tmp") == OK,
		"only temporary file and shared book remain"
	)
	key(KEY_Z)
	check(menu.rows == EMPTY_MENU and menu.cursor == 3, "restore settings after save disappeared")
	check(DirAccess.rename_absolute(only_backup + ".tmp", only_backup + ".bak") == OK, "restore backup")
	for slot in [1, 2, 2]:
		check(field.records.write(slot), "fixture %d" % slot)
	var target: String = field.records.path(2)
	var survivor: String = field.records.path(1)
	for path in [field.records.path(15), target + ".tmp"]:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string("invalid record")
		f.close()
	var survivor_hash := FileAccess.get_sha256(survivor)
	var backup_hash := FileAccess.get_sha256(target + ".bak")
	var main_hash := FileAccess.get_sha256(target)
	var book := folder.path_join("collection.dat")
	var book_hash := FileAccess.get_sha256(book)
	check(
		(
			not survivor_hash.is_empty()
			and not main_hash.is_empty()
			and not backup_hash.is_empty()
			and not book_hash.is_empty()
		),
		"fixture hashes"
	)
	# 重新启动，标题没有正在进行的队伍。
	app.queue_free()
	await process_frame
	await process_frame
	load_game()
	field.records.folder = folder
	field.refresh_slots()
	check(not app.grid and field.show_slots, "fresh start with records")
	key(KEY_Z)
	menu = ui.title_screen
	check(menu.rows == SAVED_MENU, "restart with saves")
	for i in 2:
		pad(JOY_BUTTON_DPAD_DOWN)
	check(menu.cursor == 2 and menu.rows[2] == "删除存档", "controller selects third entry")
	await snap("menu")
	await select_menu_row(menu.cursor)
	check(field.home_load and field.current.title == "删除存档", "third command opens delete")
	key(KEY_DOWN)
	ui.advance(90.)
	check(
		field.current.id == "slots" and field.current.pos == 1 and not app.grid,
		"no timeout or load while choosing"
	)
	await snap("slots")
	check_slot_pages()
	ui.touch_key(KEY_ENTER, false)
	check_prompt(2)
	check(field.current.title.contains("备份"), "warn about backup")
	ui.advance(90.)
	check(ui.mode == ui.Mode.COMMAND and field.current.id == "confirm", "no timeout during confirmation")
	await snap("confirm")
	if shots:
		tap_point(Vector2(640, 441), true)
		check(field.current.id == "confirm" and field.records.exists(2), "double tap never deletes")
	key(KEY_ENTER)
	check(
		(
			field.current.id == "slots"
			and field.current.pos == 1
			and FileAccess.get_sha256(target) == main_hash
			and FileAccess.get_sha256(target + ".bak") == backup_hash
		),
		"default cancel preserves both"
	)
	key(KEY_Z)
	key(KEY_DOWN)
	key(KEY_X)
	check(field.current.id == "slots" and field.records.exists(2), "back after selecting delete")
	for suffix in ["", ".bak"]:
		key(KEY_Z)
		check_prompt(2)
		# 模拟另一个窗口在确认期间写入有效新进度。单独变更备份也必须拦住删除。
		var updated: Dictionary = field.records.read(2)
		updated.state.gold += 100
		var body := JSON.stringify(updated)
		var f := FileAccess.open(target + suffix, FileAccess.WRITE)
		f.store_line(body.sha256_text())
		f.store_string(body)
		f.close()
		var replacement := FileAccess.get_sha256(target + suffix)
		choose(1)
		check(
			field.current.id == "slots" and field.info.contains("已变化"),
			"stale confirmation rejected " + suffix
		)
		check(
			FileAccess.get_sha256(target + suffix) == replacement and field.slots[1].state.gold == 300,
			"new record intact and list refreshed " + suffix
		)
	pad(JOY_BUTTON_A)
	check_prompt(2)
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	check(
		field.current.id == "slots" and field.current.pos == 1 and field.info.contains("已删除"),
		"controller delete and refresh"
	)
	check(
		(
			not field.records.exists(2)
			and not FileAccess.file_exists(target + ".tmp")
			and field.slots[1].is_empty()
		),
		"primary, backup and transient removed"
	)
	await snap("deleted")
	key(KEY_Z)
	check(field.current.id == "slots" and field.info.contains("为空"), "cannot delete twice")
	for i in 3:
		key(KEY_UP)
	check(field.current.pos == 13 and field.slots[13].from_backup, "wrap to last page")
	key(KEY_Z)
	check_prompt(14)
	key(KEY_DOWN)
	key(KEY_ENTER)
	check(not field.records.exists(14) and field.slots[13].is_empty(), "only backup removed")
	key(KEY_DOWN)
	check(field.slots[14].is_empty() and field.records.exists(15), "corrupt slot detected")
	key(KEY_Z)
	check_prompt(15)
	check(not field.current.title.contains("备份"), "no backup warning without backup")
	if shots:
		await snap("corrupt")
		tap_point(Vector2(640, 441))
		check(field.current.id == "confirm" and field.records.exists(15), "no direct delete")
	choose(1)
	check(not field.records.exists(15) and field.show_slots, "can remove corrupt record")
	check(
		(
			FileAccess.get_sha256(survivor) == survivor_hash
			and FileAccess.get_sha256(book) == book_hash
			and not app.grid
		),
		"other slot, shared collection and title intact"
	)
	key(KEY_X)
	check(menu.rows == SAVED_MENU and menu.cursor == 2, "delete remains selected while one save remains")
	key(KEY_L)
	check(
		field.current.title == "读取记录" and not field.slots[0].is_empty() and field.slots[1].is_empty(),
		"load list is current"
	)
	key(KEY_DELETE)
	check_prompt(1)
	key(KEY_X)
	key(KEY_Z)
	check(field.current.rows == ["取消", "确定"] and field.current.title.contains("读取"), "normal load unaffected")
	choose(1)
	await wait_for_load()
	check(ui.mode == ui.Mode.FIELD and app.grid and party.state.order == [1, 2, 3], "load remaining game")
	var where: Vector2 = app.pos
	key(KEY_ESCAPE)
	open_delete()
	key(KEY_Z)
	check_prompt(1)
	choose(1)
	check(not field.show_slots and not field.records.exists(1), "last slot removed")
	key(KEY_X)
	check(
		ui.mode == ui.Mode.MENU and menu.rows == EMPTY_MENU and menu.cursor == 0,
		"hide delete after last save and reset cursor"
	)
	await snap("resume-menu")
	# 其他窗口在菜单显示期间移走了最后一份存档，不能再进入空的删除列表。
	var broken: String = field.records.path(15)
	var file := FileAccess.open(broken, FileAccess.WRITE)
	file.store_string("invalid record")
	file.close()
	ui.home()
	check(menu.rows == SAVED_MENU, "corrupt file alone can still be deleted")
	check(DirAccess.rename_absolute(broken, broken + ".tmp") == OK, "simulate external removal")
	await select_menu_row(2)
	check(
		ui.mode == ui.Mode.MENU and menu.rows == EMPTY_MENU,
		"stale selection refreshes without opening an empty list"
	)
	key(KEY_X)
	check(
		ui.mode == ui.Mode.FIELD and app.pos == where and party.state.order == [1, 2, 3],
		"running game untouched"
	)
	check(FileAccess.get_sha256(book) == book_hash, "shared book survives last delete")
	print("TITLE SAVES ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(failed > 0))
