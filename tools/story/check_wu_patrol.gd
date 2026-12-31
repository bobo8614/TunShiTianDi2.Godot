extends "res://tools/support/wu_journey.gd"
## 用各港口实际落点部署地方兵，再让队伍在水上划行至随机遇敌。
const Regions = preload("res://game/wu/wu_regions.gd")


func check_names(label: String):
	for enemy in field.fight.sides[1]:
		var original: String = field.army.who(enemy.id)
		check(
			enemy.name == original and enemy.title == original and enemy.battle_label == original,
			"%s 兵种 %d 沿用主线名称 %s" % [label, enemy.id, original]
		)


func run():
	ready_game()
	start_east()
	prepare_boat()
	refill()
	var b = field.fight
	var regions_seen := {}
	for label in ["洛阳孟津", "青州", "徐州", "成都", "陈仓", "夷陵", "武陵", "邪马台", "柴桑"]:
		# 地方兵表逐点取样，实际航程在 crossing 和各条剧情的逐格输入中验证。
		var berth: Vector2i = wu.voyage.REED_PORT if label == "柴桑" else wu.voyage.HARBORS[label]
		place_world(berth, label == "邪马台", true)
		if label != "洛阳孟津":
			for delta in STEPS:
				if wu.voyage.at_dock(berth + delta, berth):
					step(Vector2(delta))
					break
			check(not ui.campaign.ferry.canal.riding, "靠岸 " + label)
		var state = field.s.duplicate(true)
		field._deploy_local(-1)
		# 旧将可领队。逐一确认使用野战规则，再抽当地原有的无将巡逻队核对兵种表。
		for attempt in 32:
			if not b.sides[1][0].has("former_chapter"):
				break
			check(b.enemy_squad == null and b.sides[1][0].max_hp >= 7600, "旧将的地方编队")
			field._deploy_local(-1)
		var region: int = b.patrol_area.region
		regions_seen[region] = true
		var row: Array = Regions.PATROLS[region][0]
		var captain: Dictionary = b.sides[1][0]
		check_names(label)
		check(
			captain.id == row[Regions.Column.ID]
			and captain.gear[0] == row[Regions.Column.WEAPON]
			and captain.enemyMagic[0] == row[Regions.Column.SPELL],
			"地方兵种 " + label
		)
		check(captain.loot == row[Regions.Column.LOOT] and captain.sp > 0, "地方掉落与计策 " + label)
		check(not b.preview_drops().by_slot.is_empty(), "treasure")
		b.turn()
		while b.step():
			pass
		if region == Regions.WU:
			wu.progress["05"] = true
			wu.progress["06"] = true
			field._deploy_local(-1)
			check_names("平吴后")
		field.army.state = state
		embark()
	check(regions_seen.size() == 9, "九个区域")
	field.encounters = true
	field.s.smoke = 0
	var place = cell()
	for i in 500:
		var dir = Vector2.LEFT if cell() == place else Vector2.RIGHT
		step(dir)
		if ui.busy():
			print("met after ", i, " steps=", field.s.steps, " ", where())
			break
	if not ui.busy():
		check(false, "no water encounter")
		finish()
		return
	for i in 180:
		if page() == "battle":
			break
		if page() == "battle_text":
			press()
		else:
			ui.advance(.5)
	check(page() == "battle" and b.patrol_area.region == field.Regions.SEA and b.terrain == 3, "海上遇敌")
	if page() == "battle":
		check_names("海上遇敌")
		check(ui.battlefield.deck.visible and not b.field_fire and not ui.battlefield.scenario, "船战只用赤壁甲板")
		for u in b.sides[1]:
			b.set_hp(u, 0)
		b._check_defeat()
		field.settle()
		preload("res://tools/support/result_pages.gd").read_all(field, press, check)
		drain()
	while page() == "confirm" and "招降" in field.current.title:
		select("否")
	check(host.bgm.current_track == host.bgm.SHIP, "战后恢复船曲")
	check(ui.campaign.ferry.canal.riding and not ui.busy() and not wu.wave, "aboard")
	reload_here()
	finish()
