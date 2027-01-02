extends RefCounted
## 灭魏后的江东故事。队伍、钱粮、地图栈、随机数和存读档完全沿用主游戏。
const Peace = preload("res://game/wu/wu_peace.gd")
const Stage = preload("res://game/wu/wu_stages.gd")
const Cast = preload("res://game/wu/wu_cast.gd")
const Army = preload("res://game/state/army.gd")
const Battle = preload("res://game/battle/battle.gd")
const SCENERY := {
	"01": 5, "02": 5, "04": 8, "ST": 0, "JS": 0, "06": 5, "07A": 0, "07B": 3, "CC": 5, "WL": 3
}
const FRIENDS := {"刘备": 1, "诸葛亮": 8, "关羽": 2, "张飞": 3, "赵云": 11, "姜维": 18}
var ui
var host
var field
var cast := Cast.new()
var enlist := preload("res://game/wu/enlistment.gd").new()
var shiting := preload("res://game/wu/wu_shiting.gd").new()
var voyage := preload("res://game/wu/wu_voyage.gd").new()
var quests := preload("res://game/wu/wu_quests.gd").new()
var inquest := preload("res://game/wu/wu_inquest.gd").new()
var residents := preload("res://game/wu/wu_residents.gd").new()
var town := preload("res://game/wu/wu_town.gd").new()
var progress: Dictionary:
	get:
		return field.s.flags.get("wu", {})
var unlocked: bool:
	get:
		return field != null and Stage.complete(field.s) and ui.mode != ui.Mode.ENDING
var active: bool:
	get:
		return field != null and field.s.get("flags", {}).has("wu")
# 复用原有复命标记，旧通关记录也能直接重游。
var roaming: bool:
	get:
		return active and progress.has("06") and progress.has("reported")
var between: bool:
	get:
		return active and progress.has("07A") and not progress.has("07B")
var wave := ""
# 只在本次接战中生效。旧档的借风、问潮标记不再影响先手。
var drum_raid := false
var chasing_lu := false
var walking := false
var _speakers := []
var _after := Callable()
var speaking: bool:
	get:
		return not _speakers.is_empty()


func setup(front):
	ui = front
	host = ui.host
	field = ui.field
	for part in [shiting, town, voyage, residents, quests, inquest, enlist]:
		part.ui = front


func reset_visit():
	enlist.waiting.clear()
	wave = ""
	drum_raid = false
	chasing_lu = false
	walking = false
	_speakers.clear()
	_after = Callable()
	town.visited.clear()
	if town.rain:
		town.rain.hide()
	voyage.reset()


func from_slot():
	# 旧的通关记录第一次在洛阳接诏。已出发、暂缓或在别处存下的记录均原地继续。
	if active or not Stage.complete(field.s) or field.s.flags.has("deferred_wu"):
		return
	if ui.campaign.code == "9A":
		_invitation()


func _invitation():
	cast.prepare()
	speak(
		cast.opening,
		func():
			ask(
				"领兵东征？",
				_depart,
				func():
					field.s.flags.deferred_wu = true
					quote("刘备｜先整军马也好。\n待卿准备妥当，再来见朕，\n或向殿东传令兵领诏。")
			)
	)


func _depart():
	field.s.flags.erase("deferred_wu")
	field.s.flags.wu = Stage.START.duplicate(true)
	var released: int = ui.campaign.roster.release_letter_officers()
	ui.campaign.roster.sync_story()
	field.update_walk()
	field.s.flags.recovery = 4
	host.bgm.finale = false
	host.bgm.late_chapter = true
	host.bgm.return_to_map()
	residents.populate(ui.campaign.code)
	town.populate(ui.campaign.code)
	host.refresh()
	var orders := [
		["刘备", "云长、翼德、关兴都交还了守印。孔明亲自领军，其余诸将，可到编成所调遣。"],
		["诸葛亮", "传令三军，会于孟津！可先定夷陵、南郡，也可由江夏顺流而下，直取柴桑。"]
	]
	if released:
		orders.append(["旁白", "受郑玄书信之邀的将士已辞行，\n随身行装已交还辎重。"])
	orders.append(["军士", "出洛阳往西北，\n过荥阳关便是孟津渡。\n沿途只在渡口停船，莫错过了。"])
	speak(orders)


func talk(slot: int) -> bool:
	var code: String = ui.campaign.code
	if not active:
		if (
			code == "9A"
			and Stage.complete(field.s)
			and (slot == 479 or (slot == 475 and field.s.flags.has("deferred_wu")))
		):
			_invitation()
			return true
		return false
	if roaming:
		var line := Peace.visit(self, code, slot)
		if line:
			quote(line)
			return true
	if code == "9A" and slot in [476, 477, 478]:
		_palace_guard(slot)
		return true
	if code == "9A" and slot == 475:
		if progress.has("06"):
			ask("向陛下复命？", report_home, func(): quote("刘备｜沿江的事还没办完，\n就再去看看吧。"))
		elif progress.has("05"):
			quote("刘备｜柴桑城门已开，\n朕在此等吴侯的回书。切记，\n降卒愿归者，毋得留难。")
		elif progress.has("03"):
			quote("刘备｜江夏既通，顺流便到柴桑。\n子敬是守信之人，\n遇事可同他商量。")
		else:
			quote("刘备｜进兵江东，粮船也须一同东下。\n朕不愿先到柴桑的，尽是刀枪。")
		return true
	if code in ["00", "01"] and slot == town.LU_XUN:
		if ui.campaign.ferry.canal.riding:
			quote("渡卒｜陆逊就在岸边。\n请从夷陵渡上岸，再去找他。")
		else:
			lure()
		return true
	if quests.talk(slot):
		return true
	if code == "26" and shiting.talk(slot):
		return true
	return town.talk(slot)


func _palace_guard(slot: int):
	if progress.has("06"):
		quote({
			476: "关羽｜当年关某过五关，处处受阻。\n今后两岸百姓大可放心来往了。",
			477: "张飞｜大哥，江东的捷报也到了！\n这回总该许俺开坛了吧！",
			478: "关兴｜殿外那些人都是来打听的。他们只问一句，儿子哪天能回家。"
		}[slot])
	elif slot == 476:
		if progress.has("banquet"):
			quote("关羽｜子敬既然许诺，必不食言。")
		elif progress.has("03"):
			quote("关羽｜江夏一开，\n柴桑便失了上游的屏障。")
		else:
			quote("关羽｜关某与子敬有旧。\n若去江夏赴会，算我一个。")
	elif slot == 477:
		quote("张飞｜又要俺守家？\n去编成所把俺叫上，\n俺给你开路！")
	else:
		quote("关兴｜我已打听清楚。\n出城往西北过荥阳关，\n再往北就是孟津渡。")


func report_home():
	progress.reported = true
	var rows: Array = cast.epilogue.duplicate(true)
	var leader: String = field.army.speaker_name()
	rows[0][1] = "诸位，都辛苦了！" if leader in ["", "刘备"] else rows[0][1].replace("{self}", leader)
	var message := [["诸葛亮", "启奏陛下，江东六郡俱已归汉。\n臣奉上图籍、印绶。"]]
	if progress.has("trial"):
		message.append_array([
			["诸葛亮", "孙权已解剑，随臣来洛阳听审。\n船家所说孙策遇刺之事，\n孙权也已当众招认。"],
			["刘备", "交廷尉依法审理。\n此案止于有罪之人，\n不得株连孙氏家眷。"]
		])
	else:
		message.append(["诸葛亮", "孙权已死。临终前，\n他亲口下令撤去江防，\n遣散戍卒。"])
		if progress.has("inquest"):
			message.append(["刘备", "孙策遇刺的旧案，仍交廷尉访查。那位船家肯出面，须护他一家周全。"])
		message.append(["刘备", "朕本想请他到洛阳，\n再叙一叙赤壁之事……\n厚葬吴侯。"])
	if Stage.convoy(progress):
		message.append(["军士", "三百辆粮车，一辆不少。\n柴桑各处都开了粥棚。"])
	if progress.has("07B"):
		message.append(["军士", "柴桑来报，连日透雨，\n百姓已在下田插秧了！"])
	if progress.has("family"):
		message.append(["诸葛亮", "还有一尾鱼，是南郡船家\n送给臣的。臣借花献佛，\n今晚请陛下尝尝。"])
	speak(message + rows, func(): ui.ending.start())


func objective() -> String:
	var code: String = ui.campaign.code
	var local: String = quests.hint(code)
	if local.is_empty():
		local = town.hint(code)
	if roaming:
		return ("故地重游" if local.is_empty() else local) + " · 天下太平"
	if local.is_empty():
		# 暂缓接令的旧档也可能已乘过船，在洛阳接令时仍应指向孟津。
		var at_start: bool = code in ["9A", "8C", "1B"]
		var departed: bool = ui.campaign.ferry.canal.riding or (not at_start and field.s.flags.has("moored"))
		local = Stage.hint(progress, departed)
	return local + (" · 江东已定" if progress.has("06") else " · 东征")


func arrived(code: String):
	# 沿用主线的复归地点。没有打下来的城不得成为战败后的落点。
	var places := {"41": 12, "42": 13, "38": 9, "37": 10, "8C": 4, "9A": 4}
	if code in places:
		field.s.flags.recovery = places[code]


func before_step(cell: Vector2i, direction: Vector2) -> bool:
	if ui.campaign.code not in ["00", "01"]:
		return false
	var gate := guard(cell)
	if gate.is_empty():
		return false
	if host.first_contact(direction):
		challenge_gate(gate)
	return true


func guard(cell: Vector2i) -> String:
	if host.island_view:
		return ""
	if cell == Stage.YILING_BANK and not progress.has("01") and not progress.has("06"):
		return "01"
	if cell == Stage.JIANGXIA_GATE and not progress.has("03") and not progress.has("06"):
		return "03"
	if cell == Stage.CHAISANG_GATE and not progress.has("05"):
		return "05"
	return ""


func investigate() -> bool:
	if quests.investigate():
		return true
	if ui.campaign.code == "26":
		return shiting.investigate()
	if ui.campaign.code not in ["00", "01"]:
		return false
	var direction: Vector2 = host.facing[0]
	var gate := guard(Vector2i(host.pos / 16.) + Vector2i(direction))
	if gate.is_empty():
		return false
	challenge_gate(gate)
	return true


func challenge_gate(key: String):
	if key == "01":
		lure()
		return
	# 军议以两路军情或旧通行印为凭。江夏开城不等于已经查过当年的渡簿。
	if key == "03" and (progress.has("seal") or progress.has("copy") or (progress.has("01") and progress.has("02"))):
		var proof := "夷陵已失，南郡的伏兵也散了。肃听说，汉军入城，未取民间一斗米。"
		if progress.has("copy"):
			proof = "这是当年孙刘两家通粮的关牒。冀州竟还存着一份！"
		elif progress.has("seal"):
			proof = "这印角缺了一点。不错，当年两家互通粮米，用的正是这方印。"
		speak(
			[["鲁肃", proof], ["鲁肃", "若肯单身赴会，\n同肃议定一事，便开江夏。"]],
			func(): ask("单刀赴会，与鲁肃议和？", _banquet, func(): challenge("03"))
		)
		return
	var c := chapter(key)
	speak(c.intro, func(): challenge(key))


func _banquet():
	var rows := [
		["关羽在场 · 关羽", "子敬，请我吃酒，\n却先叫弓手上城，\n莫非怕关某这把刀？"],
		["关羽不在 · 诸葛亮", "子敬，亮独自来了。\n城头那些弓手，可以撤了吧？"],
		["鲁肃", "城中有三千户人家，\n粮只够吃两日。若开了城，\n军粮、民粮，先发哪一份？"],
		["关羽在场 · 关羽", "关某渡江时已吩咐过，\n先卸百姓的米。你看江边！"],
		["关羽不在 · 诸葛亮", "子敬不妨推窗一望。头几船米，\n早已卸在百姓的渡头了。"],
		["鲁肃", "好！开城！这杯酒，肃敬诸位。\n往后在柴桑相见，肃决不拔刀。"]
	]
	progress["03"] = true
	progress.banquet = true
	speak(rows)


func lure():
	var lu = host.people.by_slot(town.LU_XUN)
	if lu:
		lu.face = -host.facing[0]
	var rows: Array = chapter("01").intro.duplicate()
	if progress.has("05"):
		rows = [["陆逊", "柴桑城门虽开，\n夷陵尚在我手。\n丞相可敢入城？"]]
	if town.can_pray():
		rows.append(["诸葛亮", "南街的柴垛浇过油。\n待我用六甲天书求一场雨。"])
		speak(rows, func(): ask("求雨后追击陆逊？", town.flood.bind(true, chase_lu), func(): quote(chapter("01").no)))
		return
	if progress.water != Stage.Water.FLOODED:
		var warning := "水船到了，还得去东南开闸。" if progress.water == Stage.Water.BOATS else "可去南郡借水船，\n在夷陵东南开闸。"
		rows.append(["军士", "南街有油！" + warning])
	speak(rows, func(): ask("追陆逊进夷陵？", chase_lu, func(): quote(chapter("01").no)))


func chase_lu():
	var lu = host.people.by_slot(town.LU_XUN)
	var step := Stage.YILING_BANK - Vector2i(host.pos / 16.)
	var route := "LLLLLLLLDDD" if step == Vector2i.UP else "DDLLLLLLLLD"
	var walk = ui.campaign.walk_scene
	walk.start()
	walk.add_person(lu, route, 0, 2, true)
	walk.party = (
		{Vector2i.RIGHT: "R", Vector2i.UP: "U", Vector2i.DOWN: "D", Vector2i.LEFT: "L"}[step] + route
	)
	walk.delay = 16
	walk.end_tick = walk.delay + walk.party.length() * walk.party_frames
	chasing_lu = true
	host.people.finish()
	ui.change(ui.Mode.APPROACH)
	host.refresh()


func spring_ambush():
	chasing_lu = false
	host.append_world_return("41")
	host.open_map(host.by_code["41"], true)
	host.pos = center(Vector2i(9, 28))
	host.form_up(Vector2.UP, true)
	arrived("41")
	town.deploy_lu()
	engage("01")


# 城内走动与退场共用这段收尾。人物已离场或已在目标格时不留下空的行走事件。
func play_resident_walk(on_empty := Callable()):
	var walk = ui.campaign.walk_scene
	walking = not walk.paths.is_empty()
	walk.active = walking
	if walking:
		ui.change(ui.Mode.APPROACH)
	elif on_empty.is_valid():
		on_empty.call()
	host.refresh()


func finish_walk() -> bool:
	if not walking:
		return false
	walking = false
	town.populate(ui.campaign.code)
	host.refresh()
	return true


static func center(cell: Vector2i) -> Vector2:
	return Vector2(cell) * 16. + Vector2(8, 8)


func quote(pair: String, next := Callable()):
	speak([[pair.get_slice("｜", 0), pair.get_slice("｜", 1)]], next)


func speak(rows: Array, next := Callable()):
	ui.talking = -1
	_speakers.clear()
	_after = next
	var pages := PackedStringArray()
	for page in _dialogue_pages(rows):
		pages.append(page.line.replace("　", "\n"))
		_speakers.append(page.speaker)
	if pages.is_empty():
		after_talk()
		return
	ui.begin_pages(pages)


# 地图和战场共用说话人、关羽在队分支和断行规则。战场由 battle_text 接手翻页。
func _dialogue_pages(rows: Array) -> Array:
	var pages := []
	for index in rows.size():
		var row: Array = rows[index]
		var mark: String = row[0]
		if mark.begins_with("关羽在场") or mark.begins_with("关羽不在"):
			var ids := Army.Deployment.battle_ids(field.s, Cast.GROUP)
			if ("不在" in mark) == (2 in ids):
				continue
		var who: String = mark.split(" · ")[-1]
		var content: String = row[1]
		var enemy: bool = who in cast.names
		var image: Texture2D
		var actor := {}
		if row.size() > 2 and row[2] is int:
			enemy = true
			image = field.army.face(row[2])
			actor = {"side": 1, "id": row[2]}
		elif enemy:
			var person: String = "fang_bound" if mark == "束发 · 周鲂" else cast.names[who]
			image = cast.portrait(person)
			actor = {"side": 1, "wu_id": person}
			if who != cast.officers[cast.names[who]].name:
				content = who + "：" + content
		elif who in FRIENDS:
			image = field.army.face(FRIENDS[who])
			actor = {"side": 0, "id": FRIENDS[who]}
		if not image and who not in ["", "旁白"]:
			content = who + "：" + content
		for body in ui.dialogue_pages(content, true):
			var page := {
				"speaker": [who, image, enemy, mark],
				"actor": actor,
				"index": index,
				"line": body.replace("\n", "　")
			}
			if "通鼓" in mark:
				page.sfx = 0x2f
			pages.append(page)
	return pages


func present_page():
	var who: Array = _speakers[ui.page]
	match who[3]:
		"剑落 · 旁白":
			town.end_confession()
		"断发 · 旁白":
			shiting.cut_hair()
		"伏兵 · 周鲂", "伏兵 · 旁白":
			town.reveal_ambush()
	var cue: int = 0x2f if "通鼓" in who[3] else host.sfx.CONFIRM
	ui.present_dialogue(ui.pages[ui.page], who[0], who[1], who[2], cue)


func after_talk():
	ui.box.right_side = false
	_speakers.clear()
	var next := _after
	_after = Callable()
	if next.is_valid():
		next.call()


func ask(question: String, yes: Callable, no := Callable()):
	ui.field.story_question(
		question,
		func(i):
			var reply := yes if i == 0 else no
			if reply.is_valid():
				reply.call()
	)


func chapter(key: String) -> Dictionary:
	return cast.chapters["07" if key in ["07A", "07B"] else key]


func script(key: String) -> Dictionary:
	var c := chapter(key)
	if key == "ST" and Stage.warned(progress):
		return c.counter
	return c.second if key == "07B" else c


func challenge(key: String):
	var c := script(key)
	ask(c.prompt, func(): engage(key), func(): quote(chapter(key).no))


func engage(key: String, intercept := false):
	wave = key
	drum_raid = key == "04" and intercept
	if key == "02":
		town.reveal_ambush()
	if script(key).has("prelude"):
		speak(script(key).prelude, encounter)
	else:
		encounter()


func encounter():
	ui.encounter(Cast.GROUP)


func is_event(group: int) -> bool:
	return group == Cast.GROUP and not wave.is_empty()


func deploy() -> int:
	var absent := []
	if wave == "05":
		if Stage.convoy(progress):
			absent.append("ci")
		if progress.has("WL"):
			absent.append("gan")
	if wave == "02" and progress.has("CC"):
		absent.append("ding")
	if wave == "06":
		if Stage.convoy(progress):
			absent.append("lu")
		if progress.has("banquet"):
			absent.append("su")
	cast.deploy(field.fight, field.army, wave, absent)
	return ui.battlefield.CITY if field.fight.city_siege else SCENERY[wave]


func opening_lines() -> Array:
	var lines: Array = script(wave).lines
	if wave == "01" and progress.water == Stage.Water.FLOODED:
		lines = chapter(wave).quenched
	if wave == "05" and (Stage.convoy(progress) or progress.has("WL")):
		lines = [["周泰", "援军没到？那就由我们守门！"]]
	if wave == "02" and progress.has("CC"):
		lines = [["吕蒙", "丁奉的马队还没到？\n等不得了，先夺渡口！"]]
	if drum_raid:
		lines = [["韩当", "鼓船被截，火船还没解缆！"], ["黄盖", "来不及了，快回船迎敌！"]]
	if wave == "06" and (progress.has("banquet") or Stage.convoy(progress)):
		var relief := []
		if progress.has("banquet"):
			relief.append(["鲁肃", "臣在江夏许过诺。\n今日，臣不能拔刀。"])
		if Stage.convoy(progress):
			relief.append(["陆逊", "西市百姓都聚在粮车旁。\n臣要去护住他们，请主公恕罪。"])
		var oath := "我护送粮车，是为江东百姓。\n今日护卫主公，\n也是我太史慈的本分！"
		relief.append(["太史慈", oath if progress.has("JS") else "主公，太史慈在此！\n末将愿接防！"])
		if progress.has("banquet") and Stage.convoy(progress):
			relief.append(["黄盖", "还有老夫！\n只要这双手使得动鞭，\n便轮不到旁人替我上阵。"])
		lines = relief + lines
	return _dialogue_pages(lines)


func first_move() -> int:
	if wave == "01" and progress.water == Stage.Water.FLOODED:
		return Battle.Opening.NORMAL
	if drum_raid:
		return Battle.Opening.ALLIES
	if (wave == "ST" and Stage.warned(progress)) or (wave == "02" and progress.has("alarm")):
		return Battle.Opening.ALLIES
	return Battle.Opening.ENEMIES if cast.waves[wave].ambush else Battle.Opening.NORMAL


func battle_result():
	var fight = field.fight
	if fight.done:
		return
	if fight.ended == "escape":
		field.show_result()
		return
	var win: bool = fight.ended == "win" and fight.live(1).is_empty()
	var rows: Array = []
	if win:
		progress[wave] = true
		for u in fight.sides[1]:
			if not u.has("wu_id"):
				continue
			if u.wu_id not in progress.seen:
				progress.seen.append(u.wu_id)
			# 只有实际参战的武将收录决战曲。听审、撤军与因支线缺席者不补记。
			if wave == "06":
				progress["palace_" + u.wu_id] = true
		rows = script(wave).win
		if wave == "05":
			rows = rows.duplicate()
			if Stage.convoy(progress):
				rows.append(["军士", "粮车进西市了！\n陆逊留下护粮，\n太史慈已带宿卫回宫。"])
			else:
				var news := "太史慈把粮车截在东村西口了！" if progress.has("ST") else "城东村的三百辆粮车还没到。"
				rows.append(["军士", news + "可先出南门往东接应。"])
		if drum_raid:
			rows = [["黄盖", "一声鼓都没敲响……撤！"], ["军士", "前头便是柴桑渡。"]]
		if wave == "03":
			if not voyage.blockade():
				rows = rows.slice(0, 1)
			if progress.has("inquest") and not progress.has("verified"):
				rows = rows + [["鲁肃", "哪一夜渡了什么人，\n府中主簿都有记载。"]]
		if wave == "CC" and progress.has("02"):
			rows = [["驿卒", "驿马都追回来了，\n明早就能送信。"]]
		if wave == "WL" and progress.has("05"):
			rows = [["甘宁", "城门丢了，粮船也丢了。\n弟兄们，撤！"], ["军士", "粮船都回长沙了。"]]
		if wave == "02":
			if progress.has("05"):
				rows = [["吕蒙", "柴桑已破，\n再守南郡也是无益。收兵！"], ["老妪", "我儿托人报了平安！\n将军，临走请到我这儿来一趟。"]]
			elif progress.has("04"):
				rows = rows.slice(0, 2)
		if wave == "02" and progress.has("alarm"):
			rows = [["烽卒", "我这边一起烽火，\n他们就被堵在街上了。"]] + rows
		if wave == "01":
			rows = rows.duplicate(true)
			if progress.has("05"):
				rows[0][1] = "全军退回行宫，听候吴侯调遣！"
			if progress.has("inquest"):
				rows.append(["军士", "箱里有半片西门渡牌。\n跟南郡婆婆交给咱们的，\n正好合成一片！"])
			if progress.water == Stage.Water.FLOODED:
				rows[0][1] = "柴垛烧不着，此地难守。\n全军后退！"
				rows.push_front(["樵夫", "街口那几间屋子都保住了！快让乡亲们回来吧！"])
	else:
		var line: String = script(wave).get("loss", chapter(wave).loss)
		if wave == "01" and progress.water == Stage.Water.FLOODED:
			line = "军士｜南街的柴还是湿的。\n休整好了再去城东。"
		if wave == "06":
			if progress.has("banquet") and Stage.convoy(progress):
				line = "军士｜黄盖能用金仙计，\n太史慈还会解策。\n先断他们的接应！"
			elif progress.has("banquet") or Stage.convoy(progress):
				line = "军士｜太史慈已回殿护驾。\n他若不倒，\n我军的免策也保不准会被解开。"
			else:
				line = "军士｜鲁肃会用金仙计。\n若把粮车送进西市，\n还能调开陆逊。"
		rows = [[line.get_slice("｜", 0), line.get_slice("｜", 1)]]
	field.show_battle_lines("victory" if win else "loss", _dialogue_pages(rows), field.show_result)


func after_battle():
	var key := wave
	wave = ""
	drum_raid = false
	if field.fight.ended != "win":
		if field.fight.ended == "lose":
			ui.campaign.return_after_defeat(Cast.GROUP)
		else:
			town.populate(ui.campaign.code)
			host.blocked_direction = host.facing[0]
			host.refresh()
		return
	if key in ["CC", "WL", "01"]:
		host.people.reset(host, host.maps[host.index])
		host.refresh()
		quests.reward_notice(key)
		return
	if key == "04":
		voyage.clear_fleet()
		host.refresh()
		return
	if key == "06":
		speak(chapter(key).aftermath, town.peace)
		return
	var ambush := key in ["02", "ST"]
	var leaving := town.ambushers(key) if ambush else []
	town.populate(ui.campaign.code)
	if ambush:
		town.withdraw(leaving)
		return
	host.refresh()
	if key == "07A":
		speak(chapter(key).interlude)
	elif key == "07B":
		speak(chapter(key).aftermath)


func add_to_book(entries: Array):
	# 只从普通进度中汇总，避免借用动作的江东武将写成袁术、张勋等人。
	var seen := {}
	var campaigns := [progress] if active else []
	for record in field.slots:
		if record.has("state") and record.state.flags.has("wu"):
			campaigns.append(record.state.flags.wu)
	for saved in campaigns:
		for id in saved.seen:
			seen[id] = seen.get(id, false) or saved.get("palace_" + id, false)
	if seen.is_empty():
		return
	cast.prepare()
	for key in cast.book:
		var entry: Dictionary = cast.collected(key, field.army) if key in seen else {}
		if seen.get(key, false):
			entry.palace_battle = true
		entries.append(entry)
