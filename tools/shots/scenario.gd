extends RefCounted

## Base for one shot scenario: the former `tools/shots/<theme>_shots.gd` bodies.
##
## Each scenario used to be its own SceneTree `--script` target. Now `run.gd` is
## the one SceneTree (it extends the harness) and drives a scenario by awaiting
## its `_initialize`, so a scenario is a plain RefCounted that delegates `boot`,
## the render helpers and `scene`/`root` to the runner harness. PNG names and
## the SHOT/EXIT markers are unchanged (#1303).
##
## `quit()` ends the scenario, not the process: the runner keeps the worst code.

const SHOTS_DIR := "res://shots"
const DEFAULT_SETTLE := 3

var h = null
var _exit_code := 0


func attach(runner) -> void:
	h = runner


func exit_code() -> int:
	return _exit_code


func quit(code: int = 0) -> void:
	_exit_code = maxi(_exit_code, code)


func quit_now(code: int = 0) -> void:
	quit(code)


func process_frame() -> Signal:
	return h.process_frame


var scene:
	get:
		return h.scene


var root:
	get:
		return h.root


func boot() -> void:
	h.boot()


func _frames(count: int) -> void:
	await h._frames(count)


func capture_image(force: bool = true) -> Image:
	return h.capture_image(force)


func save_image(img: Image, file: String, dir: String = SHOTS_DIR) -> void:
	h.save_image(img, file, dir)


func _shot(name: String, settle: int = DEFAULT_SETTLE) -> void:
	await h._shot(name, settle)


func _save(name: String, dir: String = SHOTS_DIR) -> void:
	h._save(name, dir)


func _shot_to(name: String, dir: String, settle: int = DEFAULT_SETTLE) -> void:
	await h._shot_to(name, dir, settle)


func _shot_named(base: String, name_of: Callable, settle: int = DEFAULT_SETTLE) -> void:
	await h._shot_named(base, name_of, settle)


func _shot_pose(name: String, pose: Callable, settle: int = 5) -> void:
	await h._shot_pose(name, pose, settle)


func _shot_with(name: String, before: Callable, settle: int = DEFAULT_SETTLE) -> void:
	await h._shot_with(name, before, settle)


func _capture_draw(name: String, settle: int = DEFAULT_SETTLE) -> void:
	await h._capture_draw(name, settle)
