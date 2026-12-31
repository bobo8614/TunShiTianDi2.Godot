extends SceneTree
## 日版 $D297。每一条别名都过真实 UI 排版和头像选择，避免本地化再折成额外的页。
const FieldText = preload("res://game/story/field_dialogue.gd")
const Names = preload("res://game/state/officer_names.gd")
const DIR := "res://build/fc2-run/field/"
const SAMPLE := [
	"123",
	"254",
	"104",
	"105",
	"181",
	"154",
	"1d6",
	"1d8",
	"413",
	"414",
	"439",
	"4af",
	"4b0",
	"5d8",
	"66d",
	"6ab",
	"6c0",
	"6c2",
	"760",
	"781",
	"7b0",
	"7b1",
	"7b2",
	"7b3",
	"7b4"
]
var app
var ui
var f
var c
var checks := 0
var errors := 0
var captures := 0
var shots := "--shots" in OS.get_cmdline_user_args()
var metadata := {}


func check(ok: bool, label: String):
	checks += 1
	if ok:
		return
	errors += 1
	if errors <= 20:
		printerr("FAIL ", label)


func _initialize():
	call_deferred("run")


func shot(tag: String):
	if not shots:
		return
	for i in 2:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(DIR + tag + ".png") == OK, "save " + tag)
	captures += 1


func sample(k: String, body: String, pixel: bool):
	var expected = body.split("\f")
	var delays := FieldText.waits(k)
	ui.talking = 239 if k == "7d3" else -1
	ui.open_pages(body, delays)
	check(ui.pages == expected, "split " + k + " " + str(expected) + " => " + str(ui.pages))
	if ui.pages != expected:
		return
	var pages := []
	var metric: Rect2 = ui.box.text_rect()
	for n in expected.size():
		var line: String = expected[n]
		var tag := k + "-" + str(n + 1)
		check(ui.page == n and ui.mode == ui.Mode.TALK, "display " + tag)
		check(ui.box.text_rect() == metric, "fixed frame " + tag)
		check(not line.contains("{") and not line.contains("¤"), "control " + tag)
		check(
			ui.words.get_line_count() <= 3 and ui.words.text.length() > 0, "rows " + tag + " " + ui.words.text
		)
		if k in ["7d3", "303"] or (k == "31e" and n == 0) or (k == "181" and n == expected.size() - 1):
			check(
				not ui.portrait.visible and not ui.box.portrait_frame.visible and ui.words.text == line,
				"no borrowed portrait " + tag
			)
		var prefix := line.get_slice("：", 0)
		var named: bool = line.contains("：") and prefix.length() <= 4 and app.people.by_name.has(prefix)
		if named:
			check(
				ui.portrait.accessibility_name == prefix,
				"role " + tag + " " + prefix + " != " + ui.portrait.accessibility_name
			)
			check(ui.portrait.texture == app.people.portrait(app.people.by_name[prefix]), "portrait " + tag)
		if k in SAMPLE:
			pages.append([line, ui.portrait.accessibility_name, ui.portrait.visible])
			if not pixel:
				await shot(tag)
		ui.advance_page()
		if delays.has(str(n + 1)):
			var hold := int(delays[str(n + 1)])
			check(ui.page_delay == hold and not ui.box.arrow.visible, "begin delay " + tag)
			for tick in hold:
				ui.advance_page()
				check(ui.page == n, "hold " + tag + " frame " + str(tick))
				ui.advance(1. / 60.)
			check(ui.page == n + 1 and ui.page_delay == 0., "end delay " + tag)
	check(ui.mode == ui.Mode.FIELD, "released " + k)
	if k in SAMPLE and not pixel:
		metadata[k] = pages


func check_forms_of_address():
	# 署名用于找头像。正文里的字、敬称和自称随人物关系而变。
	check(Names.dialogue("孔明：亮自有主张。\f庞统：孔明！") == "诸葛亮：亮自有主张。\f庞统：孔明！", "speaker and address")
	check(
		c.text_for("10a").begins_with("关羽：兄长\n") and c.text_for("102").begins_with("曹操：玄德\n"),
		"brother and peer"
	)
	var thanks := {
		"11d": "陈登：多谢使君！", "168": "周仓：多谢关将军！", "571": "伊籍：多谢将军！", "175": "张飞：多谢二哥！", "186": "张飞：多谢大哥！"
	}
	for key in thanks:
		check(c.text_for(key) == thanks[key], "shared reply " + key)
	check(
		c.text_for("12f") == "文丑：拜托了" and "报仇雪耻" in c.text_for("12d"),
		"Wen Chou asks again before joining"
	)
	check(
		c.text_for("6b5").begins_with("傅干：") and c.text_for("5c6").begins_with("廖化："),
		"distinct speakers for a shared reply"
	)
	check(
		"正北" in c.text_for("42f") and "正南" in c.text_for("451") and "葭萌关" in c.text_for("64d"),
		"Jiameng and Fushui directions"
	)
	check(
		"西南" in c.text_for("34b") and "往西北" in c.text_for("6d2") and "往东" in c.text_for("71b"),
		"coast and valley routes"
	)
	check(
		not app.people.text_for(239).contains("：") and app.people.text_for(242).begins_with("陈登："),
		"Xinye resident and Chen Deng"
	)
	check(
		"西蜀险塞" in c.text_for("5dd") and "山峻路险" in c.text_for("433") and "又窄又险" in c.text_for("6e1"),
		"mountain passages"
	)
	check(c.text_for("1c8").contains("先生非孔明耶") and c.text_for("1c8").contains("家兄"), "at the cottage")
	check(c.text_for("1d7").contains("南阳野人") and c.text_for("1d9").contains("愿效犬马之劳"), "before taking office")
	check(c.text_for("200").begins_with("刘备：此乃剑印") and c.text_for("202").contains("诸葛亮：主公"), "at Xinye")
	check(c.text_for("26a").begins_with("庞统：孔明先生"), "old friends")
	check(c.text_for("7af").contains("孔明，昔日朕三顾草庐") and c.text_for("7b1").begins_with("诸葛亮：陛下"), "at Luoyang")
	check(c.text_for("7b3").begins_with("刘备：丞相所言"), "formal address")


func run():
	# 头像切换时正文框固定在宽屏中央，窄屏则按头像有无分别居中。
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.front.field.records.folder = "user://qa_field_dialogue"
	app.set_process(false)
	app.set_process_input(false)
	ui = app.front
	f = ui.field
	c = ui.campaign
	f.fast_text = true
	ui.xuzhou()
	f.army.reset(true)
	f.update_walk()
	ui.change(ui.Mode.FIELD)
	await process_frame
	check_forms_of_address()
	var tests := 0
	var count := 0
	for pixel in [false, true]:
		f.pixel = pixel
		ui.box.layout()
		for k in FieldText.book["keys"]:
			var body: String = c.text_for(k)
			if k == "106":
				body = app.people.text_for(57)
			await sample(k, body, pixel)
			tests += 1
			count += body.count("\f") + 1
		check(
			app.people.text_for(57).contains("朱灵") and app.people.text_for(58).contains("路昭"), "F7 two names"
		)
	var result := {
		"tests": tests,
		"pages": count,
		"checks": checks,
		"failures": errors,
		"captures": captures,
		"samples": metadata
	}
	var file := FileAccess.open(DIR + "game.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result))
	file.close()
	print(
		"FIELD JP ",
		tests,
		" records ",
		count,
		" pages ",
		checks,
		" checks ",
		captures,
		" captures ",
		errors,
		" errors"
	)
	quit(int(errors > 0))
