extends "res://game/wu/wu_stages.gd".Part
## 柴桑东村复用 26 号村落。军令由斥候带走，线索跟随这份东征记录，不占主线背包。
const Stage = preload("res://game/wu/wu_stages.gd")
const Paths = preload("res://game/world/story_exit.gd")
const WELL := Vector2i(29, 5)
const CARTER := 156
const ZHOU := 157
const SCOUT := 158
var script_data: Dictionary:
	get:
		return cast.village
var returning: bool:
	get:
		return Stage.convoy(progress) or progress.has("06")
var intercepted: bool:
	get:
		return progress.has("ST") and not returning


func populate():
	host.people.clear_residents()
	for p in script_data.points:
		if p.actor == ZHOU and (returning or intercepted):
			continue
		if p.actor == SCOUT and Stage.warned(progress):
			continue
		if p.actor == ZHOU and progress.has("oath"):
			wu.town.person(ZHOU, meeting(), p.who).face = Vector2.LEFT
		else:
			var costume := "fang_bound" if p.actor == ZHOU else ""
			wu.town.person(p.actor, Vector2i(p.xy[0], p.xy[1]), p.who, costume)
	if intercepted:
		var guard: Dictionary = wu.chapter("JS").points.front()
		wu.town.person(guard.actor, meeting(), guard.who).face = Vector2.RIGHT


func meeting() -> Vector2i:
	return Vector2i(17, 7) if intercepted else Vector2i(40, 7)


func cut_hair():
	var actor = host.people.by_slot(ZHOU)
	if actor:
		actor.sheet = cast.sheet("fang")
		host.refresh()


func hint() -> String:
	if returning:
		return "西出村口　·　回柴桑"
	if intercepted:
		return "村西口　·　救粮车"
	var next := "村东见周鲂" if progress.has("oath") else "井旁见周鲂"
	match progress.intel:
		Stage.Intel.TIP:
			return next + "　·　可查井沿"
		Stage.Intel.ORDER:
			return next + "　·　可送军令"
	return next + ("　·　空车诱敌" if progress.has("oath") and Stage.warned(progress) else "")


func _move(slot: int):
	# 只让斥候出村。周鲂从井边走到青瓦屋前，走到以后仍能交谈。
	var walk = ui.campaign.walk_scene
	host.people.finish()
	walk.start()
	if slot == ZHOU:
		var actor = host.people.by_slot(slot)
		if actor:
			var steps := Paths.to_cell(host, actor, meeting())
			if not steps.is_empty():
				actor.home = wu.center(meeting())
				walk.add_person(actor, steps)
	else:
		walk.passage(host, [[slot, Vector2i(47, 7), "R"]])
	if walk.paths.is_empty():
		walk.active = false
		populate()
	else:
		wu.walking = true
		ui.change(ui.Mode.APPROACH)
	host.refresh()


func talk(id: int) -> bool:
	if id == ZHOU and progress.has("oath"):
		wu.speak(wu.chapter("ST").intro, func(): wu.challenge("ST"))
		return true
	if intercepted and id == wu.chapter("JS").intro_actor:
		wu.speak(wu.chapter("JS").intro, func(): wu.challenge("JS"))
		return true
	for p in script_data.points:
		if p.actor != id:
			continue
		if returning and not Stage.convoy(progress):
			var lines := {
				156: "兵撤了。今早才有车敢过夹石。",
				158: "两军都收了旗。小路上能听见鸟叫了。",
				159: "粥棚开了，村里各家都凑了些米。",
				161: "我去山上看过，夹石道的路障已经拆了。"
			}
			wu.speak([[p.who, lines[id]]])
		elif returning:
			wu.speak([[p.who, p.home]])
		elif intercepted:
			wu.speak([[p.who, p.urgent]])
		elif id == ZHOU:
			wu.speak(script_data.oath + [script_data.depart[progress.intel]], _swear)
		elif id == CARTER:
			_carter(p)
		elif id == SCOUT:
			_scout(p)
		elif id == 159 and progress.has("oath"):
			wu.quote("村妇｜周太守往村东青瓦屋去了。屋后藏着好些人呢！")
		else:
			wu.speak([[p.who, p.again if wu.town.visited.has(id) else p.line]])
		wu.town.visited[id] = true
		return true
	return false


func _swear():
	progress.oath = true
	cut_hair()
	_move(ZHOU)
	wu.town.visited.erase(ZHOU)


func _carter(p: Dictionary):
	match progress.intel:
		Stage.Intel.NONE:
			wu.speak(script_data.tip, func(): progress.intel = Stage.Intel.TIP)
		Stage.Intel.TIP:
			wu.speak([[p.who, p.again]])
		Stage.Intel.ORDER:
			wu.quote("老车夫｜把木牍送给村东头那位军爷，别叫车队进了死胡同！")
		Stage.Intel.SENT:
			wu.quote("老车夫｜方才一个年轻军爷从这儿跑过去，一转眼就翻过了山梁。")


# 车夫只提供方向。先查井沿或先听提示都能拿到同一份军令。
func investigate() -> bool:
	if returning or intercepted or Vector2i((host.pos + host.facing[0] * 16.) / 16.) != WELL:
		return false
	match progress.intel:
		Stage.Intel.NONE, Stage.Intel.TIP:
			wu.speak(script_data.find, func(): progress.intel = Stage.Intel.ORDER)
		_:
			wu.quote("旁白｜石片下已经空了。")
	return true


func _scout(p: Dictionary):
	if progress.intel != Stage.Intel.ORDER:
		wu.speak([[p.who, p.again if wu.town.visited.has(SCOUT) else p.line]])
		return
	wu.speak(
		script_data.scout,
		func(): wu.ask("交出「夹石军令」？", _dispatch, func(): wu.quote("斥候｜小人就在这儿。趁车队还没停下，随时能走。"))
	)


func _dispatch():
	wu.speak(
		script_data.sent,
		func():
			progress.intel = Stage.Intel.SENT
			_move(SCOUT)
	)
