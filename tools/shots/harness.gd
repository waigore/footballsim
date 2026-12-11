extends SceneTree

## Shared evidence-capture harness (#1303, part of #1302, #1392).
##
## The one SceneTree for `tools/shots/`: `run.gd` extends it and keeps the boot,
## frame-wait, viewport read-back and SHOT/EXIT printing. Scenarios under
## `tools/shots/scenarios/` extend `scenario.gd`, a thin RefCounted that delegates
## these helpers back to the runner, so a scenario body is a plain `await`-able
## function and no per-theme script owns a main loop.
##
## PNG names and the SHOT/EXIT markers are unchanged: `_shot("x")` writes
## `res://shots/x.png` and prints `SHOT x`. Scenarios that derive the file name
## from the captured image call `_shot_named`; ones writing into a subfolder call
## `_shot_to`; ones that need a pose callback call `_shot_pose`.

const MAIN_SCENE := "res://scenes/main.tscn"
const SHOTS_DIR := "res://shots"
const DEFAULT_SETTLE := 3

var scene = null

func boot() -> void:
	if scene != null and is_instance_valid(scene):
		return
	scene = load(MAIN_SCENE).instantiate()
	root.add_child(scene)

func quit_now(code: int = 0) -> void:
	quit(code)

func _frames(count: int) -> void:
	for i in range(count):
		await process_frame

func capture_image(force: bool = true) -> Image:
	if force:
		RenderingServer.force_draw(false)
	var tex: ViewportTexture = scene.get_viewport().get_texture() if scene != null \
		else root.get_texture()
	if tex == null:
		return null
	return tex.get_image()

func save_image(img: Image, file: String, dir: String = SHOTS_DIR) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	img.save_png(ProjectSettings.globalize_path("%s/%s.png" % [dir, file]))

func _shot(name: String, settle: int = DEFAULT_SETTLE) -> void:
	await _frames(settle)
	_save(name)

func _save(name: String, dir: String = SHOTS_DIR) -> void:
	var img := capture_image()
	if img == null:
		print("SHOT %s skipped (no renderer)" % name)
		return
	save_image(img, name, dir)
	print("SHOT %s" % name)

func _shot_to(name: String, dir: String, settle: int = DEFAULT_SETTLE) -> void:
	await _frames(settle)
	var img := capture_image()
	if img == null:
		print("SHOT %s skipped (no renderer)" % name)
		return
	save_image(img, name, dir)
	print("SHOT %s %dx%d" % [name, img.get_width(), img.get_height()])

func _shot_named(base: String, name_of: Callable, settle: int = DEFAULT_SETTLE) -> void:
	await _frames(settle)
	var img := capture_image()
	if img == null:
		print("SHOT %s skipped (no renderer)" % base)
		return
	var file := str(name_of.call(img))
	save_image(img, file)
	print("SHOT %s %dx%d" % [file, img.get_width(), img.get_height()])

func _shot_pose(name: String, pose: Callable, settle: int = 5) -> void:
	pose.call()
	await _shot(name, settle)

func _shot_with(name: String, before: Callable, settle: int = DEFAULT_SETTLE) -> void:
	await _frames(settle)
	before.call()
	var img := capture_image()
	if img == null:
		print("SHOT %s skipped (no renderer)" % name)
		return
	save_image(img, name)
	print("SHOT %s" % name)

func _capture_draw(name: String, settle: int = DEFAULT_SETTLE) -> void:
	await _frames(settle)
	await RenderingServer.frame_post_draw
	var img := capture_image(false)
	if img == null:
		print("SHOT %s skipped (no renderer)" % name)
		return
	save_image(img, name)
	print("SHOT %s" % name)

func scale_desktop(on_refresh: Callable = Callable()) -> void:
	scene.dev.ui_scale = 0.0
	scene._sync_overlay_scale()
	await _frames(2)
	if on_refresh.is_valid():
		on_refresh.call()

func scale_phone(on_refresh: Callable = Callable()) -> void:
	scene.dev.ui_scale = scene.get_viewport_rect().size.y / 411.0
	scene._sync_overlay_scale()
	await _frames(2)
	if on_refresh.is_valid():
		on_refresh.call()
	await _frames(2)
