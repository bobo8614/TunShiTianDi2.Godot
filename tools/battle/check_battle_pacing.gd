extends SceneTree
## 复用原卡的命令和随机数，检查正常战速的真实播放队列与各阶段耗时。
const Probe = preload("res://tools/battle/check_combat_probes.gd")
const Army = preload("res://game/state/army.gd")

var ui
var battle
var sfx
var errors := 0
var checks := 0
var actions := 0
var swings := 0
var clips := 0
var effect_ticks := 0
var sounds := 0
var reports := 0


func _initialize():
	call_deferred("run")


func check(ok: bool, label: String):
	checks += 1
	if not ok:
		errors += 1
		if errors <= 12:
			printerr("FAIL ", label)


func check_printing(label: String, seen: PackedInt32Array, duration: float):
	# 从实际播放轨迹找换页帧，独立核验字速。包含缩短的出列、挥击和收手。
	var play = battle.playback
	for i in play.pages.size():
		var page: Array = play.pages[i]
		var start := seen.bsearch(page[0])
		var end := seen.bsearch(play.pages[i + 1][0]) if i + 1 < play.pages.size() else seen.size() - 1
		if end <= start or page.size() < 4:
			continue
		reports += 1
		var rate := duration / (seen.size() - 1)
		var text: String = page[1]
		var added := text.substr(page[3]).replace("　", "").replace("\n", "")
		for frame in range(start, end):
			ui.timer = duration - frame * rate
			var count: int = ui.report_letters(i)
			if page[2] in [0x27, 0x28, 0x2c, 0x37, 0x38] or (end - frame) * rate <= 1. / 30. + .000001:
				check(count == -1, label + " settlement or end of short report")
				continue
			var visible := text if count < 0 else text.left(count)
			var typed := visible.substr(page[3]).replace("　", "").replace("\n", "").length()
			var expected := mini(added.length(), floori((frame - start) * rate * 30. + .000001))
			check(typed == expected and visible.begins_with(text.left(page[3])), label + " report letters")


func other_speeds(label: String):
	var ticks: int = battle.playback.ticks
	for row in [
		[true, false, false, .23],
		[false, true, false, .18],
		[true, true, false, .0575],
		[false, false, true, .18]
	]:
		ui.fast = row[0]
		ui.rush = row[1]
		ui.stopping_rush = row[2]
		var seconds: float = ticks / 60. * row[3]
		check(is_equal_approx(ui.playback_duration(), seconds), label + " speed by mode")
		if not ui.on_front_line or battle.playback.swings.is_empty():
			ui.timer = seconds * .5
			check(ui.playback_tick() == ticks / 2, label + " linear midpoint")
			check_printing(label + " linear", PackedInt32Array(range(ticks + 1)), seconds)
			continue
		var seen := PackedInt32Array()
		for frame in ticks + 1:
			ui.timer = seconds * (1. - float(frame) / ticks)
			var tick: int = ui.playback_tick()
			check(seen.is_empty() or seen[-1] <= tick, label + " forward rush playback")
			seen.append(tick)
		check(seen[0] == 0 and seen[-1] == ticks, label + " complete rush playback")
		check_printing(label + " rush", seen, seconds)
		for j in battle.playback.swings.size():
			var swing: Array = battle.playback.swings[j]
			var impact := seen.bsearch(swing[1])
			if swing[3]:
				check(impact - seen.bsearch(swing[0]) > swing[3], label + " longer rush swing")
			if battle.strikes[j].x != 0x3d:
				check(seen.bsearch(swing[1] + 14) - impact > 14, label + " longer rush impact")
	ui.fast = false
	ui.rush = false
	ui.stopping_rush = false
	battle.jp_orders = true
	check(is_equal_approx(ui.playback_duration(), ticks / 60.), label + " original clock")
	battle.jp_orders = false


func inspect_action(label: String, voice: int):
	var p = battle.playback
	var duration: float = ui.timer
	var frames := roundi(duration * 60.)
	var seen := PackedInt32Array()
	var cue := 0
	for frame in frames + 1:
		if frame > 0:
			ui._advance_action(1. / 60.)
		var tick: int = ui.playback_tick()
		if frame > 0:
			var advance: int = tick - seen[-1]
			check(
				advance > 0 and (advance <= 2 or not p.swings.is_empty() or battle.effect_id() == 0),
				label + " monotonic, spell clips at original speed"
			)
		seen.append(tick)
		while cue < p.sounds.size() and p.sounds[cue][0] <= tick:
			var id: int = p.sounds[cue][1]
			check(sfx.players[voice].stream == sfx.clip(id), label + " sound " + str(id))
			voice = (voice + 1) % sfx.VOICES
			cue += 1
		check(voice == sfx._turn, label + " no extra sound")
	check(seen[0] == 0 and seen[-1] == p.ticks and cue == p.sounds.size(), label + " complete")
	check_printing(label, seen, duration)
	sounds += cue
	actions += 1
	if p.effect_begin >= 0:
		var first: int = seen.bsearch(p.effect_begin)
		for tick in range(p.effect_begin, p.effect_end + 1):
			check(seen[first + tick - p.effect_begin] == tick, label + " effect " + str(tick))
		clips += 1
		effect_ticks += p.effect_end - p.effect_begin
	for index in p.swings.size():
		var hit: Array = p.swings[index]
		var swing := seen.bsearch(hit[0])
		var impact := seen.bsearch(hit[1])
		check(seen[swing] == hit[0] and seen[impact] == hit[1], label + " exact swing and impact")
		check(impact - swing == {2: 2, 20: 15, 30: 23}[hit[1] - hit[0]], label + " swing")
		if battle.strikes[index].x != 0x3d:
			var change := seen.bsearch(hit[2])
			check(change - impact == 22 and seen[change] == hit[2], label + " impact to loss")
			for pose in 3:
				var age: int = seen[seen.bsearch(hit[1] + 5 * pose)] - hit[1]
				check((age + 1) / 5 == pose, label + " hit pose " + str(pose))
			for recoil in 8:
				check(seen[change - 9 + recoil] == hit[1] + 17 + recoil, label + " recoil")
			check(seen.bsearch(hit[2] + 20) - change == 20, label + " damage number")
			for i in 20:
				check(seen[change + i] == hit[2] + i, label + " full damage display")
		swings += 1
	if p.saved_ticks:
		if p.item_out >= 0:
			var step := seen.bsearch(p.item_out)
			check(seen.bsearch(p.item_out + 8) - step == 6, label + " advance")
			check(
				p.item_stride(seen[step + 4]) < .5 and p.item_stride(seen[step + 5]) == .5,
				label + " step lands on screen"
			)
		if p.item_back >= 0:
			var back := seen.bsearch(p.item_back)
			check(seen.bsearch(p.item_back + 8) - back == 6, label + " return")
			check(
				p.item_stride(seen[back + 4]) > 0. and p.item_stride(seen[back + 5]) == 0.,
				label + " return lands on screen"
			)
		if p.change_at >= 0 and p.item_back > p.change_at and p.swings.is_empty():
			check(
				seen.bsearch(p.item_back) - seen.bsearch(p.change_at) == p.item_back - p.change_at,
				label + " result hold"
			)
	if label == "blow-armed":
		check(
			seen.bsearch(p.swings[0][0]) == 18 and seen.bsearch(p.swings[0][1]) == 33,
			label + " attack timing"
		)
	if label == "skill5":
		check(
			seen.bsearch(p.effect_begin) == 107 and p.effect_end - p.effect_begin == 79,
			label + " earlier cast with complete fire"
		)
	if label in ["blow-armed", "blow-bow", "blow-foecrit", "skill5", "skill10", "skill16", "skill52"]:
		print(
			label,
			" ",
			p.ticks,
			" -> ",
			frames,
			" sounds ",
			p.sounds.map(func(pair): return seen.bsearch(pair[0])),
			" effect ",
			p.effect_end - p.effect_begin
		)
	# 不同刷新率下经过相同时长，命中、动画与战报仍在同一个原卡帧。
	for fps in [30, 120]:
		ui.timer = duration
		for i in ceili(duration * fps - .00001):
			# 30 Hz 的最后一步可能跨到下一次行动，只取本动作所占的部分。
			ui.timer = maxf(0., ui.timer - 1. / fps)
			check(ui.playback_tick() == seen[mini(frames, (i + 1) * 60 / fps)], label + " fps")
	other_speeds(label)


# 我方不能重复布同一阵。先验证这道保护，再把同一份原卡指令交给敌军，
# 按原来的人数与随机输入逐帧检查静寂阵现身、再布阵或人数不足的演出。
func check_recast(v: Dictionary) -> void:
	var before: Dictionary = battle.buffs[0].duplicate(true)
	var voice: int = sfx._turn
	check(ui.play_action(), v.name + " player command handled")
	check(battle.buffs[0] == before and ui.army.state.spent == v.spent, v.name + " no renewal or cost")
	check(battle.inputs == v.rng and battle.errors.is_empty(), v.name + " no player rolls")
	check(battle.playback.ticks == 0 and voice == sfx._turn, v.name + " no duplicate clip")
	var enemy := v.duplicate(true)
	enemy.caster += 5
	enemy.target += 5
	enemy.forms.reverse()
	enemy.until.reverse()
	enemy.hp = v.hp.slice(5) + v.hp.slice(0, 5)
	Probe.prepare_command(enemy, battle, ui.army)


func run():
	var host = load("res://game/main.tscn").instantiate()
	host.get_node("Music").settings_path = ""
	root.add_child(host)
	host.set_process(false)
	host.set_process_input(false)
	host.front.xuzhou()
	host.front.change(host.front.Mode.FIELD)
	ui = host.front.field
	sfx = host.sfx
	ui.army = Probe.ProbeArmy.new()
	ui.army.setup()
	ui.fight = Probe.ProbeBattle.new()
	battle = ui.fight
	battle.jp_orders = false
	ui.begin_combat(58)
	ui.pages.clear()
	ui.go("play", "", [], Callable())
	var data = Army.integers(
		JSON.parse_string(FileAccess.get_file_as_string("res://tools/fixtures/combat-scenes.json"))
	)
	for v in data.cases:
		Probe.prepare_command(v, battle, ui.army)
		var recast: bool = v.kind == "form" and v.caster < 5 and Army.same_formation(v.spell, v.forms[0])
		if recast:
			check_recast(v)
		for i in 7:
			if i and battle.queue.is_empty():
				break
			var voice: int = sfx._turn
			if not ui.play_action():
				check(v.kind == "expire" and v.pages.is_empty(), v.name + " silent expiry")
				break
			inspect_action(v.name, voice)
		check(battle.inputs.is_empty() and battle.errors.is_empty(), v.name + " random inputs")
		if recast:
			check(battle.buffs[1].form == v.expected_forms[0] and battle.playback.ticks > 0, v.name + " enemy recast")
		var actors: Array = battle.sides[1] + battle.sides[0] if recast else battle.sides[0] + battle.sides[1]
		check(actors.map(func(u): return u.hp) == v.expected_hp, v.name + " hp")
	check(swings > 0 and clips > 0 and sounds > 0 and reports > 0, "missing battle samples")
	print(
		"BATTLE PACING cases=",
		data.cases.size(),
		" actions=",
		actions,
		" strikes=",
		swings,
		" clips=",
		clips,
		" effect_ticks=",
		effect_ticks,
		" sounds=",
		sounds,
		" reports=",
		reports,
		" checks=",
		checks,
		" failures=",
		errors
	)
	host.queue_free()
	await process_frame
	quit(int(errors > 0))
