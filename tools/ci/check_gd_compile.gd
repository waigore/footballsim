extends SceneTree

# Fast GDScript parse/compile preflight for CI tier 0.
#   godot --headless --path . --script res://tools/ci/check_gd_compile.gd -- <path1> <path2>
#   godot --headless --path . --script res://tools/ci/check_gd_compile.gd -- --all

const SELF_PATH := "res://tools/ci/check_gd_compile.gd"


class _CompileErrorTrap extends Logger:
	var errors: Array[String] = []

	func _log_error(
		_function: String,
		file: String,
		line: int,
		code: String,
		rationale: String,
		_editor_notify: bool,
		error_type: int,
		_script_backtraces: Array
	) -> void:
		if error_type == Logger.ERROR_TYPE_SCRIPT:
			var msg := str(code) if not str(code).is_empty() else str(rationale)
			errors.append("%s:%d: %s" % [str(file), line, msg])


func _init() -> void:
	call_deferred("_check_compile")


func _collect_gd_files(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full := dir_path.path_join(entry)
			if dir.current_is_dir():
				_collect_gd_files(full, out)
			elif entry.ends_with(".gd"):
				out.append(full)
		entry = dir.get_next()
	dir.list_dir_end()


func _to_res_path(raw: String) -> String:
	var p := raw.strip_edges().replace("\\", "/")
	if p.begins_with("res://"):
		return p
	while p.begins_with("./"):
		p = p.substr(2)
	return "res://" + p


func _check_compile() -> void:
	var args := OS.get_cmdline_user_args()
	var targets: Array[String] = []
	var scan_all := false
	for raw in args:
		var arg := str(raw).strip_edges()
		if arg == "--all":
			scan_all = true
		elif arg.ends_with(".gd"):
			targets.append(_to_res_path(arg))

	if scan_all:
		targets.clear()
		for root_dir in ["res://scripts", "res://scenes", "res://ui", "res://tests"]:
			_collect_gd_files(root_dir, targets)
		targets.sort()

	if targets.is_empty():
		print("COMPILE_CHECK OK (0 scripts)")
		quit(0)
		return

	var trap := _CompileErrorTrap.new()
	OS.add_logger(trap)

	var failed: Array[String] = []
	var checked := 0
	for res_path in targets:
		if res_path == SELF_PATH:
			continue
		if not ResourceLoader.exists(res_path):
			continue
		checked += 1
		var before := trap.errors.size()
		var loaded := ResourceLoader.load(res_path, "GDScript", ResourceLoader.CACHE_MODE_REUSE)
		var script := loaded as GDScript
		var logged_err := trap.errors.size() > before
		if script == null or not script.can_instantiate() or logged_err:
			var detail := "failed to load or instantiate"
			if logged_err:
				detail = trap.errors[before]
			failed.append("%s: %s" % [res_path, detail])

	OS.remove_logger(trap)

	if not failed.is_empty():
		printerr("COMPILE_CHECK FAIL (%d/%d scripts)" % [failed.size(), checked])
		for line in failed.slice(0, 40):
			printerr("  " + line)
		quit(1)
		return

	print("COMPILE_CHECK OK (%d scripts)" % checked)
	quit(0)
