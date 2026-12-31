extends "res://tools/support/play_story.gd"
## 复用新档到柴桑的第 5 个存档。对照原版在对话时的 OAM 位置、朝向和逐段时长。
const OUT := "res://build/fc2-run/chibi/"
const JP := "res://build/fc2-run/jp/chibi/"
const ACTOR_SLOT := {
	56: 3, 95: 0, 92: 4, 93: 5, 18: 0, 63: 4, 59: 4, 15: 5, 361: 3, 363: 4, 364: 5, 365: 6, 366: 7, 367: 8
}
const FACE := {
	56: 135,
	95: 11,
	92: 175,
	93: 172,
	18: 3,
	63: 252,
	59: 2,
	15: 171,
	361: 273,
	363: 272,
	364: 275,
	365: 276,
	366: 252,
	367: 274
}
const EXPECTED := {
	"wulin_ready": [56],
	"wulin": [56, 95],
	"flee": [56, 95],
	"provisions": [56, 92, 93],
	"camp": [56],
	"hulu_ready": [56],
	"hulu": [56, 18],
	"road": [56, 63],
	"huarong_ready": [56],
	"huarong": [56, 59],
	"release": [56, 59, 15],
	"trial": [361, 363, 364, 365, 367],
	"trial_close": [361, 363],
	"trial_report": [361, 363, 366]
}
var shots := false
var film := {}
var compared := []
var lines := []
var n_dialogue := 0
var lengths := []
const Exit = preload("res://game/world/story_exit.gd")
var leave_frames := {}


# 日版把走到屏幕下缘的角色留在 Y=$FB。宽屏继续往外走，逐帧核实
# 旧落点、方向、速度和完整离屏，再扣除额外的步数核对原版时长。
func measure_departure():
	var walk = c.walk_scene
	if walk.ticks != 0 or walk.paths.size() != 1:
		return
	var path: Array = walk.paths[0]
	var a = path[0]
	if not a.passing or a.id not in [364, 365, 366, 367]:
		return
	var key_name := "2c0" if a.id == 366 else "2b6"
	var ref: Array = film.dialogs[key_name].actors.filter(func(r): return int(r[0]) == ACTOR_SLOT[a.id])[0]
	var start: Vector2 = app.people.display_point(app, a) - app.pos + Vector2(128, 107)
	var distance := int(ref[2] - start.y)
	var speed := 2 if a.id == 366 else 1
	var steps: String = path[1]
	check(
		distance > 0 and distance % 16 == 0 and start.x == ref[1] and int(ref[3]) == 1, "FC exit " + str(a.id)
	)
	check(
		steps == "D".repeat(steps.length()) and int(path[3]) == speed and int(path[2]) == 0,
		"exit motion " + str(a.id)
	)
	var point := Vector2i(a.cell / 16.) + Vector2i.DOWN * (distance / 16)
	var extra := 0
	while not Exit.outside(app, point) and extra < 64:
		point += Vector2i.DOWN
		extra += 1
	check(extra < 64 and steps.length() == distance / 16 + extra, "first offscreen tile " + str(a.id))
	check(not leave_frames.has(a.id), "one exit per actor")
	leave_frames[a.id] = extra * 16 / speed


var last_ticks := 0
var parley := []
var treasure := []
var seen_talk := []
var snap_marks := {}
var starts := []
var shot_count := 0


func snap(tag: String):
	if not shots or stop or snap_marks.has(tag):
		return
	snap_marks[tag] = true
	app.refresh()
	for i in 3:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OUT + "game/" + tag + ".png") == OK, "capture " + tag)
	shot_count += 1


func measure(key_name: String):
	var r: Dictionary = film.dialogs[key_name]
	var cue: String = app.people.cue
	var zero: Vector2i = {"00": Vector2i(0, 1020), "24": Vector2i(464, 540), "50": Vector2i(368, 615)}[c.code]
	var center: Vector2i = cell() + zero
	check(
		c.code.hex_to_int() == int(r.map) and center == Vector2i(r.point[0], r.point[1]),
		key_name + " map/center"
	)
	check(not app.party_member_visible(0), key_name + " concealed party")
	var slots: Dictionary = {}
	for a in r.actors:
		slots[int(a[0])] = a
	var live := {}
	var at := Vector2(128, 111 if c.code == "00" else 107)
	for a in app.people.active:
		check(ACTOR_SLOT.has(a.id) and a.id in EXPECTED[cue], key_name + " unexpected slot " + str(a.id))
		if stop:
			return
		var ref: Array = slots[ACTOR_SLOT[a.id]]
		var pos: Vector2 = app.people.display_point(app, a) - app.pos + at
		check(int(a.data.id) == FACE[a.id], key_name + " actor " + str(a.id))
		var target := Vector2(ref[1], ref[2])
		if key_name == "2c0" and a.id == 366:
			check(
				leave_frames.has(366) and Exit.outside(app, Vector2i(a.cell / 16.)),
				"messenger fully offscreen"
			)
			target.y += leave_frames.get(366, 0) * 2
		check(
			pos == target and dir(a.face) == int(ref[3]),
			key_name + " " + str(a.id) + " at " + str(pos) + " dir " + str(dir(a.face)) + " FC " + str(ref)
		)
		live[a.id] = [int(a.data.id), pos.x, pos.y, dir(a.face)]
	check(live.size() == EXPECTED.get(cue, []).size(), key_name + " cast size")
	compared.append([key_name, cue, [center.x, center.y], live])


func enter_fleet():
	var film0: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JP + "approach.json"))
	var lengths0 := [0, 0]
	var before := 0
	var scroll := 0
	var ode_seen := false
	var samples := []
	walk(U)
	check(ui.mode == ui.Mode.SAIL, "board from Chaisang")
	for tick in 2200:
		if ui.mode != ui.Mode.SAIL:
			break
		c.advance_ferry(TICK)
	check(cell() == Vector2i(304, 180) and c.ferry.aboard() and ui.mode == ui.Mode.APPROACH, "at $8A69")
	for n in 920:
		if stop or ui.mode == ui.Mode.ENCOUNTER:
			break
		if ui.mode == ui.Mode.TALK:
			if scroll == 0 and not f.s.flags.get("chibi_ode_seen", false):
				check(
					cell() == Vector2i(8, 15) and lengths0 == [240, 0] and not app.party_member_visible(0),
					"night banquet at the fleet stop"
				)
				check(
					"\f".join(ui.pages) == c.Four.CHIBI_ODE and ui.words.get_line_count() <= 3,
					"night banquet dialogue"
				)
				if ui.pages[ui.page].begins_with("曹操：对酒当歌"):
					ode_seen = true
					check(
						ui.portrait.visible and ui.portrait.accessibility_name == "曹操",
						"Cao Cao recites on the river"
					)
					await snap("pre-ode")
				key()
				continue
			if scroll == 0:
				check(ode_seen, "ode before prayer")
				check(
					(
						c.code == "0C"
						and cell() == Vector2i(8, 15)
						and lengths0[0] == film0.pans[0].frames.size()
					),
					"prayer stop"
				)
				check(
					(
						film0.dialogue.id == 0x26d
						and app.bgm.current_track == 0x12
						and not app.party_member_visible(0)
					),
					"ship track and prayer"
				)
				check(
					"\f".join(ui.pages) == c.text_for("26d") and ui.pages.size() == 1,
					"Pioneer prayer"
				)
				await snap("pre-prayer")
				scroll = 1
			key()
			continue
		check(ui.mode == ui.Mode.APPROACH, "intro owns control")
		var sailing: bool = c.walk_scene.flotilla
		ui.advance(TICK)
		if not sailing:
			before += 1
			continue
		var idx: int = lengths0[scroll]
		var frame: Dictionary = film0.pans[scroll].frames[idx]
		var point := Vector2(frame.point[0], frame.point[1]) - Vector2(32, 1620)
		var refpos := point * 16 + Vector2(8, 8) + Vector2(0, posmod(-int(frame.offset), 16))
		check(app.pos == refpos and c.code == "0C" and not c.ferry.visible, "origin frame " + str(n))
		check(app.fleet.wings.size() == 2 and app.fleet.wings.all(func(v): return v.visible), "two escorts")
		var phase: int = ((app.gait >> 7) & 1) * 32 + (app.gait & 31)
		for k in 3:
			var expect: Array = frame.actors[k]
			var d := Vector2.ZERO
			if k > 0:
				var coords: Array = c.Four.Paths.direct.arrival.wings[k - 1]
				d = Vector2(coords[0], coords[1])
			check(
				(
					d + Vector2(128, 111) == Vector2(expect[1], expect[2])
					and int(expect[3]) == 0
					and int(expect[4]) == 3
				),
				"ship pose " + str(k)
			)
			var sprite: Sprite2D = app.fleet.player if k == 0 else app.fleet.wings[k - 1]
			var frames: Array = app.fleet.frames if k == 0 else app.fleet.escort_images[k - 1]
			check(
				sprite.visible and sprite.texture == frames[2 + (int(expect[6]) >> 7)],
				"ship frame " + str(k) + " " + str(phase)
			)
		lengths0[scroll] += 1
		samples.append([app.pos.x, app.pos.y, phase])
		if scroll == 0 and idx == 26:
			await snap("pre-river")
		if scroll == 1 and idx == 108:
			await snap("pre-arrival")
	check(
		before == int(film0.timeline[4][1]) - int(film0.timeline[0][1]) and lengths0 == [240, 112],
		"fade and slow scroll " + str([before, lengths0])
	)
	check(
		ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == 28 and cell() == Vector2i(8, 8),
		"enter battle at chain"
	)
	var tape := FileAccess.open(OUT + "approach-game.json", FileAccess.WRITE)
	tape.store_string(
		JSON.stringify({"elapsed": before, "samples": samples, "counts": lengths0, "fail": stop})
	)
	tape.close()


func run():
	launch()
	shots = "--shots" in opts
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "game"))
	load_game(5)
	if stop or not FileAccess.file_exists(JP + "rom.json"):
		printerr("需要 play_story.gd -- --to=5 生成的存档和日版赤壁记录。")
		quit(1)
		return
	film = JSON.parse_string(FileAccess.get_file_as_string(JP + "rom.json"))
	lines = film.dialogs.keys().filter(func(k): return k not in ["289", "28a", "28b"])
	lines.sort_custom(func(a, b): return film.dialogs[a].t < film.dialogs[b].t)
	await process_frame
	ready_chibi()
	await enter_fleet()
	for n in 24000:
		if stop or f.s.chapter == 5:
			break
		var cue: String = app.people.cue
		if f.combat:
			if f.fight.fixed in [29, 32] or ui.siege.part == ui.siege.Part.IDLE:
				var track := 1 if f.fight.fixed == 32 else 5
				check(app.bgm.playing and app.bgm.current_track == track, "battle music " + str(f.fight.fixed))
		elif ui.mode in [ui.Mode.TALK, ui.Mode.APPROACH]:
			var track := 5 if cue.begins_with("naval_") else (9 if c.code == "24" else (11 if c.code == "50" else 1))
			check(app.bgm.playing and app.bgm.current_track == track, "chase music " + cue)
		elif ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group in [29, 32]:
			check(app.bgm.playing, "uninterrupted pursuit music")
		if ui.mode == ui.Mode.ENCOUNTER:
			var group: int = ui.wipe.group
			battles.append(group)
			if group == 32:
				treasure = [f.s.xp, f.s.gold]
				check(
					app.people.by_role(2).face == Vector2.RIGHT and cell() == Vector2i(251, 145),
					"Guan turns before interception"
				)
			ui.advance(66 * TICK)
		elif f.combat:
			if f.fight.fixed == 32 and f.current.id != "siege":
				check(f.current.id == "battle_text" and f.fight.sides[1].is_empty(), "no battle commands")
				parley.append(f.fight.actor.get("id", 0))
				if parley.size() in [1, 2, 3, 4, 7]:
					await snap("parley-%02d" % parley.size())
			combat_turn(f.fight.fixed)
		elif ui.mode == ui.Mode.APPROACH:
			if cue in ["trial", "trial_report"]:
				measure_departure()
			if last_ticks == 0:
				starts.append(cue)
			if (
				cue
				in [
					"naval_west",
					"naval_close",
					"naval_escape",
					"naval_land",
					"trial",
					"trial_report",
					"release",
					"road",
					"huarong",
					"hulu",
					"wulin",
					"provisions"
				]
			):
				if int(c.walk_scene.ticks) == 16 or (cue == "naval_close" and int(c.walk_scene.ticks) == 192):
					await snap(cue + "-" + str(lengths.size()) + "-" + str(c.walk_scene.ticks))
			var cao = app.people.by_slot(56)
			var gait: int = cao.gait if cao else -1
			var moving: bool = c.walk_scene.transition.is_empty()
			ui.advance(TICK)
			if cao and moving and app.people.by_slot(56) == cao and cue == app.people.cue:
				var next: int = (gait ^ 128) & 128 if (gait & 31) == 31 else gait + 1
				check(cao.gait == next, "Cao Cao gait " + cue)
			last_ticks += 1
			if ui.mode != ui.Mode.APPROACH:
				lengths.append(last_ticks)
				last_ticks = 0
		elif ui.mode == ui.Mode.TALK:
			if ui.page == 0:
				check(n_dialogue < lines.size(), "extra dialogue")
				if stop:
					break
				var line: String = lines[n_dialogue]
				measure(line)
				await snap(line)
				n_dialogue += 1
			var words: String = ui.pages[ui.page]
			var key_name: String = lines[n_dialogue - 1]
			var expected: Array = Array(c.text_for(key_name).split("\f"))
			check(Array(ui.pages) == expected, "original pagination and scene " + key_name)
			var point := "%s-%d" % [key_name, ui.page]
			var trial := {
				"2ac-1": "关羽：不为表功，特来请罪。",
				"2af-4": "诸葛亮：罪无可赦！来人，推出去斩了！",
				"2b2-5": "刘备：可否看在备的薄面上，容他戴罪立功？",
				"2b3-2": "诸葛亮：关羽的罪，就暂且记下。"
			}
			if point in trial:
				check(words.replace("\n", "") == trial[point], "trial line " + point + " " + words)
				seen_talk.append(words)
				await snap("narrate-" + str(seen_talk.size()))
			check(ui.words.get_line_count() <= 3 and not words.contains("{"), "field page " + words)
			key()
		else:
			check(false, "unhandled scene " + cue)
	var times: Array = film.ticks.map(func(x): return int(x.n))
	# 两段西行连在一次镜头里，村外、村内两段也连续。张辽每格另停 5 帧，报信间隔 32 帧。
	var expect := [
		times[0],
		times[1],
		times[2] + times[3],
		times[4],
		times[5],
		times[6],
		times[7] + times[8],
		times[9],
		times[10],
		times[11],
		times[12],
		times[13],
		times.slice(14, 20).reduce(func(a, b): return a + b, 30),
		times[20],
		times[21],
		times[22],
		times[23] + 32 + times[24],
		times[25]
	]
	# $BFED、$BFE5 六次换景各做一次淡出和淡入，每次 4 × 5 帧。
	for i in [2, 3, 6, 7, 8]:
		expect[i] += 40
	# 华容道换景前后都有对白，转场本身单独计时。
	expect.insert(11, 40)
	check(leave_frames.size() == 4, "three dismissed officers and one messenger")
	for id in leave_frames:
		expect[18 if id == 366 else 15] += leave_frames[id]
	check(lengths == expect, "FC timing plus offscreen steps " + str(lengths))
	check(
		(
			battles == [28, 29, 30, 31, 32]
			and parley == [2, 172, 172, 135, 175, 135, 2, 2, 2, 2, 135, 135, 135, 2, 2, 135, 135, 135]
		),
		"five battle screens"
	)
	check(treasure == [f.s.xp, f.s.gold], "zero parley rewards")
	check(n_dialogue == lines.size() and seen_talk.size() == 4, "all dialogue stages")
	check(
		c.code == "50" and f.s.chapter == 5 and not busy() and app.party_member_visible(0), "trial finished"
	)
	check(c.chibi_fleet.boats.all(func(ship): return not ship.visible), "no boats after chase")
	await snap("after")
	var log_file := FileAccess.open(OUT + "game.json", FileAccess.WRITE)
	log_file.store_string(
		JSON.stringify(
			{"match": compared, "durations": lengths, "scenes": starts, "speakers": parley, "fail": stop}
		)
	)
	log_file.close()
	print(
		"CHIBI ",
		checks,
		" checks ",
		n_dialogue,
		" FC comparisons, ",
		shot_count,
		" captures ",
		"FAIL" if stop else "PASS"
	)
	quit(int(stop))
