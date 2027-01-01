extends SceneTree
## 每个用例都从真实城门内走进客栈，逐帧采集实际播放命令，与日版音效记录比对。
const OUT := "res://build/fc2-run/services/inn/"
const CASES := [
	["normal", "02", 2, 1500, 25, 24],
	["one", "02", 1, 5, 25, 24],
	["short", "02", 2, 9, 25, 24],
	["cancel", "02", 2, 10, 25, 24],
	["chengdu", "4E", 7, 1500, 11, 37, "chengdu_rest"],
	["hanzhong", "4C", 2, 1500, 19, 20, "hanzhong_returned"],
	["tianshui", "8E", 2, 1500, 13, 22, "tianshui_entered"],
	["luoyang", "8C", 2, 1500, 27, 35, "luoyang_rest"],
	["fire", "1B", 2, 1500, 5, 4]
]
const CAPTURE := {
	"normal":
	{-20: "01_quote", 53: "02_night", 66: "03_dim", 125: "04_sleep", 223: "05_sunrise", 351: "06_awake"},
	"cancel": {148: "07_cancel"},
	"short": {148: "08_short"},
	"fire": {152: "09_fire", 302: "10_warning", 445: "10b_warning", 578: "11_fight"}
}

# 先锋卡通版报价比旧文案短六字，早安短一字，逐字时间仍为两帧。
const EXPECT := {-153: 1, -151: 2, -149: 3}
# 日版馆驿实测的调色板。193 和 401 帧正在刷新字窗，保持上一组颜色。
const FIRE_PHASES := {
	138: 0, 144: 0, 145: 1, 160: 1, 161: 2, 176: 2, 177: 0, 193: 0, 209: 1,
	385: 1, 401: 1, 417: 2, 433: 0, 449: 1, 465: 2, 481: 0,
}
var checks := 0
var failures := 0
var shots := false
var app
var ui
var field
var army
var c
var data := {}
var dt := 1. / 60.


func _initialize():
	call_deferred("run")


func check(value: bool, label: String):
	checks += 1
	if value:
		return
	failures += 1
	if failures < 15:
		printerr("FAIL ", label)


func check_fire_strip(sprite: Sprite2D, source: Image):
	# $E5D0 的整条火焰在三次换色中保持同一轮廓，不能把原图纵切成三段。
	check(sprite.get_rect().size == Vector2(256, 24), "full fire strip for each palette")
	var atlas := sprite.texture.get_image()
	var complete := atlas != null and atlas.get_size() == Vector2i(256, 72)
	check(complete, "three full fire palettes")
	if not complete:
		return
	var red := Color("c9230b")
	var orange := Color("ff6714")
	var yellow := Color("ffdf66")
	var colors := {
		Color.RED: [red, orange, yellow],
		Color.GREEN: [orange, yellow, red],
		Color.BLUE: [yellow, red, orange],
	}
	for y in 24:
		for x in 256:
			var mask := source.get_pixel(x, y)
			for phase in 3:
				var pixel := atlas.get_pixel(x, y + 24 * phase)
				var expected: Color = colors[mask][phase] if mask.a else Color(0, 0, 0, 0)
				if pixel != expected:
					check(false, "fire palette at " + str([x, y, phase, pixel, expected]))
					return


func key(code: Key):
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	app._input(e)


func setup(row: Array):
	var city: String = row[1]
	var fire := city == "1B"
	army.reset()
	var s: Dictionary = army.state
	s.chapter = 2 if fire else (1 if city == "02" else 6)
	if fire:
		s.flags = {"chapter_two": c.Two.Step.XINGYANG, "chapter_two_view": "guan", "hu_invited": true}
	if s.chapter == 6:
		s.flags = {"chapter_six": c.Six.Step.HANZHONG, "done_83": true}
		if city == "4C":
			s.flags.merge({"cao_done": true, "done_90": true})
		if city == "8E":
			s.flags.chapter_six = c.Six.Step.JIETING
		if city == "8C":
			s.flags.chapter_six = c.Six.Step.EPILOG
	s.order = [2, 250] if fire else [1, 2, 3, 7, 8, 9, 11].slice(0, row[2])
	for id in s.order:
		s.members[str(id)] = {"hp": 1, "bag": []}
	s.gold = row[3]
	s.spent = 5
	s.tp = 20
	field.update_walk()
	app.open_map(app.by_code[city])
	app.place_test(row[4], row[5] + 1)
	app.walk(Vector2.UP, app.step_seconds(), 1)
	check(c.code == ("1F" if fire else "S41-6"), "walk through door " + city + " got " + c.code)
	if fire:
		app.place_test(12, 5)
	else:
		for i in 5:
			app.route_step(Vector2.UP, "S41-6")
	check(app.people.town == city.hex_to_int(), "inn town " + city)
	check(not ui.busy(), "ready for keeper " + city)


func session(row: Array):
	setup(row)
	if failures:
		return
	var label: String = row[0]
	var fire := label == "fire"
	var cancel := label == "cancel"
	var heals := label not in ["fire", "short", "cancel"]
	var history: Array = app.history.duplicate(true)
	var start: Vector2 = app.pos
	var s: Dictionary = army.state
	var inn = field.inn
	ui.box.present("晚安", "", null)
	var ordinary: Rect2 = ui.box.text_rect()
	var trace := {"audio": [], "ask": 0, "morning": 0, "ambush": 0, "gold": 0, "fade": [], "ink": []}
	var fx = app.sfx
	var battle_sfx := []
	var voice: int = fx._turn
	var track: int = app.bgm.current_track
	var shade := 0.
	var ink := -1
	var timing: Dictionary = CAPTURE.get(label, {})
	key(KEY_Z)
	check(inn.active and not inn.ready, "normal printer " + label)
	key(KEY_X)
	check(inn.line == inn.OFFER and not inn.ready, "B leaves quote printing " + label)
	var price: int = army.db.town[app.people.town].inn * row[2]
	check(price == inn.price, "quotation " + label)
	for t in range(-180, 581 if fire else 410):
		if t == 0:
			key(KEY_X if cancel else KEY_Z)
		if (fire and t in [352, 480]) or (not fire and t == 368):
			key(KEY_Z)
		if t in [45, 77, 149, 218] and (heals or fire):
			key(KEY_DOWN)
			if t < 120:
				key(KEY_X)
		ui.advance(dt)
		while voice != fx._turn:
			var bank = fx.enhanced if fx.stereo else fx.original
			var n: int = bank.find(fx.players[voice].stream) + fx.FIRST
			if fire and field.combat:
				# 截图会触发战场首帧绘制。单独核对火声和鼓声，避免混入馆驿的指令记录。
				battle_sfx.append(n)
			else:
				check(n in [0x29, 0x2c], "unexpected SFX " + str([t, n, label]))
				trace.audio.append([t, n])
			voice = (voice + 1) % fx.VOICES
		if track != app.bgm.current_track:
			track = app.bgm.current_track
			trace.audio.append([t, track])
		if inn.ready and inn.line == inn.OFFER and not trace.ask:
			trace.ask = t
			var choices: Rect2 = ui.box.choice_bounds()
			check(
				ui.box.text_rect() == ordinary and choices.position.x > ordinary.end.x,
				"offer keeps ordinary panel and clear choices"
			)
			check(
				(
					is_equal_approx(choices.position.y, ordinary.position.y)
					and is_equal_approx(choices.end.y, ordinary.end.y)
				),
				"inn choice matches the dialogue height"
			)
			check(field.current.rows == ["是", "否"] and not ui.box.arrow.visible, "offer menu")
			check(ui.words.text == "欢迎\n住一晚要%d金\n住宿吗" % price, "offer content")
		if inn.ready and inn.line == inn.MORNING and not trace.morning:
			trace.morning = t
			check(ui.words.text == "早上好\n今天还请继续努力", "morning")
		if ui.box.visible and ink != ui.words.visible_characters:
			ink = ui.words.visible_characters
			trace.ink.append([t, ink])
		if inn.active and inn._closing < 0 and ui.box.visible and inn.frame - inn._origin >= inn._start:
			var letters: int = ui.words.text.replace("\n", "").length()
			var printed: int = ui.words.text.left(ui.words.visible_characters).replace("\n", "").length()
			var frames: int = inn.frame - inn._origin - inn._start + 1
			check(printed == mini(letters, frames / 2), "two-frame inn text " + str([label, t, printed]))
		var opacity: float = field.curtain.color.a if field.curtain.visible else 0.
		if opacity != shade:
			shade = opacity
			trace.fade.append(t)
		if fire and t == 138:
			check_fire_strip(inn._fire, preload("res://assets/battle/burning.png").get_image())
		if fire and FIRE_PHASES.has(t):
			check(inn._fire.frame == FIRE_PHASES[t], "fire palette timing " + str(t))
		if fire and t == 340:
			check(inn.ready and ui.words.text == inn.FIRE_TEXT[0], "fire first page")
		if fire and t == 445:
			check(inn.ready and ui.words.text == inn.FIRE_TEXT[1], "fire second page")
		if fire and t in [340, 445]:
			check(
				ui.box.visible and ui.box.text_rect() == ordinary, "fire warning keeps ordinary bottom panel"
			)
			check(
				(
					inn._fire.visible
					and inn._fire.position == Vector2(640, 636)
					and inn._fire.get_index() < ui.box.get_index()
				),
				"original fire behind warning"
			)
		if t == 50 and (heals or fire):
			check(ui.words.text == "晚安", "good night")
		if t == 120 and not heals and not fire:
			check(ui.words.text == ("欢迎再来" if cancel else "钱不够……不能住"), "decline")
		if fire and c.code == "00" and not trace.ambush:
			trace.ambush = t
		if (not fire or t < 98) and app.pos != start:
			check(false, "movement " + label + " " + str(t))
		if t >= 76 and t < (220 if heals else 138) and (fire or heals):
			check(shade == 1., "blackout " + str(t))
		if t in [25, 26, 217, 218, 235, 341]:
			var paid: bool = (heals or fire) and t >= 26
			check(s.gold == row[3] - (price if paid else 0), "fee " + str([label, t, s.gold]))
			check(s.spent == (0 if heals and t >= 218 else 5), "TP " + str([label, t]))
			if not fire or t < 98:
				for id in s.order:
					check(
						army.member(id).hp == (army.maximum(id) if heals and t >= 218 else 1),
						"heal " + str([id, t])
					)
		if row.size() > 6 and t in [265, 266]:
			check(
				bool(s.flags.get(row[6], false)) == (t >= 266), "story flag " + str([label, t, trace.morning])
			)
		if shots and timing.has(t):
			for j in 3:
				await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(OUT + timing[t] + ".png") == OK, "capture")
	trace.gold = s.gold
	data[label] = trace
	check(EXPECT.get(trace.ask) == str(price).length(), "prompt " + str([label, trace.ask]))
	if fire:
		check(battle_sfx == ([fx.FIRE, fx.DRUM] if shots else []), "battle ignition " + str(battle_sfx))
		check(
			(
				trace.ambush == 98
				and c.code == "00"
				and Vector2i(app.pos / 16) == Vector2i(279, 108)
				and app.history.is_empty()
			),
			"fire position"
		)
		check(
			field.combat and field.fight.fixed == 12 and field.fight.field_fire and not inn.active,
			"fire battle"
		)
	else:
		check(
			not inn.active and not ui.busy() and app.history == history and not app.people.speaker,
			"returned " + label
		)
		if heals:
			check(trace.fade == range(61, 77) + range(220, 236), "continuous inn fade timing")
			check(trace.morning == 266, "printed " + label + " at " + str(trace.morning))
	print(
		label,
		" offer=",
		trace.ask,
		" morning=",
		trace.morning,
		" gold=",
		trace.gold,
		" commands=",
		trace.audio.size()
	)


func run():
	check(preload("res://game/ui/inn.gd").FIRE_TEXT == ["馆驿周围起火", "四周变成火海"], "两页火警")
	shots = "--shots" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.front.field.records.folder = "user://qa_inn"
	app.set_process(false)
	ui = app.front
	field = ui.field
	army = field.army
	c = ui.campaign
	field.fast_text = false
	field.encounters = false
	key(KEY_ENTER)
	key(KEY_ENTER)
	preload("res://tools/support/dialogue_steps.gd").opening(ui, true)
	ui.xuzhou()
	for row in CASES:
		await session(row)
		if failures:
			break
	FileAccess.open(OUT + "game.json", FileAccess.WRITE).store_string(JSON.stringify(data))
	print("INN ", checks, " checks, ", failures, " failures")
	quit(int(failures != 0))
