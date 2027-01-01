extends SceneTree


## 覆盖大地图与洞窟、山道之间的入口。传送落点来自 doors，方向由出口位置确定。
func _initialize():
	call_deferred("run")


func run():
	var app = load("res://game/maps.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.get_node("Overlay").hide()
	app.noclip = false
	app.capture_time = 3.
	var entries := 0
	var black := 0
	var borders := 0
	for e in app.maps:
		if int(e.kind) not in [4, 8] and e.code not in ["65", "66", "68"]:
			continue
		app.open_map(app.by_code[e.code])
		var mountain: bool = e.code in ["65", "66", "68"]
		var rim: bool = e.code not in ["58", "59", "5A", "60", "64"]
		assert(app.finite_map != mountain and app.pass_rim == rim, e.code)
		borders += 1
		for key: Vector2i in app.doors:
			var row: Array = app.doors[key]
			if row[2] != e.code or key.y < 1020 or key.y >= 1380:
				continue
			var world := int(key.y >= 1200)
			app.open_map(world)
			var tile := key - Vector2i(0, 1020)
			var approach := Vector2i.ZERO
			for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				if app.valid(Vector2(tile - d) * 16 + Vector2(8, 8)):
					approach = d
					break
			assert(approach != Vector2i.ZERO, "Missing approach " + e.code)
			app.place_test(tile.x - approach.x, tile.y - approach.y)
			app.route_step(Vector2(approach), e.code)
			var at := Vector2i(row[3], row[4])
			assert(Vector2i(app.pos / 16) == at, "Entry moved " + e.code)
			app.refresh()
			var guard = app.people.at_cell(app.pos)
			if guard:
				assert(
					not guard.body.visible and not guard.flat.visible and not guard.shadow.visible,
					"Guard covers arrival " + e.code
				)
			var leader: Sprite2D = app.paper.actors[0] if app.paper.visible else app.party[0]
			assert(
				leader.visible and leader.position.distance_to(root.get_visible_rect().get_center()) < .01,
				"Off-center " + e.code
			)
			var size: Vector2i = app.grid.get_size()
			var exit := Vector2i.ZERO
			for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				if !Rect2i(Vector2i.ZERO, size).has_point(at + d) or app.grid.get_pixelv(at + d).r8 == 8:
					exit = d
					break
			assert(exit != Vector2i.ZERO, "No outward step " + e.code)
			app.refresh()
			for f in 3:
				await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			var point := Vector2i(app.paper.project(Vector2(at + exit * 3) + Vector2(.5, .5)))
			if not Rect2i(Vector2i.ZERO, size).has_point(at + exit * 3):
				var scenery: bool = mountain or e.code == "5D"
				assert((frame.get_pixelv(point) != Color.BLACK) == scenery, "terrain border " + e.code)
				if not scenery:
					black += 1
			if e.code == "5D":
				assert(app.tile_flag(at + exit) == -1, "5D background must not extend the playable grid")
				for distance in [2, 4, 6]:
					var beyond := Vector2i(app.paper.project(Vector2(at + exit * distance) + Vector2(.5, .5)))
					assert(frame.get_pixelv(beyond) != Color.BLACK, "5D ground beyond " + str(at))
			if e.code == "03":
				frame.save_png(ProjectSettings.globalize_path("res://build/low_cave.png"))
			app.gate_delay = 0
			app.walk(Vector2(exit), app.step_seconds(), 1)
			assert(
				app.index < 2 and app.pos.distance_to(Vector2(tile) * 16 + Vector2(8, 8)) <= 16.1,
				"Return failed " + e.code
			)
			entries += 1
			print("PASS ", e.code, " ", at, " -> ", exit)
	assert(entries == 21 and black == 12 and borders == 28)
	print("PASS ", borders, " maps, ", entries, " round trips, ", black, " black openings")
	quit()
