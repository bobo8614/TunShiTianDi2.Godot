extends "res://tools/support/wu_journey.gd"
## 四面接触白衣客和周鲂。始终从实际站位撤退，相遇的两支队伍不能重叠。


func run():
	ready_game()
	start_east()
	for wave in ["01", "03", "04", "05", "JS", "06", "07A", "07B"]:
		check(wu.town.ambushers(wave).is_empty(), "no unrelated troops " + wave)
	approach_from_each_side("02", Stage.Intel.NONE)
	approach_from_each_side("ST", Stage.Intel.NONE)
	approach_from_each_side("ST", Stage.Intel.SENT)
	finish()


func approach_from_each_side(wave: String, intel: int):
	var village := wave == "ST"
	var tested := 0
	var scene := "26" if village else "42"
	var gate: Array = wu.chapter(wave).gate
	var origin := Vector2i(gate[0], gate[1])
	for direction in STEPS:
		wu.wave = wave
		field.s.flags.wu = Stage.START.duplicate(true)
		wu.progress.intel = intel
		if village:
			wu.progress.oath = true
		host.open_map(host.by_code[scene], true)
		var spot: Vector2i = origin + direction
		if not wu.town.can_resume(spot) or host.people.occupied(wu.center(spot)):
			continue
		host.pos = wu.center(spot)
		host.form_up(-Vector2(direction), true)
		host.refresh()
		wu.town.reveal_ambush()
		var before := {}
		for a in host.people.active:
			before[a.id] = [a.cell, a.face, a.data.name]
		var group: Array = wu.town.ambushers(wave)
		check(group.size() == 3, "all ambushers on map")
		wu.progress[wave] = true
		wu.town.populate(scene)
		wu.town.withdraw(group)
		check_departure(wave, before)
		if village:
			check(
				(host.people.at_cell(wu.center(wu.town.original_cell(wu.shiting.SCOUT))) == null) == Stage.warned(wu.progress),
				"scout remains unless dispatched"
			)
		tested += 1
		if errors:
			return
	check(tested == 4, "all four approaches " + wave)
	print("WU EXIT SIDES ", wave, " intel=", intel, " tested=", tested)


func check_departure(key: String, ambush: Dictionary):
	const Exit = preload("res://game/world/story_exit.gd")
	var walk = ui.campaign.walk_scene
	var cast_ids := {"02": [269, 271, 272], "ST": [157, 271, 272]}
	var anchor: Vector2 = host.pos
	var saved := str(wu.progress)
	var rng_state: int = field.army.rng.state
	var actors := []
	var routes := []
	check(
		ui.mode == ui.Mode.APPROACH and not ui.battlefield.visible, "return to town before departure " + key
	)
	check(walk.paths.size() == 3 and walk.active, "only three visible ambushers " + key)
	for path in walk.paths:
		var actor = path[0]
		actors.append(actor)
		routes.append([actor.data.name, path[1], path[2]])
		check(path[4] and actor.id in cast_ids[key] and actor.exiting, "ambusher leaves " + key)
		check(
			ambush.get(actor.id) == [actor.cell, actor.face, actor.data.name],
			"ambusher starts where seen " + key
		)
		var tile := Vector2i(actor.cell / 16.)
		for direction in path[1]:
			tile += Exit.DELTA[direction]
			var p: Vector2 = wu.center(tile)
			if host.in_bounds(p):
				check(host.valid(p) and host.grid.get_pixelv(tile).g8 != 8, "walkable %s %s" % [key, tile])
			check(p != anchor, "avoid player " + key)
		check(Exit.outside(host, tile), "final sprite outside view %s %s" % [key, tile])
	print("WU MAP EXIT ", key, " frames=", walk.end_tick, " ", routes)
	press()
	press(KEY_X)
	check(ui.mode == ui.Mode.APPROACH and walk.active and not walk.ticks, "map exit not interrupted")
	for tick in walk.end_tick:
		for actor in actors:
			if actor in host.people.active:
				for other in host.people.active:
					if actor != other and actor.at.distance_squared_to(other.at) < 12. * 12.:
						check(false, "crowded %s %s %s %s" % [key, actor.id, other.id, tick])
		ui.advance(1. / 60.)
	check(
		not walk.active and ui.mode == ui.Mode.FIELD and host.pos == anchor,
		"restore control without moving " + key
	)
	check(not host.people.active.any(func(a): return a.id in cast_ids[key]), "no ghost ambusher " + key)
	check(
		saved == str(wu.progress) and rng_state == field.army.rng.state,
		"departure does not change save or RNG"
	)
