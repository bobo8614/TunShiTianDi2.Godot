extends "res://tools/support/wu_journey.gd"
## 对实际加载的大陆和邪马台分别遍历。大陆西南和圣山坐标重叠，不能拼成一张图。
const OFFSET := Vector2i(0, 1020)
const SPECIAL := ["04", "05", "27", "36", "40", "51", "53", "5D", "65", "66", "67", "68"]
var gates := {}
var explored := {}
var queue := []
var crossed := 0


func run():
	ready_game()
	# 刚平魏的普通存档，不要求接受东征，关卡直接按战后情况开放。
	prepare_boat()
	for island in [false, true]:
		chart(island)
	check(crossed == 100, "全图入口总数 " + str(crossed))
	finish()


func add(cell_at: Vector2i):
	if cell_at not in explored:
		explored[cell_at] = true
		queue.append(cell_at)


func chart(island: bool):
	place_world(wu.voyage.ISLAND if island else wu.voyage.HARBORS["洛阳孟津"], island, true)
	gates.clear()
	explored.clear()
	queue.clear()
	for p in host.doors:
		var gate: Vector2i = p - OFFSET
		if not Rect2i(Vector2i.ZERO, host.grid.get_size()).has_point(gate):
			continue
		if host.YAMATAI_AREA.has_point(gate) != island:
			continue
		var row: Array = host.doors[p]
		if row[2] in ["00", "01"]:
			continue
		gates[gate] = "3C" if gate == Vector2i(233, 140) else row[2]
		check(host.tile_flag(gate) in [8, 9], "门格 " + str(gate))
	# 大陆只从孟津、海外只从跨海口起算。不能把每座城和渡口都预先算作可达。
	add(cell())
	while not queue.is_empty():
		fill(island)
		for gate in gates:
			if gate in explored or gates[gate] not in SPECIAL or adjacent(gate) != Vector2i.ZERO:
				continue
			for other in gates:
				if gates[other] == gates[gate] and adjacent(other) != Vector2i.ZERO:
					add(gate)
					break
	for label in wu.voyage.HARBORS:
		if (label == "邪马台") == island:
			check(wu.voyage.HARBORS[label] in explored, "手动到达渡口 " + label)
	var approaches := {}
	for gate in gates:
		approaches[gate] = adjacent(gate)
	var visited := 0
	for gate in gates:
		var d: Vector2i = approaches[gate]
		check(d != Vector2i.ZERO, "到不了 " + gates[gate] + str(gate))
		if d == Vector2i.ZERO:
			continue
		var near_gate: Vector2i = gate + d
		place_world(near_gate, island, false)
		step(-Vector2(d))
		check(code() == gates[gate] and not ui.busy(), "入口 %s %s 到 %s" % [gates[gate], gate, where()])
		check(not host.people.occupied(host.pos), "入场挡路 " + where())
		visited += 1
	print("WORLD island=", island, " visited ", visited, " explored ", explored.size())
	crossed += visited


func fill(island: bool):
	var i := 0
	while i < queue.size():
		var here: Vector2i = queue[i]
		i += 1
		for d in STEPS:
			var next: Vector2i = here + d
			if explored.has(next) or (island and not host.YAMATAI_AREA.has_point(next)) or next in wu.voyage.STRAITS:
				continue
			var f: int = host.tile_flag(next)
			if host.tile_flag(here) == 10 and f != 10 and not wu.voyage.at_dock(next, here):
				continue
			if f == 10 and host.tile_flag(here) != 10 and not wu.voyage.at_dock(here, next):
				continue
			if f in range(8) or f == 10 or (f == 8 and next in gates):
				add(next)
	queue.clear()


func adjacent(gate: Vector2i) -> Vector2i:
	for d in [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]:
		if gate + d in explored and host.tile_flag(gate + d) in range(8):
			return d
	return Vector2i.ZERO
