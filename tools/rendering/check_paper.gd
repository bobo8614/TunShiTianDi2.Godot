extends SceneTree
## Windowed integration test for the actual map browser, including the shared world and subrooms.
const OUT := "res://build/paper_release/"
var host
var stage
var errors := 0
var counts := {}
var totals := {}
var report: Array = []
const VIEWS := [
	["02", 10, 17],
	["0D", 7, 8],
	["00", 285, 122],
	["00", 347, 89],
	["21", 23, 8],
	["18", 22, 11],
	["80", 23, 35],
	["39", 13, 18],
	["17", 13, 10],
	["1D", 9, 11],
	["02", 21, 26],
	["02", 13, 19],
	["03", 5, 7],
	["51", 23, 4],
	["13", 8, 8],
	["1A", 6, 10],
	["06", 23, 20],
	["06", 19, 6],
	["05", 55, 11],
	["P37-5", 37, 20],
	["0B", 23, 22],
	["09", 5, 20],
	["1B", 8, 14],
	["32", 8, 33],
	["36", 80, 31],
	["28", 40, 33],
	["2A", 55, 25],
	["54", 31, 36],
	["S45-12", 7, 6],
	["S41-6", 7, 9],
	["0E", 7, 8],
	["R99-13", 43, 42],
	["0C", 8, 8],
	["22", 8, 8],
	["3D", 32, 20],
	["29", 7, 10],
	["01", 290, 275],
	["04", 18, 14]
]


func _initialize():
	call_deferred("run")


func check(ok: bool, reason: String):
	if not ok:
		errors += 1
		printerr("FAIL ", host.maps[host.index].code, " ", reason)


func check_center():
	check(is_zero_approx(stage.angle) and is_equal_approx(stage.squash, .66), "medium centered camera")
	# 路面中线上的远点与近点均应落在视口的中轴线上。
	var middle: float = host.get_viewport_rect().size.x * .5
	for dy in [-4., 0., 4.]:
		check(absf(stage.project(stage.eye + Vector2(0, dy)).x - middle) < .001, "center line")


func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "screens"))
	host = load("res://game/maps.tscn").instantiate()
	root.add_child(host)
	host.set_process(false)
	host.bgm.volume_db = -80.
	host.hidden_hud = true
	host.capture_time = 3.
	stage = host.paper
	for j in 5:
		await RenderingServer.frame_post_draw
	var args := OS.get_cmdline_user_args()
	if "--all" in args:
		await inspect_all()
	if "--bench" in args:
		await speed()
	if "--keys" in args:
		await switches()
	if "--fleet" in args:
		await inspect_fleet()
	if "--views" in args:
		await capture_views()
	if "--route" in args:
		await route()
	if "--platforms" in args:
		await platforms()
	if "--slopes" in args:
		await slopes()
	if "--occlusion" in args:
		await occlusion()
	if "--interiors" in args:
		await interiors()
	if "--lofts" in args:
		await inspect_lofts()
	if "--grounding" in args:
		await grounding()
	if "--passes" in args:
		await inspect_passes()
	if "--groves" in args:
		await inspect_groves()
	if "--rooms" in args:
		await inspect_rooms()
	if "--rims" in args:
		await inspect_rims()
	if "--banks" in args:
		await inspect_shore_turns()
	if "--shadows" in args:
		await inspect_room_shadows()
	print("PAPER DONE errors=", errors)
	quit(1 if errors else 0)


func capture_views():
	for view in VIEWS:
		host.open_map(host.by_code[view[0]])
		host.place_test(view[1], view[2])
		host.refresh()
		for i in 3:
			await RenderingServer.frame_post_draw
		var path := OUT + "screens/%s_%d.png" % [view[0], view[1]]
		check(root.get_texture().get_image().save_png(path) == OK, "capture")
		print(
			"VIEW ",
			view,
			" pieces ",
			stage.all_items.size(),
			" walls ",
			stage.walls.walls.size(),
			" lamps ",
			stage.city.lamps.size()
		)
	for spec in [["21", 23, 8], ["4E", 24, 21], ["02", 10, 17]]:
		host.open_map(host.by_code[spec[0]])
		host.place_test(spec[1], spec[2])
		stage.evening = 1.
		host.refresh()
		for j in 3:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OUT + "screens/" + spec[0] + "_night.png")
		stage.evening = 0.


# 青瓦房只校正右侧木墙。检查两套渲染路径的每帧，另验瓦沿高光和透明轮廓。
func inspect_gables(entry: Dictionary, totals_by_bank: Dictionary):
	var city = stage.city
	var bank: int = city.bank
	if bank not in [1, 7, 8]:
		return
	var t := 0x12 if bank == 1 else 0x52
	var count := 0
	for y in range(city.grid.get_height() - 1):
		for x in city.grid.get_width():
			if city.grid.get_pixel(x, y).r8 != t:
				continue
			check(
				city.grid.get_pixel(x, y + 1).r8 == (0x1d if bank == 1 else 0x5a),
				"gable pairing " + entry.code
			)
			count += 1
	if count == 0:
		return
	totals_by_bank[bank] += count
	var off: Vector2i = city.pos(t)
	var raw: Image = host.map_library.images.image(entry.tiles)
	var flat: Image = host.mat.get_shader_parameter("painted").get_image()
	var errors_here := 0
	for y in 16:
		for x in 16:
			var p := off + Vector2i(x, y)
			var prev := raw.get_pixelv(p)
			var c: Color = city.atlas.get_pixelv(p)
			# 12 首行的左八个像素原本就是瓦脊外的地表，由 fix_roofs 单独裁掉。
			if t == 0x12 and y == 0 and x < 8:
				if c.a8:
					errors_here += 1
				continue
			if prev.a8 != c.a8 or ((x < 7 or y < 5 or prev.g8 > 100) and prev != c):
				errors_here += 1
			if not prev.a8:
				continue
			if x >= 9 and x <= 13 and y >= 9 and c.b8 > c.r8:
				errors_here += 1
			if y < 8 or x < 9 or x > 13:
				continue
			var color := flat.get_pixelv(p)
			if color.r8 != c.r8 or color.g8 != c.g8 or color.b8 != c.b8:
				errors_here += 1
	check(errors_here == 0, "gable material " + entry.code + " deviations " + str(errors_here))


func check_counter(item: Dictionary) -> int:
	var w := int(item.size.x)
	var start := Vector2i(int(item.at.x - w * .5), floori(item.at.y) - 1)
	var foot := int(item.at.y * 16) - 3
	var face: Image = item.layers[0].tex.get_image()
	var goods := 0
	check(stage.city.bank == 2 and stage.city.indoor and w >= 2, "counter scope")
	check(host.grid.get_pixelv(start).r8 in [0x11, 0x18, 0x27, 0x60], "counter left end")
	check(host.grid.get_pixel(start.x + w - 1, start.y).r8 in [0x1a, 0x29, 0x61], "counter right end")
	for offset in [3, w * 16 - 4]:
		check(stage.city.shade_map.get_pixel(start.x * 16 + offset, foot).g > .6, "counter contact")
	if item.kind == "counter":
		check(face.get_pixel(w * 8, 14).a < .1 and face.get_pixel(3, 14).a > .9, "space between counter legs")
	for i in w:
		var cell := start + Vector2i(i, 0)
		check(stage.city.floor_grid.get_pixelv(cell).r8 == 0x20, "floor under counter")
		if host.grid.get_pixelv(cell).r8 not in [0x10, 0x12, 0x13]:
			continue
		check(
			(
				face.get_height() == 32
				and face.get_region(Rect2i(i * 16, 16, 16, 16)).get_used_rect().has_area()
			),
			"counter display"
		)
		goods += 1
	return goods


func check_bed(item: Dictionary):
	var along: bool = stage.city.bank == 14
	var delta := Vector2i.DOWN if along else Vector2i.RIGHT
	var tile := 0xa6 if along else (0x70 if stage.city.bank == 3 else 0x2a)
	var start := Vector2i(item.at - Vector2(item.size.x * .5, item.size.y))
	check(item.size == Vector2(delta + Vector2i.ONE), "bed axis")
	check(
		host.grid.get_pixelv(start).r8 == tile and host.grid.get_pixelv(start + delta).r8 == tile + 1,
		"bed source"
	)
	check(item.sprites[0].material.get_shader_parameter("shape") == 13, "bed projection")
	for cell in [start, start + delta]:
		var center := Vector2(cell) + Vector2(.5, .5)
		check(stage.city.bed_height(center) > .25 and stage.city.bed_height(center) < .43, "bed elevation")
		check(stage.city.shade_map.get_pixelv(Vector2i(center * 16.)).g > .65, "bed contact")
		if along and not stage.walls.tent:
			check(stage.city.floor_grid.get_pixelv(cell).r8 in [0xb3, 0xb5, 0xb7], "mat under bed")


func check_tent():
	# 单独验帐壁，屏风深色的上框刚好经过采样线，不能拿前景代替后面的帐布。
	var restore: Array[Sprite2D] = []
	for item in stage.all_items:
		for part in item.sprites:
			if part.visible:
				restore.append(part)
				part.hide()
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	for part in restore:
		part.show()
	# 后墙各格的左半幅曾经重复采到纵向帐壁的黑底。
	for x in range(2, 13):
		# 帐顶只占靠近垂布的四分之一格，靠外的部分应为帐外留黑。
		var outer := Vector2i(stage.project(Vector2(x + .25, 2.32), -stage.wall_height()))
		if Rect2i(Vector2i.ZERO, frame.get_size()).has_point(outer):
			check(frame.get_pixelv(outer).v < .08, "tent single curtain " + str(x))
		var sample := Vector2i(stage.project(Vector2(x + .25, 3.), -.5 * stage.wall_height()))
		if Rect2i(Vector2i.ZERO, frame.get_size()).has_point(sample):
			check(frame.get_pixelv(sample).v > .25, "tent back cloth " + str(x))


func save_view(frame: Image, code: String, i: int, sheet: Image) -> Image:
	if "--gallery" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "maps"))
		check(frame.save_jpg(OUT + "maps/" + code + ".jpg", .96) == OK, "gallery")
	var thumb := Vector2i(224, 126)
	frame.resize(thumb.x, thumb.y, Image.INTERPOLATE_BILINEAR)
	var slot: int = i % 30
	if slot == 0:
		sheet = Image.create_empty(thumb.x * 5, thumb.y * 6, false, frame.get_format())
	sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, thumb), Vector2i(slot % 5, slot / 5) * thumb)
	if slot == 29 or i == host.maps.size() - 1:
		sheet.save_png(OUT + "sheet_%02d.png" % (i / 30))
	return sheet


func inspect_all():
	var beds := 0
	var long_beds := 0
	var bedrooms := 0
	var tents := 0
	var counters := 0
	var shops := 0
	var goods := 0
	var shop_pages := {"07": "S41-6", "08": "V08-12-41"}
	var gables := {1: 0, 7: 0, 8: 0}
	var sheet: Image
	for i in host.maps.size():
		var started := Time.get_ticks_msec()
		host.open_map(i)
		var entry: Dictionary = host.maps[i]
		var elapsed := Time.get_ticks_msec() - started
		for j in 2:
			await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		check(host.fly or host.valid(host.pos), "start tile")
		check(host.fleet.visible == (entry.code == "0C"), "fleet scope")
		if entry.code in ["36", "62", "65", "66", "68"]:
			check(
				!stage.visible and host.get_node("Landscape").visible and host.lens == host.FLAT,
				"fixed mountain view"
			)
			check(host.party[0].visible != host.fly, "flat party")
			check(host.visual_grid.get_size() == host.grid.get_size(), "mountain grid")
			counts["maps"] = i + 1
			counts["mountains"] = counts.get("mountains", 0) + 1
			report.append(
				{
					"code": entry.code,
					"name": entry.name,
					"bank": entry.bank,
					"kind": entry.kind,
					"ms": elapsed,
					"pieces": {},
					"signs": 0,
					"walls": 0,
					"errors": errors,
					"flat": true
				}
			)
			print("MAP ", i, " ", entry.code, " ", entry.name, " ", elapsed, " ms flat")
			sheet = save_view(frame, entry.code, i, sheet)
			continue
		check(
			stage.visible and stage.key == entry.code and !host.get_node("Landscape").visible,
			"active renderer"
		)
		check_center()
		check(stage.city.grid.get_size() == host.grid.get_size(), "grid")
		if shop_pages.has(entry.code):
			var shop: Dictionary = host.maps[host.by_code[shop_pages[entry.code]]]
			check(entry.origin == shop.origin and entry.source == shop.source, "shop preview page")
			check(
				host.grid.get_data() == host.map_library.images.image(shop.grid).get_data(),
				"shop layout and collision"
			)
		inspect_gables(entry, gables)
		if entry.code == "0C":
			check(host.fleet.moored.size() == 48 and host.fleet.chains.size() == 67, "Chibi formation")
			check(host.fleet.player.visible and host.fleet.frames.size() == 6, "Chibi ship")
			check(
				(
					stage.actors.all(func(a): return not a.visible)
					and stage.feet.all(func(a): return not a.visible)
				),
				"Chibi crew"
			)
		else:
			check(stage.actors[0].visible != host.fly, "party")
		var n_signs := 0
		var labels := {}
		var before := counters
		var bed_start := beds
		for item in stage.all_items:
			if item.kind == "bed":
				check_bed(item)
				beds += 1
				if item.size.y == 2.:
					long_beds += 1
			if item.kind in ["counter", "cabinet", "draped"]:
				counters += 1
				goods += check_counter(item)
			labels[item.kind] = labels.get(item.kind, 0) + 1
			totals[item.kind] = totals.get(item.kind, 0) + 1
			for data in item.layers:
				if data.sign:
					n_signs += 1
		if counters > before:
			shops += 1
		if beds > bed_start:
			bedrooms += 1
		check(stage.city.bed_tiles.size() == 2 * (beds - bed_start), "paired beds")
		check(
			stage.walls.tent == (entry.code in ["0E", "S41-8", "S53-4", "S53-6", "S53-8"]), "tent wall scope"
		)
		if stage.walls.tent:
			tents += 1
			await check_tent()
		check(n_signs == host.board_feet.size(), "signs")
		check(labels.get("winch", 0) == int(entry.code in ["6C", "S45-30", "V14-30-45"]), "winch scope")
		if labels.has("palace"):
			var atlas: Image = stage.city.atlas
			var golden := atlas.get_region(Rect2i(224, 240, 16, 16))
			if stage.city.gold_roof:
				for y in 16:
					for x in 16:
						check(
							golden.get_pixel(x, y).a == atlas.get_pixel(64 + x, 16 + y).a,
							"gold roof original mask"
						)
		if stage.city.court:
			check(labels.get("throne", 0) == 1 and labels.get("screen", 0) == 1, "throne area")
			for j in 4:
				var foot := Vector2(stage.city.center, 7.25 + j * .5)
				check(
					is_equal_approx(stage.elevation(foot), stage.dais_height() * (1. - .25 * j)),
					"stair " + str(j)
				)
		check(stage.city.platforms == (entry.code in ["5D", "61"]), "stone platform scope")
		check((stage.city.slopes != null) == (entry.code in ["00", "01", "5D", "61"]), "slope map scope")
		if not stage.walls.walls.is_empty():
			var height := 3.25 if stage.city.loft != Vector4.ZERO else (2.04 if stage.city.court else 1.5)
			check(
				is_equal_approx(stage.wall_height(), height * sqrt(1. - stage.squash * stage.squash)), "wall"
			)
			counts["walled"] = counts.get("walled", 0) + 1
		counts["signs"] = counts.get("signs", 0) + n_signs
		counts["maps"] = i + 1
		var record := {
			"code": entry.code,
			"name": entry.name,
			"bank": stage.city.bank,
			"kind": stage.city.kind,
			"ms": elapsed,
			"pieces": labels,
			"signs": n_signs,
			"walls": stage.walls.walls.size(),
			"errors": errors
		}
		report.append(record)
		print(
			"MAP ",
			i,
			" ",
			entry.code,
			" ",
			entry.name,
			" ",
			elapsed,
			" ms ",
			stage.all_items.size(),
			" pieces"
		)
		sheet = save_view(frame, entry.code, i, sheet)
	check(counts.get("mountains", 0) == 5, "mountain coverage")
	var file := FileAccess.open(OUT + "audit.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"counts": counts, "objects": totals, "maps": report}, "  "))
	file.close()
	if "--gallery" in OS.get_cmdline_user_args():
		var template := FileAccess.get_file_as_string("res://tools/rendering/paper_gallery.html")
		var cards := []
		for row in report:
			cards.append({"code": row.code, "name": row.name, "kind": row.kind})
		var html := FileAccess.open(OUT + "index.html", FileAccess.WRITE)
		html.store_string(template.replace("/*REPORT*/[]", JSON.stringify(cards).replace("<", "\\u003c")))
		html.close()
	check(gables == {1: 117, 7: 22, 8: 42}, "blue gable coverage")
	print("BEDS maps ", bedrooms, " along ", long_beds, " across ", beds - long_beds, " tents ", tents)
	check(bedrooms == 30 and long_beds == 12 and beds == 83 and tents == 5, "bed and tent coverage")
	print("COUNTERS maps ", shops, " furniture ", counters, " displays ", goods)
	check(shops == 14 and counters == 27 and goods == 16, "shop counter coverage")
	print("BLUE GABLES ", gables)
	print("ALL ", counts, " ", totals)


func route():
	await host.test_travel()
	check(host.maps[host.index].code == "02" and host.pos.x == 152 and stage.visible, "travel and collision")
	host.open_map(0)
	host.place_test(321, 119)
	host.route_step(Vector2.UP, "02")
	host.place_test(10, 15)
	host.route_step(Vector2.UP, "0D")
	host.place_test(7, 10)
	for j in 6:
		for i in 8:
			host.walk(Vector2.UP, 1. / 60., 1)
			host.refresh()
			await RenderingServer.frame_post_draw
			for a in 3:
				var at: Vector2 = stage.spots[a]
				var delta: float = stage.feet[a].position.y - stage.project(at).y + .025 * stage.ratio(at)
				check(
					(
						absf(delta) < .001
						or is_equal_approx(delta, -stage.dais_height() * .125 * stage.ratio(at))
					),
					"step contact"
				)
	host.backtrack()
	check(host.maps[host.index].code == "02", "return")
	print("STEPS OK")


func platforms():
	var original_noclip: bool = host.noclip
	host.noclip = false
	for code in ["61", "5D"]:
		host.open_map(host.by_code[code])
		host.fly = false
		var raw: Image = host.map_library.images.image(host.maps[host.index].grid)
		check(raw.get_data() == host.grid.get_data(), "unchanged collision grid")
		var boxes := (
			[Vector2i(29, 26), Vector2i(51, 26)] if code == "61" else [Vector2i(30, 19), Vector2i(39, 31)]
		)
		var steps := (
			[Vector2i(29, 35), Vector2i(51, 35)] if code == "61" else [Vector2i(21, 11), Vector2i(33, 37)]
		)
		var mid_boxes := [Vector2i(2, 3), Vector2i(77, 3)] if code == "61" else [Vector2i(22, 40)]
		var lower: Array[Vector2i] = []
		var rise: float = stage.wall_height()
		var drop: float = .54 * stage.stair_lift()
		for y in raw.get_height():
			for x in raw.get_width():
				var at := Vector2i(x, y)
				var id := raw.get_pixelv(at).r8
				var h: float = stage.elevation(Vector2(at) + Vector2(.5, .5))
				if id in [0x6c, 0x6d, 0xa3, 0xa4] or at in boxes:
					check(is_equal_approx(h, rise), "deck " + str(at))
				elif id == 0x7f:
					if at not in steps:
						lower.append(at)
					check(is_equal_approx(h, rise * .5 if at in steps else -drop * .5), "ladder " + str(at))
				elif (
					(id >= 0x70 and id <= 0x75)
					or (id == 0 and at not in mid_boxes)
					or (
						id
						in [
							0x9c, 0x9e, 0x9f, 0xa0, 0xa5, 0xa6, 0xa7, 0xa8, 0xa9, 0xaa, 0xab, 0xac, 0xae, 0xaf
						]
					)
				):
					check(is_equal_approx(h, -drop), "trench " + str(at))
				elif raw.get_pixelv(at).g8 <= 9:
					check(is_zero_approx(h), "middle floor " + str(at))
		check(lower.size() == 4, "lower ladders")
		for box: Vector2i in boxes:
			var foot := Vector2(box) + Vector2(.5, 1.)
			check(is_equal_approx(stage.elevation(foot), rise), "chest foot")
			check(stage.all_items.any(func(item): return item.at == foot), "chest sprite")
		for ladder: Vector2i in steps + lower:
			var bottom: float = -drop if ladder in lower else 0.
			var height: float = drop if ladder in lower else rise
			var last := bottom + height
			for n in 9:
				var h: float = stage.elevation(Vector2(ladder) + Vector2(.5, n / 8.))
				check(h <= last and last - h < height * .23, "ladder ramp " + str(n))
				last = h
			host.place_test(ladder.x, ladder.y + 1)
			for direction in [Vector2.UP, Vector2.DOWN]:
				var start: Vector2 = host.pos
				for n in 16:
					host.walk(direction, 1. / 60., 1)
					host.refresh()
					check(host.pos == start + direction * (n + 1) * 2., "ladder travel " + str([ladder, n]))
					if n % 4 == 3:
						await RenderingServer.frame_post_draw
					for i in 3:
						var point: Vector2 = stage.spots[i]
						var t := clampf(ladder.y + 1. - point.y, 0., 1.)
						check(
							absf(stage.elevation(point) - (bottom + smoothstep(0., 1., t) * height)) < .025,
							"individual ladder heights"
						)
						check(
							(
								absf(
									(
										stage.feet[i].position.y
										- stage.project(point).y
										+ .025 * stage.ratio(point)
									)
								)
								< .001
							),
							"foot shadow"
						)
				check(Vector2i(host.pos / 16.) == ladder + Vector2i(direction), "walk " + str(ladder))
		var behind := Vector2i(29, 24) if code == "61" else Vector2i(33, 29)
		host.place_test(behind.x, behind.y)
		host.refresh()
		var cover: Vector3 = stage.actors[0].material.get_shader_parameter("ledge")
		check(cover.x < stage.pivot.x and stage.pivot.x < cover.y and cover.z < stage.pivot.y, "behind deck")
		check(not stage.feet[0].visible, "shadow not on ledge")
		host.tilted = false
		host.refresh()
		check(
			host.map_shadows.cast.get_shader_parameter("grid") == host.mat.get_shader_parameter("grid"),
			"flat shadows"
		)
		host.tilted = true
		host.refresh()
		check(
			(
				host.map_shadows.cast.get_shader_parameter("grid")
				== stage.plan.material.get_shader_parameter("grid")
			),
			"deck shadows"
		)
		print("PLATFORMS ", code, " ladders ", steps + lower, " chests ", boxes, " errors ", errors)
	host.noclip = original_noclip


func slopes():
	var old_noclip: bool = host.noclip
	host.noclip = false
	for code in ["00", "01"]:
		host.open_map(host.by_code[code])
		host.fly = false
		host.place_test(224, 93)
		host.refresh()
		var area = stage.city
		check(
			area.slopes != null and area.slopes.get_size() == host.grid.get_size() * 8, "world height field"
		)
		check(
			host.grid.get_data() == preload("res://assets/maps/grids/00.png").get_data(),
			"original terrain grid"
		)
		check(area.grid.get_data() == host.visual_grid.get_data(), "terrain matches scenery")
		var coast_tiles := {}
		var bridges := 0
		for y in area.grid.get_height():
			for x in area.grid.get_width():
				var t: int = area.grid.get_pixel(x, y).r8
				if t >= 0x42 and t <= 0x4b:
					if not coast_tiles.has(t):
						coast_tiles[t] = Vector2i(x, y)
				if t == 0x40 or t == 0x41:
					check(is_zero_approx(stage.elevation(Vector2(x + .5, y + .5))), "level bridge")
					bridges += 1
		check(
			coast_tiles.size() == 10 and bridges == 49 and not host.island_view,
			"mainland shore and bridge coverage"
		)
		for at in [Vector2(335.5, 48.25), Vector2(285.5, 115.5), Vector2(218.5, 95.), Vector2(420.5, 146.)]:
			for i in range(25):
				check(is_zero_approx(stage.elevation(at + Vector2(0., i / 8.))), "flat world " + str(at))
		for at in [Vector2(424.5, 148.5), Vector2(425.5, 148.5)]:
			check(area.water(at) == 1. and area.slope_sample(at).g > .9, "water alias " + str(at))
		var peaks := 0
		for obj in stage.all_items:
			if obj.at == Vector2(427., 145.) and obj.size == Vector2(2., 2.):
				peaks += 1
		check(peaks == 1, "complete island peak")
		for step in range(1, 6):
			host.route_step(Vector2.DOWN, code)
			host.refresh()
			await RenderingServer.frame_post_draw
			check(Vector2i(host.pos / 16.) == Vector2i(224, 93 + step), "walking across bridge")
			check(absf(stage.elevation(stage.spots[0])) < .062, "bridge approach")
			for i in 3:
				var pos: Vector2 = stage.spots[i]
				check(
					absf(stage.feet[i].position.y - stage.project(pos).y + .025 * stage.ratio(pos)) < .001,
					"bridge contact"
				)
		if code == "00":
			await coast_pixels()
			await world_pixels()
		# 00 的显示层将大陆、邪马台分开。原卡上第 50 格桥在岛上，须实际切换显示层。
		host.place_test(58, 336)
		host.refresh()
		area = stage.city
		check(host.island_view and area.grid.get_data() == host.visual_grid.get_data(), "island shore layer")
		for y in area.grid.get_height():
			for x in area.grid.get_width():
				if area.grid.get_pixel(x, y).r8 not in [0x40, 0x41]:
					continue
				check(
					(
						Vector2i(x, y) == Vector2i(58, 330)
						and is_zero_approx(stage.elevation(Vector2(x + .5, y + .5)))
					),
					"level island bridge"
				)
				bridges += 1
		check(bridges == 50, "all bridge tiles")
		for at in [Vector2(58.5, 336.5), Vector2(59.5, 336.5)]:
			check(area.water(at) == 1. and area.slope_sample(at).g > .9, "island water alias " + str(at))
		print(
			"SLOPES ",
			code,
			" coast variants ",
			coast_tiles.size(),
			" bridge tiles ",
			bridges,
			" errors ",
			errors
		)
	host.noclip = old_noclip


# 在实际视口逐像素比对原岸线。关光后草、暗边、水纹应该分别落到原图的三种材质上。
func coast_pixels():
	var saved: Vector2 = host.pos
	var atlas: Image = host.map_library.images.tags("00")
	host.fly = true
	host.unlit = true
	var old_distance: float = stage.distance
	var old_pitch: float = stage.pitch
	var cells := [
		Vector2i(223, 94),
		Vector2i(427, 140),
		Vector2i(430, 138),
		Vector2i(419, 144),
		Vector2i(420, 145),
		Vector2i(421, 146),
		Vector2i(420, 148),
		Vector2i(363, 192),
		Vector2i(379, 225),
		Vector2i(420, 143)
	]
	for i in cells.size():
		var cell: Vector2i = cells[i]
		var t := 0x42 + i
		check(host.grid.get_pixelv(cell).r8 == t, "coast reference " + str(t))
		stage.pitch = .66
		stage.distance = 5.
		host.pos = Vector2(cell) * 16. + Vector2(8., 8.)
		host.refresh()
		for frame in 4:
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var count := [0, 0, 0]
		var bad := 0
		var tile := Vector2i(t % 16, t / 16) * 16
		for y in 16:
			for x in 16:
				var uv := Vector2i(x, y)
				var source := atlas.get_pixelv(tile + uv)
				var at := Vector2(cell) + (Vector2(uv) + Vector2(.5, .5)) / 16.
				var dest := image.get_pixelv(Vector2i(stage.project(at)))
				var kind := 2 if source.r8 & 8 else (0 if source.r8 & 16 else 1)
				count[kind] += 1
				var actual := 1 if dest.v < .22 else (2 if dest.b > dest.g else 0)
				if actual != kind:
					bad += 1
		check(count.min() > 0 and bad == 0, "pixel coast mask " + str(count) + " deviations " + str(bad))
		print("COAST %02X" % t, " pixels grass/ink/water ", count, " deviations ", bad)
	stage.distance = old_distance
	stage.pitch = old_pitch
	host.unlit = false
	host.fly = false
	host.pos = saved
	host.refresh()


# 用原图像素中心作参照。草地随同一地面平面透视，前景的整行像素只使用脚点比例。
func world_pixels():
	var saved: Vector2 = host.pos
	var was_flying: bool = host.fly
	var was_unlit: bool = host.unlit
	var distance: float = stage.distance
	var art: Image = stage.city.anim if stage.city.anim_count else stage.city.atlas
	host.fly = true
	host.unlit = true
	stage.distance = 9.5
	# 分别检查临水草地、桥头沙土、松树尖、林缘树脚与完整的丘陵。
	var points := [
		Vector2i(420, 146), Vector2i(224, 93), Vector2i(218, 93), Vector2i(216, 95), Vector2i(226, 93)
	]
	for cell: Vector2i in points:
		var tile: int = host.grid.get_pixelv(cell).r8
		var standing: bool = tile in [0x14, 0x24, 0x26]
		var bad := 0
		var tested := 0
		for pan: float in [-5.5, 0., .125, 5.5]:
			host.pos = (Vector2(cell) + Vector2(.5 + pan, .5)) * 16.
			host.refresh()
			for frame in 3:
				await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var foot := Vector2(cell) + Vector2(0., 1.)
			var origin := Vector2i(tile % 16, tile / 16) * 16
			for y in 16:
				for x in 16:
					var px := Vector2i(x, y)
					if standing and stage.city.layers.get_pixelv(origin + px).r8 == 0:
						continue
					# 后排树脚会被前一行盖住，前排的尖梢也会透出后排。
					if (tile == 0x14 and y >= 8) or (tile == 0x24 and y < 8):
						continue
					var uv := (Vector2(px) + Vector2(.5, .5)) / 16.
					var screen: Vector2 = (
						stage.project(foot) + (uv - Vector2.DOWN) * stage.ratio(foot)
						if standing
						else stage.project(Vector2(cell) + uv)
					)
					var source := art.get_pixelv(origin + px + Vector2i(0, stage.phase * 256))
					var actual := image.get_pixelv(Vector2i(screen))
					tested += 1
					if (
						maxi(
							abs(source.r8 - actual.r8),
							maxi(abs(source.g8 - actual.g8), abs(source.b8 - actual.b8))
						)
						> 2
					):
						bad += 1
		check(tested > 100 and bad == 0, "unwarped %02X: %d / %d" % [tile, bad, tested])
		print("WORLD %02X" % tile, " pixels ", tested, " deviations ", bad)
	stage.distance = distance
	host.unlit = was_unlit
	host.fly = was_flying
	host.pos = saved
	host.refresh()


func speed():
	print("Startup ", Time.get_ticks_msec(), " ms")
	for code in ["00", "02", "0D", "06", "28", "51", "36"]:
		var start := Time.get_ticks_usec()
		host.open_map(host.by_code[code])
		var took := Time.get_ticks_usec() - start
		for j in 7:
			await RenderingServer.frame_post_draw
		start = Time.get_ticks_usec()
		for j in 60:
			host.elapsed += 1. / 60.
			host.refresh()
			await RenderingServer.frame_post_draw
		var duration := Time.get_ticks_usec() - start
		print(
			"TIMING ",
			code,
			" load ",
			took / 1000,
			" ms, render loop (60 submissions) ",
			snappedf(duration / 1000., .1),
			" ms"
		)


func press(code: int):
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = code
	host._input(event)
	host.refresh()


func switches():
	stage.move_camera(Vector2(.12, .05))
	host.refresh()
	check(stage.angle > 0. and stage.squash > .66, "manual camera")
	press(KEY_HOME)
	check_center()
	for code in [
		"00", "02", "0D", "06", "51", "05", "61", "5D", "28", "31", "32", "R56-12", "4D", "09", "0B"
	]:
		host.open_map(host.by_code[code])
		host.refresh()
		check_center()
		var saved: Vector2 = host.pos
		for j in 3:
			await RenderingServer.frame_post_draw
		var orig := root.get_texture().get_image().get_data()
		for button in [KEY_F3, KEY_F6, KEY_F2, KEY_F11, KEY_F12]:
			press(button)
			for j in 2:
				await RenderingServer.frame_post_draw
			var changed := orig != root.get_texture().get_image().get_data()
			if button in [KEY_F3, KEY_F6]:
				check(not changed, "removed palette and normal controls stay inactive")
			else:
				check(changed, "toggle " + str(button))
			press(button)
			for j in 2:
				await RenderingServer.frame_post_draw
			check(orig == root.get_texture().get_image().get_data(), "restore " + str(button))
		press(KEY_T)
		check(stage.night, "night")
		press(KEY_T)
		check(!stage.night, "day")
		press(KEY_SPACE)
		check(host.fly and not stage.actors[0].visible, "free camera")
		press(KEY_SPACE)
		check(!host.fly and stage.actors[0].visible, "follow")
		press(KEY_F1)
		check(stage.visible and is_equal_approx(stage.k, .0124), "only low perspective")
		press(KEY_M)
		check(!stage.visible and host.overview, "overview")
		press(KEY_M)
		for v in [1, 2, 0]:
			press(KEY_F5)
			check(host.layer_view == v and stage.visible == (v == 0), "layer")
		check(saved == host.pos, "position")
		check_center()
		if code != "28":
			stage.move_camera(Vector2(-.1, 0.))
			host.refresh()
			check(stage.angle < 0., "manual offset before map change")
		print("KEYS ", code)


# 关闭调色后按原图像素中心取屏幕颜色。顶面 8 行与立面 24 行应当刚好对应两格原图。
func city_wall_pixels():
	host.open_map(host.by_code["10"])
	host.fly = true
	host.pos = Vector2(14.5, 25.) * 16.
	stage.distance = 6.25
	for pitch in [.54, .66, .86]:
		stage.pitch = pitch
		host.refresh()
		for frame in 3:
			await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		var rise: float = stage.wall_height()
		var errors_by_face := [0, 0]
		for x in [11, 12, 13, 16]:
			for row in 32:
				var id: int = host.grid.get_pixel(x, 25 + row / 16).r8
				var origin := Vector2i(id % 16, id / 16) * 16
				for i in 16:
					var u: float = x + (i + .5) / 16.
					var at := Vector2(u, 26.5 + (row + .5) / 16. if row < 8 else 27.)
					var h := rise if row < 8 else rise * (1. - (row - 8 + .5) / 24.)
					var pixel := shot.get_pixelv(Vector2i(stage.project(at, -h)))
					var source: Color = stage.city.atlas.get_pixelv(origin + Vector2i(i, row % 16))
					if (
						maxi(
							maxi(absi(pixel.r8 - source.r8), absi(pixel.g8 - source.g8)),
							absi(pixel.b8 - source.b8)
						)
						> 2
					):
						errors_by_face[int(row >= 8)] += 1
		check(errors_by_face == [0, 0], "wall cap/front pixels " + str(errors_by_face))
		print("CITY WALL ", pitch, " pixels ", 4 * 16 * 32, " cap/front deviations ", errors_by_face)


# 对墙后的道具分别抓取正常帧、关闭遮挡帧、隐藏物件帧。中间列以外单独
# 检查墙角的开口，避免按整格裁掉支架或将相邻的通道也当作墙顶。
func inspect_wall_cut(item: Dictionary, tripod: bool):
	var sprite: Sprite2D = item.sprites[0]
	var mat: ShaderMaterial = sprite.material
	var foot: Vector2 = item.at
	host.pos = (foot + Vector2.DOWN * .25) * 16.
	host.refresh()
	for tick in 2:
		await RenderingServer.frame_post_draw
	var actual := root.get_texture().get_image()
	mat.set_shader_parameter("cover_kind", -1)
	await RenderingServer.frame_post_draw
	var exposed := root.get_texture().get_image()
	sprite.hide()
	await RenderingServer.frame_post_draw
	var empty := root.get_texture().get_image()
	mat.set_shader_parameter("cover_kind", stage.city.kind)
	sprite.show()
	var edge: float = stage.project(foot, -.54 * stage.stair_lift()).y
	var base: Vector2 = stage.project(foot)
	var scale: float = stage.ratio(foot)
	var leaked := 0
	var missing := 0
	var masked := 0
	var shown := 0
	for y in range(ceili(base.y - scale), floori(base.y), 2):
		var dy: float = (y + .5 - stage.pivot.y) / stage.zoom
		var depth: float = (dy + .54 * stage.stair_lift()) / (stage.squash + stage.k * dy)
		var top_y: float = stage.eye.y + depth
		var origin: float = stage.project(Vector2(0., top_y)).x
		var width: float = stage.ratio(Vector2(0., top_y))
		for x in range(ceili(base.x - .5 * scale), floori(base.x + .5 * scale), 2):
			if exposed.get_pixel(x, y) == empty.get_pixel(x, y):
				continue
			var top_x: float = (x + .5 - origin) / width
			var cell := Vector2i(floori(top_x), floori(top_y))
			if not stage.city.inside(cell) or absf(y + .5 - edge) < .1:
				continue
			var tile: Color = stage.city.floor_grid.get_pixelv(cell)
			var wall: bool = tile.g8 == 13 and tile.r8 != 8 and stage.city.rows[tile.r8] == 0
			if y + .5 > edge and wall:
				masked += 1
				if actual.get_pixel(x, y) != empty.get_pixel(x, y):
					leaked += 1
			elif item.kind != "stair" or not wall:
				shown += 1
				if actual.get_pixel(x, y) != exposed.get_pixel(x, y):
					missing += 1
	var which := str([stage.key, foot, stage.pitch])
	check(
		leaked == 0 and missing == 0, "wall cut " + which + " leaking/overclipped " + str([leaked, missing])
	)
	if tripod:
		check(masked > 0 and shown > 0, "missing tripod edge " + which)
	if item.kind == "stair":
		check(masked > 0 and shown > 0, "missing stair edge " + which)
	if tripod or item.kind == "stair":
		print("WALL CUT ", which, " covered ", masked, " visible ", shown)


# 在相同视角分别绘制有箱和隐藏该箱的画面，检查墙后区域与墙顶上方的实际可见性。
func occlusion():
	var old_light: bool = host.unlit
	var old_distance: float = stage.distance
	var old_pitch: float = stage.pitch
	host.unlit = true
	await city_wall_pixels()
	stage.distance = 7.
	stage.pitch = .66
	var boxes := 0
	var hidden := 0
	var fires := 0
	var props := 0
	var steps := 0
	var tripods := 0
	for entry in host.maps:
		if int(entry.kind) not in [4, 8]:
			continue
		host.open_map(host.by_code[entry.code])
		host.fly = true
		if not entry.fires.is_empty():
			var texture: Texture2D = stage.backdrop.material.get_shader_parameter("fire_walls")
			check(texture == host.mat.get_shader_parameter("fire_walls"), "same torch mask")
			var mask := texture.get_image()
			for fire in entry.fires:
				var cell := Vector2i(fire[0], fire[1]) / 16
				check(
					mask.get_pixelv(cell).r8 == 0 and mask.get_pixelv(cell + Vector2i.DOWN).r8 == 0,
					"torch casts on itself " + str(cell)
				)
				fires += 1
			check(mask.get_data().has(255), "rock must block torchlight")
		for item in stage.all_items:
			var foot: Vector2 = item.at
			var cell := Vector2i(foot)
			if item.kind != "chest":
				if not stage.city.inside(cell):
					continue
				var front: Color = stage.city.floor_grid.get_pixelv(cell)
				if front.g8 != 13 or front.r8 == 8 or stage.city.rows[front.r8] != 0:
					continue
				var id: int = host.grid.get_pixelv(cell + Vector2i.UP).r8
				var tripod: bool = stage.city.bank == 9 and id in [0x9f, 0xa5]
				if item.kind == "stair":
					steps += 1
				else:
					props += 1
				await inspect_wall_cut(item, tripod)
				if tripod:
					tripods += 1
					for view in [Vector2(.54, .2), Vector2(.90, -.2)]:
						stage.pitch = view.x
						stage.tilt = view.y
						await inspect_wall_cut(item, true)
					stage.pitch = .66
					stage.tilt = 0.
				continue
			host.pos = (foot + Vector2.DOWN) * 16.
			host.refresh()
			for frame in 3:
				await RenderingServer.frame_post_draw
			var shown := root.get_texture().get_image()
			item.sprites[0].hide()
			for frame in 2:
				await RenderingServer.frame_post_draw
			var empty := root.get_texture().get_image()
			var wall: Color = stage.city.floor_grid.get_pixelv(cell)
			var blocked: bool = wall.g8 == 13 and wall.r8 != 8 and stage.elevation(foot) < .001
			var base: Vector2 = stage.project(foot)
			var scale: float = stage.ratio(foot)
			if stage.city.platforms:
				# 兵粮洞的 7E 往前升至上方台面，0C 从箱脚往下落，只有前者能遮住箱锁。
				var level: float = stage.elevation(foot - Vector2(0., .5))
				base.y += scale * (stage.elevation(foot) - level)
				if wall.r8 in [0x0c, 0x0d, 0x7e]:
					blocked = wall.r8 == 0x7e and level < 0.
				var sprite: Sprite2D = item.sprites[0]
				check(absf(sprite.position.y + scale * .5 - base.y) < .01, "chest on ground " + str(cell))
			var lid := 0
			var lock := 0
			for x in range(-5, 6):
				for y in [3, 4, 10, 11]:
					var at := Vector2i(base + Vector2(x, -y) * scale / 16.)
					if shown.get_pixelv(at) != empty.get_pixelv(at):
						if y <= 4:
							lock += 1
						else:
							lid += 1
			check(
				lid == 22 and lock == (0 if blocked else 22),
				(
					"box "
					+ str(cell + Vector2i.UP)
					+ " lid/base "
					+ str([lid, lock])
					+ " blocked="
					+ str(blocked)
				)
			)
			boxes += 1
			hidden += int(blocked)
	check(props == 25 and steps == 3 and tripods == 6, "wall fixture coverage")
	print("TERRAIN COVER props ", props, " tripods ", tripods, " stairs ", steps, " errors ", errors)
	check(boxes == 103 and fires == 21, "fixture coverage")
	print("OCCLUSION chests ", boxes, " behind rock ", hidden, " fires ", fires, " errors ", errors)
	stage.distance = old_distance
	stage.pitch = old_pitch
	host.unlit = old_light
	host.refresh()


# 沿真实碰撞和传送路径走，核对角色和阴影在不同高度仍使用同一个脚点。
func check_feet():
	for slot in 3:
		var actor: Sprite2D = stage.actors[slot]
		var shadow: Sprite2D = stage.feet[slot]
		if not actor.visible:
			continue
		var scale_at: float = stage.ratio(stage.spots[slot])
		var contact: Vector2 = actor.position + Vector2.DOWN * actor.scale.y * 16. * .493
		check(
			shadow.visible and contact.distance_to(shadow.position) < .09 * scale_at, "foot gap " + str(slot)
		)


# 从墙外的黑底取样。轮轴的实色像素应随高度投影，原地板位置不得再留下第二根轴。
func check_winch():
	var item: Dictionary
	for prop in stage.all_items:
		if prop.kind == "winch":
			item = prop
	if item.is_empty():
		check(false, "missing winch")
		return
	check(item.size == Vector2(4, 14) and item.at == Vector2(14., 6.5), "winch source span")
	check(stage.city.shade_map.get_pixel(199, 88).g > .8, "winch contact")
	check(
		stage.city.floor_grid.get_pixel(12, 5).r8 == 0x11 and stage.city.floor_grid.get_pixel(14, 5).r8 == 8,
		"winch background"
	)
	var old_fly: bool = host.fly
	host.fly = true
	host.place_test(10, 7)
	for pose in [Vector2(-.245, .54), Vector2(0, .66), Vector2(.245, .92)]:
		stage.tilt = pose.x
		stage.pitch = pose.y
		host.refresh()
		for j in 2:
			await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		for x in [14.25, 14.5, 14.75]:
			var p := Vector2(x, 5.5)
			var lifted := Vector2i(stage.project(p, -stage.stair_lift()))
			var flat := Vector2i(stage.project(p))
			check(
				frame.get_pixelv(lifted).v > .29 and frame.get_pixelv(flat).v < .12,
				"winch projection " + str(pose) + " " + str(x)
			)
	stage.reset_camera()
	host.fly = old_fly
	host.refresh()


# 二层木梯应由八个可站立的踏面和八个可见的立面组成，轮换视角检查实际帧。
func loft_pixel(frame: Image, point: Vector2, h: float) -> Color:
	var pixel := Vector2i(stage.project(point, stage.elevation(point) - h))
	if not Rect2i(Vector2i.ZERO, frame.get_size()).has_point(pixel):
		check(false, "loft outside frame " + str(pixel))
		return Color.BLACK
	return frame.get_pixelv(pixel)


func inspect_lofts():
	var total := 0
	var annexes := 0
	var steps := 0
	host.tilted = true
	host.unlit = false
	stage.reset_camera()
	stage.dof = false
	for i in host.maps.size():
		var entry: Dictionary = host.maps[i]
		if entry.bank != 10:
			continue
		host.open_map(i)
		var span: Vector4 = stage.city.loft
		if span == Vector4.ZERO:
			continue
		# 额外取景空间覆盖倾斜视角最远处的侧屋。
		stage.distance = 11.50
		total += 1
		host.fly = true
		var attached: bool = span.y + 1. < host.grid.get_width()
		if attached:
			annexes += 1
		check(host.grid.get_data() == host.map_library.images.image(entry.grid).get_data(), "loft map source")
		for view in [Vector2(.66, 0.), Vector2(.54, .23), Vector2(.85, -.23)]:
			stage.pitch = view.x
			stage.tilt = view.y
			host.refresh()
			for j in 2:
				await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			var high: float = stage.dais_height()
			var rise: float = stage.wall_height()
			check(
				(
					is_equal_approx(high, 1.75 * stage.stair_lift())
					and is_equal_approx(rise - high, 1.5 * stage.stair_lift())
				),
				"two storey clearance"
			)
			check(is_zero_approx(stage.elevation(Vector2(span.z + .5, span.w + 2.5))), "lower landing")
			for x in [span.x - .5, span.y + .5]:
				var cap := loft_pixel(frame, Vector2(x, span.w - .5), rise)
				var end := loft_pixel(frame, Vector2(x, span.w + .25), (high + rise) * .5)
				var rail := loft_pixel(frame, Vector2(x, span.w + .75), high)
				check(
					cap.g > .68 and rail.g > .68 and end.r > .48 and end.b < .55,
					"loft wall junction " + str([view, x, cap, end, rail])
				)
			if attached:
				var side := Vector2(span.y + 2.5, 1.5)
				check(
					loft_pixel(frame, side, high).g > .68 and stage.elevation(side + Vector2.DOWN * 3.) == 0.,
					"low annex"
				)
			if is_zero_approx(view.y):
				# 从木楼两侧向内取样，楼下侧墙的砖脚不允许穿过地毯。
				# 只在墙体遮挡对照中隔离后处理，避免把相邻墙的 HDR 光晕认作墙体像素。
				stage.finish.visible = false
				await RenderingServer.frame_post_draw
				var covered := root.get_texture().get_image()
				stage.walls.hide()
				await RenderingServer.frame_post_draw
				var bare := root.get_texture().get_image()
				for x in [span.x + .075, span.y - .075]:
					for y in [span.w - .75, span.w - .35]:
						var pos := Vector2(x, y)
						check(
							loft_pixel(covered, pos, high) == loft_pixel(bare, pos, high),
							"loft wall through floor " + str(pos)
						)
				host.refresh()
			for j in 8:
				var step := Vector2(span.z + .5, span.w + j * .25)
				var tread := loft_pixel(frame, step + Vector2.DOWN * .16, high * (1. - j * .125))
				var riser := loft_pixel(frame, step + Vector2.DOWN * .25, high * (1. - (j + .5) * .125))
				check(tread.r > riser.r + .23, "wood tread " + str([view, j, tread, riser]))
				steps += 1
		stage.reset_camera()
	host.fly = false
	stage.dof = true
	host.refresh()
	check(total == 15 and annexes == 7, "loft layouts")
	print("LOFTS ", total, " annexes ", annexes, " views 3 visible steps ", steps, " errors ", errors)


func interiors():
	host.fly = false
	host.noclip = false
	host.unlit = false
	var steps := 0
	var links := 0
	var upper := 0
	var grounded := 0
	var winches := 0
	for i in host.maps.size():
		var entry: Dictionary = host.maps[i]
		if int(entry.kind) not in [2, 3, 4, 8]:
			continue
		host.open_map(i)
		if entry.code in ["6C", "S45-30", "V14-30-45"]:
			await check_winch()
			winches += 1
		var loft: Vector4 = stage.city.loft
		var stairs: Dictionary = stage.city.stairs.duplicate()
		var shade: Image = stage.city.shade_map
		for item in stage.all_items:
			if item.kind not in ["jar", "stool", "table", "desk", "tray", "screen", "chair"]:
				continue
			if item.kind == "screen" and stage.city.court:
				continue
			var anchor := Vector2i(item.at * 16.)
			var reach := int(item.size.x * 8.)
			var sample := Vector2i(0, -5) if item.kind == "jar" else Vector2i(-2, -4)
			if item.kind == "screen":
				sample = Vector2i(0, -7)
			if item.kind in ["table", "desk", "tray"]:
				sample = Vector2i(0, -2)
			var value := shade.get_pixelv(anchor + sample).g
			if item.kind in ["table", "desk", "tray"]:
				value = 0.
				for x in range(-reach, reach):
					value = maxf(value, shade.get_pixelv(anchor + sample + Vector2i(x, 0)).g)
			check(value > .6, "contact " + str(item.kind) + " " + str(item.at))
			grounded += 1
		if loft != Vector4.ZERO:
			upper += 1
			var high: float = stage.dais_height()
			check(high > 0., "loft")
			for j in 9:
				var h: float = stage.elevation(Vector2(loft.z + .5, loft.w + .25 * j))
				check(is_equal_approx(h, high * (1. - j * .125)), "loft step " + str(j))
			host.place_test(int(loft.z), int(loft.w) + 2)
			var start: Vector2 = host.pos
			for dir: Vector2 in [Vector2.UP, Vector2.DOWN]:
				for tick in roundi(host.step_seconds() * 60) * 3:
					host.walk(dir, 1. / 60., 1)
					host.refresh()
					check_feet()
				check(
					host.pos == (start + Vector2.UP * 48 if dir == Vector2.UP else start),
					"loft traversal " + str(host.pos)
				)
		if stairs.is_empty():
			continue
		var origin := Vector2i(entry.origin[0], entry.origin[1])
		for cell: Vector2i in stairs:
			steps += 1
			var offset: float = stage.stair_offset(Vector2(cell) + Vector2(.5, .625))
			check(
				(
					host.grid.get_pixelv(cell).g8 == 9
					and (offset > 0. if absi(stairs[cell]) == 1 else offset < 0.)
				),
				"stair direction " + str(cell)
			)
			var goal: Array = host.doors.get(cell + origin, [])
			if goal.is_empty():
				check(entry.code == "59" and cell == Vector2i(7, 8), "missing stair travel " + str(cell))
				print("NO LINK ", entry.code, " ", cell)
				continue
			var found := false
			for dir: Vector2i in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP]:
				var neighbor := cell + dir
				if not host.valid(Vector2(neighbor) * 16. + Vector2(8., 8.)):
					continue
				host.place_test(neighbor.x, neighbor.y)
				host.walk(Vector2(-dir), host.step_seconds() * .75, 1)
				host.refresh()
				check_feet()
				await RenderingServer.frame_post_draw
				host.walk(Vector2(-dir), host.step_seconds() * .25, 1)
				check(
					host.maps[host.index].code == goal[2], "stair travel " + str(cell) + " to " + str(goal[2])
				)
				host.open_map(i)
				found = true
				links += 1
				break
			check(found, "no approach " + str(cell))
	check(winches == 3, "winch map coverage")
	print("WINCH maps ", winches, " angles 3 errors ", errors)
	check(steps == 56 and links == 55 and upper == 15 and grounded == 558, "interior coverage")
	print(
		"INTERIORS steps ",
		steps,
		" linked ",
		links,
		" lofts ",
		upper,
		" furniture ",
		grounded,
		" errors ",
		errors
	)
	var checked := 0
	host.fly = true
	for code in ["02", "0D", "0E", "1D", "1A"]:
		host.open_map(host.by_code[code])
		for pitch in [.54, .66, .84]:
			stage.pitch = pitch
			stage.tilt = .18 if pitch != .66 else 0.
			for item in stage.all_items:
				if item.pad == 0:
					continue
				host.pos = item.at * 16.
				host.refresh()
				var point: Vector2 = item.at - Vector2.DOWN * roundf(item.pad / .66) / 16.
				var sprite: Sprite2D = item.sprites[0]
				var foot: Vector2 = (
					sprite.position
					+ Vector2.DOWN * (sprite.texture.get_height() * .5 - item.pad) * sprite.scale.y
				)
				check(
					foot.distance_to(stage.project(point)) < .01,
					"padding " + str(item.kind) + " " + str(item.at)
				)
				checked += 1
			await RenderingServer.frame_post_draw
	stage.pitch = .66
	stage.tilt = 0.
	check(checked > 0, "contact angle coverage")
	print("CONTACT angles 3 samples ", checked, " errors ", errors)


# 沿房屋每一列的实际下缘（含帐篷收边）检查接触影；林带按单株树脚测量。
func inspect_contacts(item: Dictionary):
	var sprite: Sprite2D = item.sprites[0]
	var shadow: Sprite2D = item.base_shadow
	var art := sprite.texture.get_image()
	var shade := shadow.texture.get_image()
	var shift := Vector2i(-shadow.offset) - Vector2i(art.get_width() / 2, art.get_height())
	var grove: bool = item.kind == "tree"
	if grove:
		check(art.get_used_rect().position.y > 0, "no cropped tree tops")
		for x in range(0, art.get_width(), 16):
			var rect := art.get_region(Rect2i(x, 0, 16, art.get_height())).get_used_rect()
			check(
				rect.size.y == 15 and rect.size.x >= 13 and rect.position.y > 0,
				"whole crown " + str(item.at) + " " + str(rect)
			)
	for x in range(8 if grove else 0, art.get_width(), 16 if grove else 1):
		var y := art.get_height() - 1
		while y >= 0 and art.get_pixel(x, y).a < .5:
			y -= 1
		if not grove and y < art.get_height() - 10:
			continue
		check(
			y >= 0 and shade.get_pixelv(shift + Vector2i(x, y + 1)).a > .57,
			"detached " + item.kind + " " + str(item.at) + " column " + str(x)
		)


func grounding():
	var found := {"house": 0, "palace": 0, "tent": 0, "tree": 0, "screen": 0, "prop": 0}
	var corners := 0
	for i in host.maps.size():
		var entry: Dictionary = host.maps[i]
		if int(entry.kind) not in [1, 2, 3, 6, 9]:
			continue
		host.open_map(i)
		var seen := {}
		for item in stage.all_items:
			if item.kind == "screen" and not stage.city.court:
				found.screen += 1
				var half := int(item.size.x * 8.)
				var wing := 7. if stage.city.bank == 14 else 8.
				for x in range(-half, half):
					var y: float = -6.5 + 4.7 * clampf((absf(x + .5) - half + wing) / wing, 0., 1.)
					var point: Vector2 = item.at + Vector2(x + .5, y) / 16.
					var cell := Vector2i(point.floor()) + Vector2i.UP
					check(
						stage.city.wall_plan == null or stage.city.wall_plan.get_pixelv(cell).r8 == 0,
						"screen inside wall " + str(point)
					)
					check(
						stage.city.shade_map.get_pixelv(Vector2i(point * 16.)).g > .56,
						"screen shadow " + str(point)
					)
			if item.kind in ["house", "palace", "tent"]:
				check(item.has("base_shadow"), "missing foundation")
			if not item.has("base_shadow"):
				continue
			found[item.kind] += int(item.size.x) if item.kind == "tree" else 1
			var part: Sprite2D = item.sprites[0]
			var base: Sprite2D = item.base_shadow
			if part.visible:
				check(base.visible and base.scale.is_equal_approx(part.scale), "shadow scale")
				check(
					(
						base.position.distance_to(
							part.position + Vector2.DOWN * part.texture.get_height() * .5 * part.scale.y
						)
						< .01
					),
					"shadow origin"
				)
			if not seen.has(part.texture):
				inspect_contacts(item)
				seen[part.texture] = true
		if int(entry.kind) == 1:
			for y in host.grid.get_height():
				for x in host.grid.get_width():
					if host.grid.get_pixel(x, y).r8 != 0x94:
						continue
					corners += 1
					await check_grass_corner(Vector2i(x, y))
		if i % 5 == 0:
			await RenderingServer.frame_post_draw
	check(
		(
			corners == 20
			and found.house == 393
			and found.palace == 30
			and found.tent == 58
			and found.screen == 22
			and found.prop == 7
		),
		"grounding coverage " + str(found)
	)
	print("GROUNDING ", found, " bank corners ", corners, " errors ", errors)


func check_grass_corner(cell: Vector2i):
	var light: bool = host.unlit
	var fly: bool = host.fly
	host.fly = true
	host.unlit = true
	host.pos = Vector2(cell) * 16. + Vector2(8, 8)
	host.refresh()
	for frame in 3:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var bad := 0
	var raw: Image = host.map_library.images.tags(host.maps[host.index].key)
	for y in range(8, 16):
		# 94 右半幅属于原图转角。外沿的连续黑底现在露出立面，不能算作水平草地。
		var edge := 16
		while edge > 8 and (raw.get_pixelv(stage.city.pos(0x94) + Vector2i(edge - 1, y)).r8 & 2) == 0:
			edge -= 1
		for x in range(1, mini(15, edge)):
			var uv := Vector2(x + .5, y + .5) / 16.
			var point: Vector2 = stage.project(Vector2(cell) + uv)
			var expected: Color = stage.city.atlas.get_pixelv(Vector2i(15, 2) * 16 + Vector2i(x, y - 8))
			var actual := image.get_pixelv(Vector2i(point))
			if (
				maxi(
					abs(expected.r8 - actual.r8),
					maxi(abs(expected.g8 - actual.g8), abs(expected.b8 - actual.b8))
				)
				> 2
			):
				bad += 1
	check(bad == 0, "bank top " + str(cell) + " deviations " + str(bad))
	host.unlit = light
	host.fly = fly
	host.refresh()


# 取三套图块库中紧贴崖边的实际通行格，与单独关闭崖顶的同帧地面比较。
func check_cliff_roads():
	var roads := [
		["06", 18, 6], ["P61-16", 4, 10], ["09", 3, 16], ["2D", 8, 13],
		["P49-18", 1, 24], ["P61-10", 5, 12], ["P60-20", 3, 28],
		["31", 2, 42], ["32", 2, 42]
	]
	host.unlit = true
	host.fly = true
	for row in roads:
		host.open_map(host.by_code[row[0]])
		host.place_test(row[1], row[2])
		host.fly = true
		check(host.valid(host.pos) and not host.valid(host.pos + Vector2.DOWN * 16.), "road above cliff")
		for pitch in [.54, .66, .87]:
			stage.pitch = pitch
			host.refresh()
			for i in 3:
				await RenderingServer.frame_post_draw
			var actual := root.get_texture().get_image()
			var ground: ShaderMaterial = stage.backdrop.material
			var rise: float = ground.get_shader_parameter("cliff_rise")
			check(rise > 0., "cliff active")
			ground.set_shader_parameter("cliff_rise", 0.)
			for i in 2:
				await RenderingServer.frame_post_draw
			var reference := root.get_texture().get_image()
			ground.set_shader_parameter("cliff_rise", rise)
			for dx in (3 if row[0] == "06" else 1):
				var at := Vector2(row[1] + dx + .5, row[2] + .75)
				var point := Vector2i(stage.project(at))
				check(actual.get_pixelv(point) == reference.get_pixelv(point), "road %s at %s" % [at, pitch])
	host.fly = false
	host.unlit = false
	stage.reset_camera()


# 对关口、山寨和村落按实际图块验证，保留原始通行格和 F1 俯视素材。
func inspect_passes():
	# 陡视角的左侧崖顶会穿过虚拟方向盘。只对照地形本身，触屏覆盖另由 check_touch 检验。
	var buttons: bool = host.front.touch.visible
	host.front.touch.hide()
	var saved_unlit: bool = host.unlit
	var saved_time: float = host.elapsed
	var saved_zoom: float = stage.distance
	var count := 0
	var posts := 0
	var houses := 0
	var ridges := 0
	for i in host.maps.size():
		var entry: Dictionary = host.maps[i]
		if int(entry.bank) not in [6, 7, 8, 11]:
			continue
		host.open_map(i)
		var area = stage.city
		if area.cliffs:
			ridges += 1
		if entry.code == "R103-14":
			check(
				not area.cliffs and area.wall_plan.get_pixel(16, 27).r8 == 2, "camp wall mistaken for cliff"
			)
		var post_seen := false
		for y in area.grid.get_height():
			for x in area.grid.get_width():
				var id: int = area.grid.get_pixel(x, y).r8
				if area.bank == 11 and id in [0xf0, 0xf1]:
					check(
						area.rows[id] == 0 and area.floor_grid.get_pixel(x, y).r8 == id, "outcrop as sprite"
					)
					count += 1
				if area.bank != 8 or id not in [0x98, 0x9e, 0x9a]:
					continue
				post_seen = true
				posts += 1
				for j in range(2, 15):
					for k in [4, 5]:
						var c: Color = area.atlas.get_pixelv(area.pos(id) + Vector2i(k, j))
						check(c.r8 > c.g8 and c.g8 > c.b8, "post colour " + str([x, y, k, j]))
		if post_seen:
			houses += 1
		check((stage.wildfire.count > 0) == (entry.code == "32"), "wildfire scope")
		if i % 4 == 0:
			await RenderingServer.frame_post_draw
	check(
		count == 20 and ridges == 12 and houses == 13 and posts == 34,
		"pass coverage " + str([count, ridges, houses, posts])
	)
	print("PASS MAPS cliffs ", ridges, " corners ", count, " timber posts ", posts, " on ", houses, " maps")
	await check_cliff_roads()
	for code in ["31", "32"]:
		host.open_map(host.by_code[code])
		host.unlit = true
		host.fly = true
		host.pos = Vector2(8., 34.25) * 16.
		stage.distance = 9.
		var plan: Image = stage.city.wall_plan
		for x in range(3, 13):
			check(
				(
					plan.get_pixel(x, 34).r8 == host.grid.get_pixel(x, 34).r8
					and plan.get_pixel(x, 35).g8 == host.grid.get_pixel(x, 35).r8
				),
				"gate span"
			)
		for pitch in [.54, .66, .87]:
			stage.pitch = pitch
			host.refresh()
			# 逐像素对照原图时只对这组关隘测试用 1:1 采样。山寨通路仍按真实手机分辨率测试。
			if host.mobile_world:
				host.mobile_world.set_source_pitch(1.)
				host.mobile_world.bind_pixels(stage.backdrop.material)
			for j in 3:
				await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			var errors_top := 0
			var checks := 0
			# 同高崖顶接缝必须与 DB 的底纹和相位逐像素一致。
			for cell in [
				Vector2i(1, 34),
				Vector2i(1, 35),
				Vector2i(0, 36),
				Vector2i(14, 34),
				Vector2i(14, 35),
				Vector2i(15, 36)
			]:
				for y in 16:
					for x in 16:
						var pt := Vector2(cell) + Vector2(x + .5, y + .5) / 16.
						var px := Vector2i(stage.project(pt, -stage.wall_height()))
						if not Rect2i(Vector2i.ZERO, shot.get_size()).has_point(px):
							continue
						var c := shot.get_pixelv(px)
						var expected: Color = stage.city.atlas.get_pixelv(
							stage.city.pos(0xdb) + Vector2i(x, y)
						)
						if (
							maxi(
								abs(c.r8 - expected.r8),
								maxi(abs(c.g8 - expected.g8), abs(c.b8 - expected.b8))
							)
							> 2
						):
							errors_top += 1
						checks += 1
			print("CLIFF ", code, " pitch ", pitch, " checked ", checks, " deviations ", errors_top)
			check(checks >= 1000 and errors_top == 0, "cliff internal edge")
	stage.reset_camera()
	stage.distance = saved_zoom
	host.unlit = false
	host.fly = false
	await verify_wildfire()
	host.elapsed = saved_time
	host.unlit = saved_unlit
	host.open_map(host.by_code["31"])
	check(
		stage.wildfire.lines.is_empty() and not stage.backdrop.material.get_shader_parameter("fire_lit"),
		"fire cleared"
	)
	host.front.touch.visible = buttons


func verify_wildfire():
	var fire = stage.wildfire
	check(fire.count == 291 and fire.field.texture != null and fire.lines.size() == 28, "fire mask coverage")
	# 取优化前原卡亮度图（含缩图）的逐相位 SHA-256。切换时必须复用同一张纹理。
	var expected := [
		"f876907f35737335f9ee269bfc29565c9ee842eeb206ff8597b83aa1566911b7",
		"70c5e2c2bf9eabb417a333568884678c174e9e44f64ab37308d5de1ea96509fb",
		"2e80ece2b99c73b75b8f9a3fada2cc8af61369ac29d8ab098fee511f3e420be6",
		"1a1a817d34c7ba8ac093e90df1e867e6a505f101220155d8d5dfb28298815922",
		"6404fd6c046ae42a4b0d8892cf4c6aadc69fb3091fd92bdff7e68e3698cf3b16",
		"994b6b13f646d743b016808ab9597749284e24f6bc37bb62f28f913be42f34d7",
		"f876907f35737335f9ee269bfc29565c9ee842eeb206ff8597b83aa1566911b7"
	]
	var shared: Texture2D = fire.field.texture
	var last := PackedByteArray()
	host.place_test(8, 33)
	for frame in 7:
		host.elapsed = (frame + .1) * 16. / 60.
		host.refresh()
		for j in 2:
			await RenderingServer.frame_post_draw
		check(fire.current == frame and stage.phase == frame, "fire palette phase")
		var shot := root.get_texture().get_image().get_data()
		check(shot != last, "static fire colour")
		last = shot
		check(fire.field.texture == shared, "one shared light field")
		var image: Image = shared.get_image()
		check(
			preload("res://tools/support/effect_reference.gd").sha(image.get_data()) == expected[frame],
			"full fire luminance and mips " + str(frame)
		)
	print("FIRE 7 palette states, ", fire.count, " original tiles, one shared texture")


# 赤壁保留原台账，验证真彩画面、两相水纹、六帧行船和两种相机使用的同一套分层。
func inspect_fleet():
	host.open_map(host.by_code["0C"])
	var sea = host.fleet
	var grid: Image = host.grid
	var old: PackedByteArray = grid.get_data()
	var samples := {}
	var ships := 0
	var links := 0
	for y in grid.get_height():
		for x in grid.get_width():
			var key := Vector2i(x, y)
			var id := grid.get_pixelv(key).r8
			var tile: Color = host.visual_grid.get_pixelv(key)
			check(tile.r8 == 0xc9 and tile.g8 == 10, "clear water")
			if id in sea.SHIPS:
				check(sea.moored.has(key), "ship position")
				ships += 1
			if id in sea.CHAINS:
				var step := Vector2i.DOWN if id == 0xc8 else Vector2i.RIGHT
				check(
					sea.chains.has(key) and sea.moored.has(key - step) and sea.moored.has(key + step),
					"paired chain"
				)
				links += 1
			samples[id] = key
	check(ships == 48 and links == 67 and samples[0xd2] == Vector2i(8, 7), "fleet layout")
	check(Vector2i(host.pos / 16.) == Vector2i(8, 10) and host.facing[0] == Vector2.UP, "fleet entry")
	var pattern := FileAccess.get_file_as_bytes("res://data/world/chibi.chr")
	var frames = preload("res://game/world/boat_frames.gd")
	host.refresh()
	for j in 2:
		await RenderingServer.frame_post_draw
	for id in sea.SHIPS + sea.CHAINS:
		var tile: Image = (sea.moored if id in sea.SHIPS else sea.chains)[samples[id]].texture.get_image()
		var expected: Image = frames.painted(frames.ANCHORED, (sea.SHIPS + sea.CHAINS).find(id))
		check(tile.get_data() == expected.get_data(), "anchored colors, chain and foam")
	for f in 6:
		var image: Image = sea.frames[f].get_image()
		for y in 16:
			for x in 16:
				var a := f * 64 + (x / 8 * 2 + y / 8) * 16 + y % 8
				var bit := 7 - x % 8
				var ink := ((pattern[a] >> bit) & 1) + 2 * ((pattern[a + 8] >> bit) & 1)
				check((ink == 0) == (image.get_pixel(x, y).a8 == 0), "ship CHR")
	for d: Vector2 in [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN]:
		var pos: Vector2 = host.pos
		host.walk(d, host.step_seconds(), 1)
		host.refresh()
		check(host.pos == pos + d * 16. and host.maps[host.index].code == "0C", "sailing")
		for frame in 2:
			host.gait = frame * 128
			host.refresh()
			var offset := 4 if d.x else (2 if d.y < 0 else 0)
			check(
				sea.player.texture == sea.frames[frame + offset] and sea.player.flip_h == (d.x > 0),
				"ship direction"
			)
			check(sea.player.get_child(0).texture == sea.player.texture, "reflected frame")
	var base: Vector2 = sea.moored[Vector2i(8, 7)].position
	var saved: float = host.capture_time
	host.capture_time += .7
	host.elapsed = 16. / 60. + .001
	host.refresh()
	check(stage.phase == 1 and sea.moored[Vector2i(8, 7)].position != base, "ship and waves")
	host.capture_time = saved
	for pitch in [.54, .92]:
		for angle in [-.245, .245]:
			stage.pitch = pitch
			stage.tilt = angle
			host.refresh()
			for key: Vector2i in sea.chains:
				var link: Sprite2D = sea.chains[key]
				var vertical := grid.get_pixelv(key).r8 == 0xc8
				var step := Vector2i.DOWN if vertical else Vector2i.RIGHT
				for sign in [-1, 1]:
					var ship: Sprite2D = sea.moored[key + step * sign]
					var end := Vector2(0., sign * 8.) if vertical else Vector2(sign * 8., 1.)
					var uv := ship.to_local(link.to_global(end))
					check(absf(uv.x) < 8. and uv.y < 0. and uv.y >= -16., "hull fastening")
			await RenderingServer.frame_post_draw
	stage.reset_camera()
	host.refresh()
	host.tilted = false
	host.refresh()
	check(
		not stage.visible and sea.player.visible and host.party.all(func(a): return not a.visible),
		"flat sailing"
	)
	press(KEY_M)
	check(sea.visible and not sea.player.visible, "original overview")
	press(KEY_M)
	host.tilted = true
	host.refresh()
	press(KEY_SPACE)
	check(not sea.player.visible, "fleet free camera")
	press(KEY_SPACE)
	check(sea.player.visible and host.grid.get_data() == old, "fleet return and grid")
	host.open_map(host.by_code["02"])
	check(not sea.visible and stage.actors[0].visible and stage.feet[0].visible, "crew ashore")
	print("FLEET ships ", ships, " chains ", links, " poses 6 directions 4")


# 用无后期的真彩画面逐像素检查岸壁上下取样、末排树冠和镂空树干的投影。
# 同一机位只清除根须通道，确认短影落在两棵树脚下，并在进入下一格前消退。
func inspect_tree_feet():
	host.tilted = true
	host.unlit = false
	host.open_map(host.by_code["P29-16"])
	host.fly = true
	host.place_test(13, 6)
	stage.distance = 7.
	stage.dof = false
	host.refresh()
	var area = stage.city
	for id in [0x12, 0x15]:
		var outside := 0 if id == 0x12 else 15
		var corner: Color = area.layers.get_pixelv(area.pos(id) + Vector2i(outside, 0))
		check(corner.r8 == 0 and corner.g8 == 0x20 and corner.b8 == 0, "empty crown corner and caster")
		check(area.layers.get_pixelv(area.pos(id) + Vector2i(8, 6)).r8 == 8, "crown core")
	for j in 4:
		await RenderingServer.frame_post_draw
	var normal := root.get_texture().get_image()
	var mat: ShaderMaterial = stage.backdrop.material
	var old: Texture2D = mat.get_shader_parameter("shades")
	var plain: Image = area.shade_map.duplicate()
	plain.clear_mipmaps()
	for y in plain.get_height():
		for x in plain.get_width():
			var c := plain.get_pixel(x, y)
			c.b = 0.
			plain.set_pixel(x, y, c)
	plain.generate_mipmaps()
	mat.set_shader_parameter("shades", ImageTexture.create_from_image(plain))
	for j in 3:
		await RenderingServer.frame_post_draw
	var bare := root.get_texture().get_image()
	mat.set_shader_parameter("shades", old)
	var affected := Vector2i.ZERO
	var far := 0
	for side in 2:
		for u in range(3, 13):
			for v in [0, 1, 2, 3, 4, 14, 15]:
				var at := Vector2(12 + side, 7) + Vector2(u + .5, v + .5) / 16.
				var px := Vector2i(stage.project(at))
				var delta := bare.get_pixelv(px).g8 - normal.get_pixelv(px).g8
				if v <= 4 and delta > 5:
					affected[side] += 1
				if v > 4 and absi(delta) > 3:
					far += 1
	print("FOREST FOOT contact ", affected, " distant ", far)
	check(affected.x >= 32 and affected.y >= 32 and far == 0, "separate, short root shadows")
	stage.dof = true
	stage.reset_camera()
	host.fly = false


# 斜视时，视线越过一个像素行也可能跨列。逐行检查 2F 右侧与水面连通的黑底缺口。
# 返回首先看到的岸顶、泥土立面，或透过缺口可见的后方原图。
func near_shore_color(area, atlas: Image, front: Vector2, r: Vector2, denom: float, behind: Color) -> Color:
	var uv := Vector2i(front * 16.) % 16
	var grass := atlas.get_pixelv(area.pos(0x28) + Vector2i(uv.x, uv.y % 8))
	if uv.y < 8 or uv.x < 8:
		return grass
	var column := uv.x
	for row in range(uv.y, 6, -1):
		var solid := row == 7
		for x in range(column, 16):
			if (
				(
					host
					. map_library
					. images
					. tags(host.display_art.key)
					. get_pixelv(area.pos(0x2f) + Vector2i(x, row))
					. r8
				)
				& 2
			):
				solid = true
				break
		if solid:
			if row == uv.y:
				return grass
			var depth: float = (front.y - floorf(front.y) - (row + 1) / 16.) * denom / stage.drop
			return atlas.get_pixelv(area.pos(0x2f) + Vector2i(column, 8 + floori(depth * 8.)))
		var shift: float = (front.y - floorf(front.y) - row / 16.) * (stage.angle + stage.k * r.x)
		column = floori((front.x - floorf(front.x) + shift) * 16.)
		if column >= 16:
			return behind
		if column < 8:
			return grass
	return behind


func inspect_groves():
	var grove_maps := 0
	var bank_maps := 0
	var stones := 0
	var nearby := 0
	var tested := Vector3i.ZERO
	var bad := Vector3i.ZERO
	host.unlit = true
	stage.reset_camera()
	for entry in host.maps:
		if entry.kind != 5:
			continue
		host.open_map(host.by_code[entry.code])
		host.fly = true
		host.refresh()
		var area = stage.city
		var trees := false
		var bank := false
		for y in host.grid.get_height():
			for x in host.grid.get_width():
				var t: int = host.grid.get_pixel(x, y).r8
				if t in [0x28, 0x2e, 0x2f, 0x3a, 0x50, 0x51, 0x57]:
					bank = true
				if area.rows[t] != 8:
					continue
				if t in [0x59, 0x5a, 0x5b]:
					stones += 1
					check(area.shade_map.get_pixel(x * 4 + 2, y * 4 + 2).a8 == 0, "stone is not a canopy")
				else:
					trees = true
		if trees:
			grove_maps += 1
		if bank:
			bank_maps += 1
		check(
			area.shade_map.has_mipmaps() and area.shade_map.get_size() == host.grid.get_size() * 4,
			"canopy lighting"
		)
		await RenderingServer.frame_post_draw
		if entry.code not in ["3D", "27"]:
			continue
		var land: bool = entry.code == "3D"
		var atlas: Image = host.map_library.images.image(entry.tiles)
		host.place_test(17 if land else 13, 37 if land else 3)
		stage.distance = 8.
		for cam: Vector2 in [Vector2(.66, 0.), Vector2(.54, .225), Vector2(.88, -.225)]:
			stage.pitch = cam.x
			stage.tilt = cam.y
			host.refresh()
			# 27 的运河船停在岸壁前。先确认实物存在，再独立检查其后方的原图。
			if entry.code == "27":
				check(host.front.campaign.ferry.visible, "moored canal boat")
				host.front.campaign.ferry.hide()
			for j in 3:
				await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			var bounds := Rect2i(Vector2i.ZERO, shot.get_size())
			for part in 3:
				# 0 岸壁，1 树根，2 树冠。50/51 树干下方的断面来自原版 28。
				var cells: Array
				if part == 0:
					cells = (
						[
							Vector2i(13, 39),
							Vector2i(16, 39),
							Vector2i(17, 38),
							Vector2i(19, 37),
							Vector2i(22, 37)
						]
						if land
						else [Vector2i(9, 3), Vector2i(13, 3), Vector2i(14, 3)]
					)
				else:
					cells = (
						[Vector2i(15, 34), Vector2i(16, 34), Vector2i(20, 35), Vector2i(21, 35)]
						if land
						else [Vector2i(13, 3), Vector2i(14, 3)]
					)
				for cell: Vector2i in cells:
					if part == 2:
						cell.y -= 1
					var t: int = host.grid.get_pixelv(cell).r8
					if part == 0 and t in [0x50, 0x51]:
						t = 0x28
					for v in range(8 if part == 0 else 0, 16):
						for u in 16:
							# 2F 右半岸壁沿原图轮廓收进，弧边和水线另由 inspect_rims 核对。
							if part == 0 and t == 0x2f and u >= 8:
								continue
							var orig := atlas.get_pixelv(area.pos(t) + Vector2i(u, v))
							if orig.a8 == 0:
								continue
							var at := Vector2(cell) + Vector2(u + .5, v + .5) / 16.
							var level: float
							if part == 0:
								at.y = cell.y + 1.
								level = stage.drop * (v - 7.5) / 8.
							else:
								var h := (
									lerpf(.46, 0., (v + .5) / 16.)
									if part == 1
									else lerpf(1.21, .46, (v + .5) / 16.)
								)
								level = -h * stage.stair_lift()
							var px := Vector2i(stage.project(at, level))
							if not bounds.has_point(px):
								continue
							# 2F 内凹角从侧面看时，前一格岸顶会盖住部分岸壁。将屏幕像素反投影到那块草地。
							if part == 0 and t == 0x2f:
								var r: Vector2 = (Vector2(px) + Vector2(.5, .5) - stage.pivot) / stage.zoom
								var denom: float = stage.squash + stage.k * r.y
								var front: Vector2 = (
									stage.eye + Vector2(r.x * stage.squash - stage.angle * r.y, r.y) / denom
								)
								if front.x < cell.x and area.water(front) == 0.:
									var top_id: int = host.grid.get_pixelv(Vector2i(front)).r8
									check(top_id == 0x2f and floori(front.y) == cell.y + 1, "near bank")
									orig = near_shore_color(area, atlas, front, r, denom, orig)
									nearby += 1
							tested[part] += 1
							var c := shot.get_pixelv(px)
							if (
								maxi(absi(c.r8 - orig.r8), maxi(absi(c.g8 - orig.g8), absi(c.b8 - orig.b8)))
								> 2
							):
								if bad[part] < 2:
									print(
										"GROVE deviation ",
										entry.code,
										" ",
										cam,
										" ",
										cell,
										" ",
										Vector2i(u, v),
										" ",
										orig,
										" ",
										c
									)
								bad[part] += 1
	# 67 的完整石阵页为 128 × 45，按导出的原图独立统计 59、5A、5B。
	var original: Image = preload("res://assets/maps/grids/67.png")
	var expected := 0
	for y in original.get_height():
		for x in original.get_width():
			if original.get_pixel(x, y).r8 in [0x59, 0x5a, 0x5b]:
				expected += 1
	check(grove_maps == 9 and bank_maps == 8 and expected == 1150 and stones == expected, "forest coverage")
	check(
		nearby > 0 and tested.x > 2000 and tested.y > 2400 and tested.z > 3400 and bad == Vector3i.ZERO,
		"bank roots leaves " + str([tested, bad])
	)
	print(
		"GROVES forests ",
		grove_maps,
		" banks ",
		bank_maps,
		" rocks ",
		stones,
		" bank/trunk/leaf pixels ",
		tested,
		" occluded ",
		nearby,
		" deviations ",
		bad
	)
	stage.reset_camera()
	await inspect_tree_feet()
	host.refresh()


# 室内外渲染复核
func inspect_rooms():
	host.tilted = true
	host.unlit = false
	host.fly = false
	host.capture_time = 3.
	stage.reset_camera()
	stage.dof = true
	stage.evening = 0.
	var rooms := 0
	var halls := 0
	var furniture := 0
	var clipped := []
	var corners := 0
	var towns := 0
	var windows := 0
	var fronts := 0
	var beds := 0
	var tents := 0
	var solo := 0
	for entry: Dictionary in host.maps:
		if int(entry.kind) not in [2, 3] and int(entry.bank) not in [1, 13] and entry.code != "03":
			continue
		host.open_map(host.by_code[entry.code])
		host.refresh()
		var room: bool = int(entry.kind) in [2, 3] and entry.code != "0C"
		var city = stage.city
		check(host.interior_view == room and city.indoor == room, "room classification")
		if room:
			rooms += 1
			if city.court:
				halls += 1
				check(is_equal_approx(stage.wall_height(), 2.04 * stage.stair_lift()), "hall wall height")
			check(host.court_view == city.court and stage.hdr, "indoor HDR")
			check(
				(
					not stage.light
					and stage.finish.material.get_shader_parameter("num") == 0
					and not host.air.visible
				),
				"indoor light state"
			)
			check(stage.depth_effects and stage.finish.visible, "indoor focus")
			check(
				stage.backdrop.material.get_shader_parameter("room_count") == 1 + city.lamps.size(),
				"indoor sources"
			)
			check(stage.backdrop.material.get_shader_parameter("room_shadows"), "room cast shadows")
			for j in 2:
				await RenderingServer.frame_post_draw
			var day := root.get_texture().get_image().get_data()
			if city.wall_plan != null:
				for item in stage.all_items:
					if item.kind == "throne":
						continue
					if item.kind == "bed":
						check_bed(item)
						beds += 1
					for part in item.sprites:
						if not part.visible:
							continue
						furniture += 1
						check(
							(
								part.material.get_shader_parameter("cover_kind") == city.kind
								and part.material.get_shader_parameter("plan") == stage.walls.plan_tex
							),
							"wall binding"
						)
						part.material.set_shader_parameter("wall_rise", 0.)
				await RenderingServer.frame_post_draw
				if day != root.get_texture().get_image().get_data():
					clipped.append(entry.code)
			stage.evening = 1.
			host.capture_time = 17.
			host.refresh()
			await RenderingServer.frame_post_draw
			check(day == root.get_texture().get_image().get_data(), "indoor time stability")
			if stage.walls.tent:
				tents += 1
				await check_tent()
			stage.evening = 0.
			host.capture_time = 3.
			host.tilted = false
			host.refresh()
			check(
				(
					host.mat.get_shader_parameter("unlit_view")
					and host.depth.visible
					and not host.air.visible
					and host.mat.get_shader_parameter("room_shadows")
				),
				"flat room"
			)
			check(
				(
					host.depth.material.get_shader_parameter("court")
					and host.mat.get_shader_parameter("room_count") == 1 + city.lamps.size()
				),
				"flat indoor lighting"
			)
			host.tilted = true
			continue
		check(
			stage.light and not stage.backdrop.material.get_shader_parameter("room_shadows"),
			"outdoor or cave light"
		)
		if city.bank not in [1, 13] or city.wall_plan == null:
			continue
		var plan: Image = city.wall_plan
		var initial := corners
		var count := 0
		for y in plan.get_height():
			for x in plan.get_width():
				if city.bank == 1 and host.grid.get_pixel(x, y).r8 == 0x95:
					count += 1
				if plan.get_pixel(x, y).r8 != 6 or (y > 0 and plan.get_pixel(x, y - 1).r8 != 0):
					continue
				var joined := false
				for col in [x - 1, x + 1]:
					if col >= 0 and col < plan.get_width() and plan.get_pixel(col, y).r8 not in [0, 6]:
						joined = true
				check(city.shallow_cap(x, y) == joined, "corner height")
				if joined:
					corners += 1
				else:
					solo += 1
		if corners > initial:
			towns += 1
		if count == 0:
			continue
		windows += count
		fronts += 1
		var flat: Image = host.mat.get_shader_parameter("painted").get_image()
		for pic: Image in [city.atlas, flat]:
			var ref := pic.get_region(Rect2i(city.pos(0x6f) + Vector2i(8, 0), Vector2i(8, 16)))
			for dx in [0, 8]:
				var strip := pic.get_region(Rect2i(city.pos(0x95) + Vector2i(dx, 0), Vector2i(8, 16)))
				check(strip.get_data() == ref.get_data(), "window coloring")
	check(halls == 19, "palace count " + str(halls))
	print(
		"ROOMS ",
		rooms,
		" halls ",
		halls,
		" furniture ",
		furniture,
		" occlusion changes ",
		clipped,
		" beds ",
		beds,
		" tents ",
		tents
	)
	print(
		"TOWNS ", towns, " corners ", corners, " isolated ", solo, " double windows ", windows, " in ", fronts
	)
	check(rooms == 97 and "P41-20" in clipped and beds == 83 and tents == 5, "room coverage")
	check(towns == 32 and corners == 83 and windows == 34 and fronts == 13, "town coverage")


# 从实际包的真彩无光照画面中检测原图缺角是否露出水纹。岸上深色像素仍由 inspect_groves 独立核对。
func inspect_rims():
	host.tilted = true
	host.unlit = true
	stage.reset_camera()
	stage.dof = false
	var count := 0
	var bad := 0
	for code in ["3D", "2A"]:
		host.open_map(host.by_code[code])
		host.fly = true
		var forest: bool = code == "3D"
		host.place_test(16 if forest else 55, 39 if forest else 25)
		stage.distance = 8.
		var corners := (
			[Vector2i(16, 39), Vector2i(17, 38)]
			if forest
			else [Vector2i(55, 26), Vector2i(53, 28), Vector2i(58, 26)]
		)
		for cam: Vector2 in [Vector2(.66, 0.), Vector2(.54, .225), Vector2(.88, -.225)]:
			stage.pitch = cam.x
			stage.tilt = cam.y
			host.refresh()
			for j in 3:
				await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			for cell: Vector2i in corners:
				var t: int = host.grid.get_pixelv(cell).r8
				check(t in [0x2f, 0x3e, 0x3f], "shore tile " + str([cell, t]))
				for v in [14, 15]:
					for dx in 3:
						var u := dx if t == 0x3e else 15 - dx
						var at := Vector2(cell) + Vector2(u + .5, v + .5) / 16.
						var px := Vector2i(stage.project(at, stage.drop))
						if not Rect2i(Vector2i.ZERO, shot.get_size()).has_point(px):
							continue
						count += 1
						var c := shot.get_pixelv(px)
						if c.b8 <= 100 or c.b8 <= c.r8:
							if bad < 4:
								print(
									"RIM deviation ", code, " ", cam, " ", cell, " ", Vector2i(u, v), " ", c
								)
							bad += 1
	check(count >= 80 and bad == 0, "shore corner coverage " + str([count, bad]))
	host.unlit = false
	host.fly = false
	stage.reset_camera()
	stage.dof = true
	host.open_map(host.by_code["28"])
	host.refresh()
	var huts := 0
	for item in stage.all_items:
		if item.kind == "prop" and item.has("base_shadow"):
			huts += 1
			check(item.size == Vector2(4, 3), "whole thatch roof " + str(item.size))
	check(huts == 7, "huts " + str(huts))
	var city = stage.city
	check(city.atlas.get_pixelv(city.pos(0x15) + Vector2i(12, 8)).a8 == 0, "post shadow")
	for y in [25, 30, 45, 49, 53]:
		check(
			city.floor_grid.get_pixel(39, y).r8 == 0x72 and city.floor_grid.get_pixel(40, y).r8 == 0x73,
			"gate path " + str(y)
		)
	print("RIMS pixels ", count, " deviations ", bad, " huts ", huts, " gates 5")


# 核对实际地形计划和斜视水面。转角遮罩只影响渲染，不改通行数据。
func inspect_shore_turns():
	host.tilted = true
	host.unlit = true
	stage.reset_camera()
	stage.dof = false
	var towns := 0
	var mud := 0
	var walls := 0
	var changes := 0
	var pixels := 0
	var bad := 0
	for entry in host.maps:
		var town: bool = entry.kind == 1
		if not town and int(entry.bank) not in [7, 8, 15]:
			continue
		host.open_map(host.by_code[entry.code])
		host.fly = true
		host.refresh()
		for j in 2:
			await RenderingServer.frame_post_draw
		var plan: Image = stage.terrain.get_texture().get_image()
		var prev := towns + mud
		var grid: Image = host.grid
		for y in grid.get_height() - 1:
			for x in range(1, grid.get_width() - 1):
				var id := grid.get_pixel(x, y).r8
				if town and id not in [0x59, 0x5b, 0x5c, 0x94]:
					continue
				if not town and id not in [0x6f, 0x7b, 0x31, 0x7a]:
					continue
				var actual := plan.get_pixel(x + 32, y + 32).r8
				var left := id in [0x59, 0x5c] if town else id in [0x6f, 0x31]
				var turn := (
					grid.get_pixel(x, y + 1).g8 == 10 and grid.get_pixel(x + (-1 if left else 1), y).g8 == 10
				)
				if turn:
					if town:
						towns += 1
					else:
						mud += 1
					var expect := (
						(0x59 if left else (0x94 if id == 0x94 else 0x5b))
						if town
						else (0x6f if left else 0x7b)
					)
					check(actual == expect, "corner plan " + str([x, y, id, actual]))
				elif town and id == 0x5b:
					walls += 1
					check(actual == 0x5a, "closed bank by wall")
				else:
					check(actual == id, "straight bank " + str([x, y, id, actual]))
		if towns + mud != prev:
			changes += 1
	# 对准实际水位，从两侧看，不能再取到黑色背景或透出泥地。
	var points := {
		"02": [[6, 16], [15, 16]],
		"37": [[19, 26], [28, 26]],
		"1D": [[10, 11], [19, 11]],
		"0B": [[19, 22], [27, 22]],
		"0A": [[25, 22], [31, 22]],
		"57": [[13, 7], [16, 7]],
		"28": [[36, 23], [43, 23]]
	}
	for code in points:
		host.open_map(host.by_code[code])
		host.fly = true
		stage.distance = 6.
		for pos in points[code]:
			var cell := Vector2i(pos[0], pos[1])
			var left: bool = host.grid.get_pixelv(cell + Vector2i.LEFT).g8 == 10
			host.place_test(cell.x, cell.y)
			for cam in [Vector2(.66, 0.), Vector2(.54, .225), Vector2(.88, -.225)]:
				stage.pitch = cam.x
				stage.tilt = cam.y
				host.refresh()
				for j in 2:
					await RenderingServer.frame_post_draw
				var shot := root.get_texture().get_image()
				for y in [14, 15]:
					for dx in 3:
						var x := dx if left else 15 - dx
						var at := Vector2(cell) + Vector2(x + .5, y + .5) / 16.
						var col := shot.get_pixelv(Vector2i(stage.project(at, stage.drop)))
						pixels += 1
						if col.b8 < 100 or col.b8 <= col.r8:
							if bad < 4:
								print("BANK mismatch ", code, " ", cell, cam, Vector2i(x, y), col)
							bad += 1
	print(
		"BANKS town ",
		towns,
		" mud ",
		mud,
		" walls ",
		walls,
		" maps ",
		changes,
		" pixels ",
		pixels,
		" deviations ",
		bad
	)
	check(towns == 113 and mud == 43 and walls == 2 and pixels == 252 and bad == 0, "shore coverage")
	stage.reset_camera()
	stage.dof = true
	host.fly = false
	host.unlit = false
	host.refresh()


# 固定镜头并隐藏队伍，单独对照地面遮挡的开关，防止把人物脚影当成了室内投影。
func inspect_room_shadows():
	var dark := [0, 0]
	var brighter := 0
	for code in ["13", "0D", "07", "P41-20", "S53-6", "1A"]:
		host.open_map(host.by_code[code])
		host.fly = true
		for view in 2:
			host.tilted = view == 0
			host.unlit = false
			host.capture_time = 3.
			stage.evening = 0.
			host.refresh()
			for j in 3:
				await RenderingServer.frame_post_draw
			var mat: ShaderMaterial = stage.backdrop.material if host.tilted else host.mat
			check(mat.get_shader_parameter("room_shadows"), "shadow enabled")
			var on := root.get_texture().get_image()
			stage.evening = 1.
			host.capture_time = 17.
			host.refresh()
			for j in 2:
				await RenderingServer.frame_post_draw
			check(
				on.get_data() == root.get_texture().get_image().get_data(), "shadow time change " + str(view)
			)
			mat.set_shader_parameter("room_shadows", false)
			for j in 2:
				await RenderingServer.frame_post_draw
			var off := root.get_texture().get_image()
			var pixels := 0
			for y in range(0, on.get_height(), 5):
				for x in range(0, on.get_width(), 5):
					var diff := off.get_pixel(x, y).v - on.get_pixel(x, y).v
					if diff > .04:
						pixels += 1
					if diff < -.01:
						brighter += 1
			check(pixels > 15, "missing shadows " + str([view, pixels]))
			dark[view] += pixels
			host.unlit = true
			host.refresh()
			check(not mat.get_shader_parameter("room_shadows"), "unlit toggle")
	print("SHADOWS tilted/flat ", dark, " brighter ", brighter)
	check(brighter == 0, "shadows added light")
	host.tilted = true
	host.unlit = false
	host.fly = false
	stage.evening = 0.
	host.capture_time = 3.
	host.refresh()
