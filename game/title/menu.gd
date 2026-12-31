extends Control
## 启动页和游戏内标题共用同一套菜单与按键。
const Difficulty = preload("res://game/battle/difficulty.gd")
const ACCEPT := [KEY_ENTER, KEY_KP_ENTER, KEY_Z, KEY_J]
const BACK := [KEY_ESCAPE, KEY_X, KEY_K]
const HOME_TRACK := 0x00  # 武将介绍。启动页、主菜单和待机列传共用同一曲。
enum Action { NONE, MOVE, SELECT, BACK, LOAD, BOOK }
var ink := preload("res://game/ui/interface_skin.gd").new()
var ticks := 0.
var petals: Node2D
var petal_time := 0.:
	set(value):
		petal_time = value
		if petals:
			petals.seconds = value
			petals.queue_redraw()
var cursor := 0
# -1 时显示主菜单。光标未确认时只改变选中行，不写设置。
var difficulty_cursor := -1
var rows: Array[String] = []


func set_rows(with_saves: bool) -> void:
	difficulty_cursor = -1
	if not petals:
		petals = preload("res://game/title/title_petals.gd").new()
		add_child(petals)
	petals.show()
	rows = ["开始游戏", "读取记录", "武将图鉴", "游戏设置", "退出游戏"]
	if with_saves:
		rows.insert(2, "删除存档")


func menu_rect() -> Rect2:
	var height := 42 + rows.size() * 58
	return Rect2(484, mini(326, 684 - height), 312, height)


func row_rect(i: int) -> Rect2:
	var r := menu_rect()
	return Rect2(r.position + Vector2(16, 21 + i * 58), Vector2(r.size.x - 32, 58))


func menu_action(event: InputEvent) -> Action:
	if not event is InputEventKey or not event.pressed or event.echo:
		return Action.NONE
	var key: Key = event.keycode
	if key in BACK:
		return Action.BACK
	if difficulty_cursor >= 0:
		if key in [KEY_UP, KEY_W, KEY_DOWN, KEY_S]:
			var delta := -1 if key in [KEY_UP, KEY_W] else 1
			difficulty_cursor = wrapi(difficulty_cursor + delta, 0, Difficulty.NAMES.size())
			return Action.MOVE
		return Action.SELECT if key in ACCEPT or key == KEY_SPACE else Action.NONE
	if key == KEY_L:
		return Action.LOAD
	if key == KEY_N:
		return Action.BOOK
	var count := rows.size()
	var up := key in [KEY_UP, KEY_W]
	var down := key in [KEY_DOWN, KEY_S]
	if up or down:
		cursor = wrapi(cursor + (-1 if up else 1), 0, count)
		return Action.MOVE
	if key in ACCEPT or key == KEY_SPACE:
		return Action.SELECT
	return Action.NONE


func difficulty_tap(point: Vector2) -> bool:
	if not visible or difficulty_cursor < 0:
		return false
	var local := get_global_transform().affine_inverse() * point
	var row := preload("res://game/ui/interface_skin.gd").difficulty_at(local, true)
	if row < 0:
		return false
	difficulty_cursor = row
	return true


func paint_menu(art, selected: int, confirmed := false) -> void:
	art.paint_menu_logo(self)
	if difficulty_cursor >= 0:
		ink.difficulty_panel(difficulty_cursor)
		return
	var r := menu_rect()
	ink.frame(r.position.x, r.position.y, r.size.x, r.size.y)
	for i in rows.size():
		var y := row_rect(i).get_center().y
		if i == selected and int(ticks / (8. if confirmed else 16.)) % 2 == 0:
			ink.cursor(526, y)
		var color := ink.GOLD if confirmed and i == selected else ink.WHITE
		ink.text(552, y, 176, rows[i], 33, color, 1)
