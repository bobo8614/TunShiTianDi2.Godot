extends "res://tools/check_system.gd"
## 行军连续回复和招魂、计策读数、控制与策返时序。主机和导出的游戏资源共用本脚本。
const Guide = preload("res://game/battle/strategy_guide.gd")
const Feedback = preload("res://game/battle/battle_feedback.gd")


func open_spell(k: int):
	field.open_commands()
	choose(4)
	choose(0)
	var pos: int = field.current.extra.spells.find(k)
	check(pos >= 0, "行军谋略中有 " + str(k))
	if pos >= 0:
		choose(pos)


func check_recovery():
	party.reset()
	party.state.advisor = 1
	party.state.level = 16
	party.state.tp = 180
	party.rest()
	party.set_troops(2, 1)
	party.set_troops(3, 1)
	field.update_walk()
	open_spell(16)
	choose(1)
	var first: int = party.member(2).hp
	key(KEY_Z)
	check(field.current.id == "members" and field.current.pos == 1, "回复后光标仍在关羽")
	check(party.member(2).hp == first * 2 - 1 and party.member(3).hp == 1, "第二次只补关羽")
	check(party.state.spent == 2 * party.spell(16).cost, "连补逐次扣点")
	party.set_troops(2, party.maximum(2))
	key(KEY_Z)
	check(party.state.spent == 4 and field.info == "兵力已满", "补满后不再扣点")
	key(KEY_X)
	check(field.current.id == "magic", "回计策列表")
	field.close()

	party.state.level = 48
	party.state.tp = 240
	party.state.spent = 0
	party.rest()
	party.set_troops(2, 0)
	party.set_troops(3, 0)
	open_spell(52)
	check(field.current.pos == 1 and field.current.id == "members", "首位阵亡者")
	key(KEY_Z)
	check(field.current.pos == 2 and party.member(2).hp == 400 and not party.standing(3), "只救一人并选下一人")
	var paid: int = party.state.spent
	party.state.spent = party.capacity() - 31
	key(KEY_Z)
	check(not party.standing(3) and party.available() == 31, "谋略不足不扣点")
	party.state.spent = paid
	key(KEY_Z)
	key(KEY_Z)
	check(field.current.id == "members" and party.state.spent == 64, "全部救起不能再扣点")
	check(party.member(3).hp == 400 and field.info == "没有阵亡武将", "第二次招魂")
	field.close()


func check_odds():
	var b = field.fight
	party.state.order = [8, 2, 11, 3, 18, 16]
	party.state.advisor = 16
	party.state.spent = 0
	party.state.chapter = 6
	for id in party.state.order:
		party.state.members[str(id)] = {"hp": party.maximum(id), "wear": [], "bag": []}
	field.update_walk()
	field.begin_combat(28)
	b.start(party, 28, 0)
	field.battle_root()
	var caster: Dictionary = b.sides[0][0]
	var v: Dictionary = b.sides[1][1]
	var rng: int = party.rng.state
	check(Guide.recovery_text(party.maximum(2) - 123) == "恢复3835兵", "回复数字不能显示格式占位符")
	for k in [16, 17, 18, 19, 20, 52]:
		check(Guide.recovery_spell(k), "回复和招魂只显示实际恢复量")
		check(Guide.actual_gain(b, caster, k, b.sides[0][1], 1) == 0, "满兵无恢复")
	check(not Guide.recovery_spell(35), "暗杀显示概率")
	for k in [31, 32, 33, 34, 50]:
		check(Guide.preview(b, caster, k, {}).rate == "37.5%", "首位自比 " + str(k))
		check(Guide.preview(b, b.sides[0][1], k, {}).rate == "25%", "施计者智差 " + str(k))
	check(Guide.preview(b, caster, 35, b.sides[1][0]).value == 0., "不可暗杀")
	check(Guide.preview(b, caster, 35, v).rate == "46.69%", "暗杀的三段判定")
	b.buffs[1][33] = true
	check(Guide.preview(b, caster, 35, v).value == 0., "免策阻挡")
	check(Guide.preview(b, caster, 34, {}).value > 0., "解策不被免策挡住")
	b.buffs[1].erase(33)
	b.buffs[0].form = 5
	check(Guide.preview(b, caster, 37, v).value == 1., "锋箭命中上限")
	b.buffs[1].form = 4
	check(Guide.preview(b, caster, 37, v).rate == "43.75%", "鱼鳞优先")
	check(party.rng.state == rng and party.state.spent == 0 and b.plans.is_empty(), "预览不改战斗状态")
	b.buffs[0].form = 0
	b.buffs[1].form = 0
	for i in [0, 1, 2]:
		b.sides[1][i].status[46] = true
	party.rng.seed = 64
	b.queue = [{"unit": caster, "cmd": b.choice("spell", b.targets(1, "spell", 5).units.back(), 5)}]
	field.go("play", "", [], Callable())
	check(field.play_action(), "火神计")
	var p = b.playback
	check(p.miss_slots == 320 and p.feedback.reflect_slots == 160, "两个策返与两个未命中分开")
	check(b.changes.has(0) and b.changes.has(9) and b.changes.size() == 2, "反弹的实际扣兵位置")
	check(p.feedback.reflect_at < p.change_at and b.sides[1][1].status.has(46), "落空保留策返")
	for i in range(5, 10):
		for delta in [-1, 0, 20, 39, 40]:
			var marked: bool = p.miss_progress(i, p.miss_at + delta, false, 0.) >= 0.
			check(marked == (i in [6, 8] and delta in [0, 20, 39]), "落空窗口")
	p.clear()
	check(p.feedback.notices.is_empty() and not p.miss_slots and not p.feedback.reflect_slots, "下一招清空")
	check(Feedback.control_pose({36:true, 37:true, 39:true}) == 37, "离间优先")
	check(Feedback.control_pose({38:true, 39:true}) == 38, "叛离优先")


func check_hints():
	var b = field.fight
	party.state.form = 0
	party.state.level = 24
	party.state.spent = 0
	party.rest(true)
	b.start(party, 28, 0, {"site": 0})
	field.battle_root()
	var u: Dictionary = b.sides[0][0]
	var v: Dictionary = b.sides[1][0]
	var rng: int = party.rng.state
	var tp: int = b.available_tp()
	# 复用 UI 的计策表、确认键和拒绝提示。地图标志与背景编号故意不同。
	for water in [false, true]:
		for stone in [false, true]:
			b.near_water = water
			b.near_trees = stone
			for k in range(1, 16):
				var allowed: bool = not water if k <= 5 else (water if k <= 10 else stone)
				var msg := Guide.order_notice(b, k)
				check(msg.is_empty() == allowed, "地形与选令一致 " + str(k))
				if not allowed:
					var expected := "不能用火" if k <= 5 else ("水域" if k <= 10 else "山地")
					check(expected in msg and "两格" in msg, "地形说明 " + str(k))
					check(Guide.summary(b, u, k).why == msg, "列表和确认同一原因")
	check(Guide.effect(11) == "落木" and Guide.effect(12) == "流木", "木计名称")
	b.near_trees = false
	field.combat_magic()
	check(field.current.extra.spells[2] == 13, "24级落石计")
	choose(2)
	check(field.current.id == "spell" and field.info == Guide.summary(b, u, 13).why, "落石提示与确认一致")
	b.near_trees = true
	choose(2)
	check(field.current.id == "target" and field.current.extra.spell_id == 13, "临山可选人")
	field.cancel_spell()
	check(Guide.order_notice(b, 21) == "已经是散开阵", "散开不能误报地形")
	b.buffs[1].form = 7
	check(Guide.order_notice(b, 28) == "敌军已布背水阵", "临水时敌阵冲突")
	b.buffs[1].form = 0
	check(Guide.order_notice(b, 28).is_empty(), "临水可布背水阵")
	b.near_water = false
	check("水域" in Guide.order_notice(b, 28), "无水时说明背水条件")
	b.buffs[0].form = 7
	check(Guide.preview(b, u, 1, v).why == "背水阵禁用", "背水禁用火计")
	check(Guide.preview(b, u, 13, v).value > 0., "背水允许落石")
	b.buffs[0].form = 0
	v.status[41] = true
	check(Guide.preview(b, u, 41, v).note == "已失去城防", "嘲骂仅影响已失防的目标")
	check(Guide.summary(b, u, 41).note == "", "单将失防不代表全军")
	b.buffs[0][42] = true
	check(Guide.summary(b, u, 41).note == "已失去城防", "伪退后全军失防")
	b.buffs[0].erase(42)
	v.status.erase(41)
	v.hp = 1000
	check(Guide.preview(b, u, 47, v).note == "损兵501", "陷井伤害含末尾加一")
	b.buffs[1][31] = true
	check(Guide.preview(b, u, 47, v).note == "损兵251", "减策影响陷井")
	v.status[46] = true
	check(Guide.preview(b, u, 47, v).note == "命中会反弹", "策返优先于损兵提示")
	b.buffs[0][50] = true
	check(Guide.summary(b, u, 50).note == "已经生效", "已施烟遁")
	check(Guide.summary(b, u, 20).why == "在场武将已满兵", "全队满兵")
	check(Guide.summary(b, u, 52).why == "没有阵亡武将", "无人可救")
	v.hp = 0
	check(Guide.summary(b, u, 42).why == "敌方首将已退场", "无选人计策按首将判定")
	v.hp = 1000
	check(party.rng.state == rng and b.available_tp() == tp and b.plans.is_empty(), "菜单不掷骰、不预扣")
	party.state.form = 0
	b.start(party, 3, 0, {"site": 2})
	check(Guide.order_notice(b, 13) == "此战地形不支持落石计", "城内不能按野外找山")
	check(Guide.order_notice(b, 28) == "此战地形不支持背水阵", "城内不按背景推断地形")


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	field.encounters = false
	check_recovery()
	check_odds()
	check_hints()
	print("STRATEGY UI ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
