extends RefCounted
## 战斗截图和逐帧录屏使用实际全高清视口，未指定输出目录的布局测试仍可自行选尺寸。
const SIZE := Vector2i(1920, 1080)


static func prepare(window: Window, folder: String) -> bool:
	if DisplayServer.get_name() == "headless":
		printerr("Capture requires a rendered window")
		return false
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK:
		printerr("Cannot create capture folder ", folder)
		return false
	# Windows 首次建窗可能按工作区缩小视口。实际渲染一帧再检查，避免输出 1920×1061。
	window.size = SIZE
	await RenderingServer.frame_post_draw
	var actual := window.get_texture().get_size()
	if actual != Vector2(SIZE):
		printerr("Expected 1920x1080 capture, got ", actual)
		return false
	return true
