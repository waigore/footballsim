extends SceneTree

## Shared evidence-capture harness (#1303, part of #1302).
##
## Every `tools/*_shots.gd` driver used to copy the same ~100 lines of boot,
## frame-wait, viewport read-back, resize and SHOT/EXIT printing. This base owns
## that once; a driver keeps only its poses and any unique helpers.
##
##   extends "res://tools/shots/harness.gd"
##
##   func _initialize() -> void:
##       boot()
##       await _frames(3)
##       await _shot("league_hub")
##       print("EXIT")
##       quit()
##
## A driver keeps its own `_initialize` because its boot can differ (extra
## frames, a fixture kick-off, a pause). It must not redefine `_frames`, `_shot`,
## `boot`, `capture_image` or `save_image`.
##
## PNG names and the SHOT/EXIT markers are unchanged: `_shot("x")` writes
## `res://shots/x.png` and prints `SHOT x`. Drivers that derive the file name
## from the captured image call `_shot_named`; drivers writing into a subfolder
## call `_shot_to`; drivers that need a pose callback call `_shot_pose`.

const MAIN_SCENE := "res://scenes/main.tscn"
const SHOTS_DIR := "res://shots"
const DEFAULT_SETTLE := 3

var scene = null

func boot() -> void:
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
