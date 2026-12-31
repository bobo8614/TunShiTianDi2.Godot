extends SceneTree
## 在原版岩壁、沟渠和梯口直接比较人物开关前后的画面。需图形窗口，可加 --phone-view。
var checks := 0
var errors := 0
var host
var stage


func _initialize():
	call_deferred("run")


func check(value: bool, label: String):
	checks += 1
	if not value:
		printerr("FAIL ", label)
		errors += 1


func frame() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func probe(scene: String, cell: Vector2i, pitch: float):
	host.open_map(host.by_code[scene])
	host.tilted = true
	host.fly = false
	host.place_test(cell.x, cell.y)
	host.form_up(Vector2.DOWN)
	stage.reset_camera()
	stage.move_camera(Vector2(0., pitch))
	host.refresh()
	var here := scene + " " + str(cell) + " " + str(pitch)
	var full := await frame()
	var p: Vector2 = stage.spots[0]
	var top: Vector2 = stage.project(Vector2(p.x, cell.y + 1.), -.54 * stage.stair_lift())
	var half := maxi(2, floori(stage.zoom * .15))
	var center := Vector2i(full.get_size() / 2)
	var foot: Vector2 = stage.project(p)
	check(host.tile_flag(cell + Vector2i.DOWN) == 13, "front wall " + here)
	check(stage.actors[0].visible and stage.feet[0].material != null, "actor and shadow " + here)
	for node in stage.actors + stage.feet:
		node.hide()
	var bare := await frame()
	var count := 0
	var changed := 0
	var covered := 0
	for x in range(center.x - half, center.x + half):
		for y in range(center.y - half, ceili(foot.y + stage.zoom * .09)):
			var delta := full.get_pixel(x, y) - bare.get_pixel(x, y)
			var visible := absf(delta.r) + absf(delta.g) + absf(delta.b) > .08
			if y < center.y and visible:
				count += 1
			if y >= ceili(top.y) + 1:
				covered += 1
				changed += int(visible)
	check(count > half, "head visible " + here)
	check(covered > 0 and changed == 0, "wall in front of feet %d/%d " % [changed, covered] + here)
	host.refresh()


func run():
	host = load("res://game/maps.tscn").instantiate()
	root.add_child(host)
	host.set_process(false)
	host.hidden_hud = true
	host.capture_time = 3.
	host.noclip = false
	stage = host.paper
	for view in [["03", 28, 11], ["04", 28, 36], ["51", 35, 3], ["54", 57, 44], ["53", 26, 26]]:
		for pitch in [0., -.12]:
			await probe(view[0], Vector2i(view[1], view[2]), pitch)
	for code in ["5D", "61"]:
		host.open_map(host.by_code[code])
		var ladder := Vector2i(33, 37) if code == "5D" else Vector2i(29, 35)
		host.place_test(ladder.x, ladder.y + 1)
		host.walk(Vector2.UP, host.step_seconds(), 1)
		host.refresh()
		check(stage.city.platforms and stage.actors[0].visible, "ladder " + code)
		check(Vector2i(host.pos / 16.) == ladder, "ladder travel " + code)
	host.open_map(host.by_code["02"])
	host.refresh()
	check(stage.feet[0].material == null and stage.actors[0].visible, "clear cave material")
	print("CAVE COVER ", checks, " checks, ", errors, " failures")
	host.queue_free()
	await process_frame
	quit(int(errors != 0))
