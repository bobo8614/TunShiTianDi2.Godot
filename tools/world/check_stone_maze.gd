extends "res://tools/world/check_gate_entries.gd"
## 从五丈原北口起步。道具、对话、门和存档走正式流程，不直接写入破阵标志。
const D := Vector2i.DOWN
const U := Vector2i.UP
const L := Vector2i.LEFT
const R := Vector2i.RIGHT


func loop_rows():
	for i in 3:
		walk(D)
	var anchor := cell()
	var history: Array = app.history.duplicate(true)
	for direction: Vector2i in [L, R]:
		for i in 288:
			walk(direction)
			var expected := Vector2i(16 + posmod(37 + direction.x * (i + 1), 96), 18)
			check(
				c.code == "67" and cell() == expected and app.history == history, "horizontal loop " + str(i)
			)
			if failures:
				return
			if cell().x == (111 if direction == L else 16):
				for j in 3:
					var at: Vector2 = app.pos - Vector2(direction) * 16 * j
					check(app.spots[j] == at and app.goals[j] == at, "party stays together across seam")
				check(
					app.dest == app.pos and app.step_from == app.pos - Vector2(direction) * 16, "wrapped step"
				)
				record(9)
		check(cell() == anchor and not ui.busy(), "three full circuits")
	for i in 3:
		walk(U)
	check(cell() == Vector2i(53, 15), "north wall stays in place")


func find_wall():
	go(212, 85)
	check(c.code == "67" and cell() == Vector2i(53, 15), "enter from Wuzhang")
	if failures:
		return
	for i in 19:
		walk(D)
	for i in 20:
		walk(R)
	check(c.code == "67" and cell() == Vector2i(73, 34), "south then east from entrance")


func closed(label: String):
	if failures:
		return
	check(not f.s.flags.get("bagua_done", false), label + " no clue")
	for through in [false, true]:
		app.noclip = through
		walk(D)
		walk(D)
		check(c.code == "67" and cell() == Vector2i(73, 34) and app.pending.is_empty(), label + " sealed")
		if failures:
			return
		walk(L)
		walk(D)
		check(c.code == "67" and cell() == Vector2i(72, 34), label + " no bypass")
		walk(R)
	app.noclip = false
	record(9)
	walk(D)
	check(c.code == "67" and cell() == Vector2i(73, 34), label + " still sealed after reload")
	print("SEALED ", label)
	go(53, 14)
	check(c.code == "00" and cell() == Vector2i(212, 85), "can retreat north to get the clue")


func visit_sage():
	go(234, 68)
	go(19, 19)
	check(c.code == "6E", "Chisongzi")


func leave_sage():
	go(5, 14)
	go(15, 22)
	check(c.code == "00", "back to the road")


func flow():
	north(Step.LAST, 28, {"done_117": true, "pass_clear": true})
	warp("00", 209, 77)
	go(209, 78)
	go(14, 14)
	go(212, 85)
	check(c.code == "67" and cell() == Vector2i(53, 15), "enter before purchase")
	if failures:
		return
	loop_rows()
	if failures:
		return
	for i in 19:
		walk(D)
	for i in 20:
		walk(R)
	closed("no medicine")
	if failures:
		return
	go(209, 78)
	f.s.gold = 1000
	approach(13, 8)
	yes()
	check(f.s.gold == 0 and c.roster.carries(0x65), "purchase medicine")
	go(14, 14)
	find_wall()
	closed("medicine only")
	if failures:
		return
	visit_sage()
	normal_talk(13, 3, "780", 0x65)
	check(not f.s.flags.get("bagua_done", false), "first conversation does not unlock")
	approach(13, 3)
	no()
	check(c.roster.carries(0x65) and not ui.busy(), "keep medicine")
	leave_sage()
	find_wall()
	closed("declined")
	if failures:
		return
	visit_sage()
	approach(13, 3)
	check(f.current.get("id", "") == "confirm", "offer medicine on revisit")
	key(KEY_Z)
	check(ui.mode == ui.Mode.TALK and "\f".join(ui.pages) == c.text_for("781"), "actual route dialogue")
	for line in ["781", "784"]:
		var clue: String = c.text_for(line).replace("\n", "")
		check(
			"往南走十九步" in clue and "往东走二十步" in clue and "再往南走两步" in clue,
			"route from first controllable tile " + line
		)
	check(not f.s.flags.get("bagua_done", false), "wait for the last page")
	pages()
	check(f.s.flags.get("bagua_done", false) and not c.roster.carries(0x65), "medicine exchanged for clue")
	go(13, 3, true)
	key(KEY_Z)
	check(ui.mode == ui.Mode.TALK and "\f".join(ui.pages) == c.text_for("784"), "repeat the same route after exchange")
	pages()
	record(9)
	leave_sage()
	find_wall()
	if failures:
		return
	for offset in [L, R]:
		walk(offset)
		walk(D)
		check(c.code == "67" and cell() == Vector2i(73, 34) + offset, "wrong stone remains closed")
		walk(-offset)
	walk(D)
	check(c.code == "67" and cell() == Vector2i(73, 35), "enter secret wall")
	record(9)
	walk(D)
	check(c.code == "00" and cell() == Vector2i(215, 88), "arrive on Changan side")
	walk(D)
	walk(U)
	check(c.code == "67" and cell() == Vector2i(73, 35), "south entry")
	walk(U)
	go(53, 14)
	check(c.code == "00" and cell() == Vector2i(212, 85), "return to Wuzhang")
	print("STONE ROUTE ", checks, " checks, ", failures, " failures")


func defeat_flow():
	pass
