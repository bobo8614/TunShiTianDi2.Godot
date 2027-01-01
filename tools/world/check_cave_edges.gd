extends SceneTree
## 日版 Rev 1 和中文卡在同一位置逐边取景。只核对画面，原来的 21 组进出地图由 check_caves 验证。
const DIRECTIONS := {"N": Vector2i.UP, "S": Vector2i.DOWN, "W": Vector2i.LEFT, "E": Vector2i.RIGHT}
const BLACK := ["03W", "04S", "2AW", "3EE", "51W", "51E", "52S", "53W", "53E", "40S", "40W", "61S"]
const VIEWS := {
	"03": {"N": Vector2i(16, 2), "S": Vector2i(16, 13), "W": Vector2i(0, 7), "E": Vector2i(29, 7)},
	"04": {"S": Vector2i(13, 89), "W": Vector2i(2, 22), "E": Vector2i(29, 45)},
	"11": {"N": Vector2i(48, 2), "S": Vector2i(42, 28), "W": Vector2i(1, 18), "E": Vector2i(78, 19)},
	"12": {"N": Vector2i(13, 2), "S": Vector2i(24, 28), "W": Vector2i(2, 15), "E": Vector2i(45, 19)},
	"2A": {"N": Vector2i(35, 2), "S": Vector2i(56, 43), "W": Vector2i(0, 9), "E": Vector2i(109, 25)},
	"3E": {"N": Vector2i(24, 2), "W": Vector2i(2, 22), "E": Vector2i(47, 3)},
	"51": {"N": Vector2i(24, 1), "S": Vector2i(24, 28), "W": Vector2i(0, 17), "E": Vector2i(47, 17)},
	"52": {"N": Vector2i(24, 4), "S": Vector2i(40, 29), "W": Vector2i(2, 15), "E": Vector2i(43, 15)},
	"53": {"N": Vector2i(7, 4), "S": Vector2i(24, 26), "W": Vector2i(0, 5), "E": Vector2i(31, 25)},
	"54": {"N": Vector2i(32, 2), "S": Vector2i(36, 56), "W": Vector2i(6, 30), "E": Vector2i(61, 32)},
	"55": {"N": Vector2i(40, 3), "S": Vector2i(31, 56), "E": Vector2i(77, 29)},
	"56": {"N": Vector2i(56, 2), "S": Vector2i(40, 56), "W": Vector2i(6, 30)},
	"40": {"N": Vector2i(16, 4), "S": Vector2i(3, 44), "W": Vector2i(0, 5), "E": Vector2i(29, 22)},
	"5D": {"N": Vector2i(30, 0), "S": Vector2i(32, 44)},
	"61": {"N": Vector2i(40, 3), "S": Vector2i(5, 59), "W": Vector2i(2, 30), "E": Vector2i(77, 30)},
	"P125-27": {"N": Vector2i(16, 2), "S": Vector2i(16, 28), "W": Vector2i(2, 14), "E": Vector2i(29, 15)},
	"P125-13": {"N": Vector2i(24, 4), "S": Vector2i(24, 26), "W": Vector2i(2, 15), "E": Vector2i(43, 14)},
	"P125-18": {"N": Vector2i(16, 2), "S": Vector2i(16, 11), "W": Vector2i(2, 7), "E": Vector2i(29, 7)},
	"V3E-20-107": {"N": Vector2i(23, 2), "W": Vector2i(2, 22), "E": Vector2i(45, 18)},
	"R108-30": {"N": Vector2i(24, 4), "S": Vector2i(26, 43), "W": Vector2i(2, 22)}
}
var errors := 0
var output := ""


func _initialize():
	call_deferred("run")


func run():
	for option in OS.get_cmdline_user_args():
		if option.begins_with("--output="):
			output = option.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var host = load("res://game/maps.tscn").instantiate()
	root.add_child(host)
	host.set_process(false)
	host.hidden_hud = true
	host.tilted = true
	host.capture_time = 3.
	var count := 0
	var blank := 0
	for code in VIEWS:
		host.open_map(host.by_code[code])
		var size: Vector2i = host.grid.get_size()
		for side in VIEWS[code]:
			var at: Vector2i = VIEWS[code][side]
			var d: Vector2i = DIRECTIONS[side]
			var label: String = code + side
			host.place_test(at.x, at.y)
			host.refresh()
			for tick in 3:
				await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			if not output.is_empty():
				frame.save_png(output.path_join(label + ".png"))
			var beyond := at
			while Rect2i(Vector2i.ZERO, size).has_point(beyond):
				beyond += d
			# 第二格避开立面阴影和出口人物。画面延伸不应增加可行走区域。
			var point := Vector2i(host.paper.project(Vector2(beyond + d) + Vector2(.5, .5)))
			if host.tile_flag(beyond) != -1 or not Rect2i(Vector2i.ZERO, frame.get_size()).has_point(point):
				printerr("FAIL boundary ", label, " ", point)
				errors += 1
				continue
			var black := frame.get_pixelv(point) == Color.BLACK
			if black != (label in BLACK):
				printerr("FAIL exterior ", label, " at ", point, " got ", frame.get_pixelv(point))
				errors += 1
			blank += int(black)
			count += 1
	print("CAVE EDGES ", VIEWS.size(), " maps, ", count, " views, ", blank, " black, ", errors, " failures")
	quit(int(errors > 0 or count != 72 or blank != BLACK.size()))
