extends "res://tools/ui/check_fc_commands.gd"
## 用真实视口检查宽屏、窄屏的四条边。对话、命令、伐吴、战斗详情都沿用原始输入和绘制代码。


func edge_levels(image: Image) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	var end := image.get_size() - Vector2i.ONE
	for side in 4:
		var value := 0.
		for i in 96:
			var x := roundi(end.x * (i + .5) / 96.)
			var y := roundi(end.y * (i + .5) / 96.)
			if side < 2:
				x = 0 if side == 0 else end.x
			else:
				y = 0 if side == 2 else end.y
			value += image.get_pixel(x, y).get_luminance()
		result.append(value / 96.)
	return result


func observe(tag: String) -> PackedFloat32Array:
	for i in 4:
		await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	check(frame.get_size() == root.size, tag + " native output")
	if shots:
		var file := "%dx%d_%s.png" % [root.size.x, root.size.y, tag]
		check(frame.save_png(out_folder.path_join(file)) == OK, file)
	return edge_levels(frame)


func compare_edges(scene: PackedFloat32Array, current: PackedFloat32Array, ratio: float, tag: String):
	for side in 4:
		check(scene[side] > .04, tag + " visible background " + str(side))
		var exposure := current[side] / maxf(scene[side], .001)
		check(absf(exposure - ratio) < .035, tag + " edge " + str(side) + " ratio " + str(exposure))
	print("EDGE ", root.size, " ", tag, " ", current, " target=", ratio)


func check_layout():
	ui.change(ui.Mode.FIELD)
	app.open_map(app.by_code["00"], true)
	app.place_test(347, 89)
	app.refresh()
	ui.touch.hide()
	var scene: PackedFloat32Array = await observe("field")
	var screen := Vector2(root.size)
	var scale := minf(screen.x / 1280., screen.y / 720.)
	check(ui.screen.scale.is_equal_approx(Vector2.ONE * scale), "equal scale")
	check((ui.screen.position + ui.screen.size * scale * .5).distance_to(screen * .5) <= .72, "center")
	# 同 check_world_scale，1080p 时一个 16 像素的 FC 地格显示为 64 像素。
	check(is_equal_approx(app.zoom * 16., 64. * screen.y / 1080.), "64-pixel field tile at 1080p")
	if app.mobile_world:
		check(app.paper.actors[0].get_viewport() == root, "party on native viewport")
		check(app.mobile_world.size == screen, "whole device")
		check(app.mobile_world.buffer.size_2d_override == root.size, "projection uses physical size")
		check(app.mobile_world.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "no soft upscale")
		var tilted: bool = app.tilted
		app.tilted = false
		app.refresh()
		await process_frame
		check(app.party[0].get_viewport() == root, "flat actors on native viewport")
		check(app.mobile_world.buffer.size == Vector2i((screen / app.zoom).round()), "flat tile grid")
		check(is_equal_approx(app.mobile_world.sample_step.y, app.zoom), "pixel pitch")
		check(
			app.mobile_world.sample_step.is_equal_approx(app.mat.get_shader_parameter("scene_pixel")),
			"pixel projection"
		)
		app.tilted = tilted
		app.refresh()
		scene = await observe("field")
	key(KEY_X)
	ui.touch.hide()
	check(field.current.id == "root", "field menu")
	compare_edges(scene, await observe("menu"), .60, "menu")
	field.confirm("要离开吗？", func(): pass)
	compare_edges(scene, await observe("confirm"), .288, "confirm")
	field.close()
	# 城内柜台的四边与行军画面保持相同亮度。
	field.service(app.people.cast[42])
	ui.touch.hide()
	var counter := await observe("counter")
	compare_edges(scene, counter, 1., "counter")
	field.close()
	field.service(app.people.cast[37])
	ui.touch.hide()
	check(field.current.id == "shop" and field.at_counter(), "役所问答")
	compare_edges(counter, await observe("office"), 1., "office")
	field.close()
	field.begin_combat(7)
	rush_fixture()
	ui.touch.hide()
	check(ui.battlefield.formation.get_viewport() == root, "battle units on native viewport")
	choose(3)
	choose(0)
	check(field.current.id == "inspect", "inspect screen")
	compare_edges(scene, await observe("inspect"), 0., "inspect")
	field.combat = false
	field.close()


func run():
	AudioServer.set_bus_mute(0, true)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			shots = true
			out_folder = arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	load_game()
	await process_frame
	key(KEY_ENTER)
	key(KEY_ENTER)
	preload("res://tools/support/dialogue_steps.gd").opening(ui, true)
	party.reset()
	ui.campaign.roster.join(8)
	ui.wu.cast.prepare()
	field.virtual_buttons = false
	ui.campaign.step = -1
	b = field.fight
	# 默认检查启动尺寸（桌面可传 --resolution），也可由外部驱动调整真实窗口。
	# 不在 frame_post_draw 的回调内直接重建正在呈现的窗口缓冲。
	if not "--host-resize" in OS.get_cmdline_user_args() or OS.has_feature("android"):
		await check_layout()
	else:
		root.borderless = true
		for target in [
			Vector2i(2160, 1080),
			Vector2i(2400, 1080),
			Vector2i(1353, 641),
			Vector2i(1024, 768),
			Vector2i(1280, 720)
		]:
			print("BEFORE ", target)
			for tick in 380:
				if root.size == target:
					break
				await process_frame
			for i in 4:
				await process_frame
			check(root.size == target, "actual device size " + str(target))
			await check_layout()
	app.queue_free()
	await process_frame
	await process_frame
	print("MOBILE COMPOSITION ", checks, " checks, ", failed, " failures")
	quit(int(failed > 0))
