extends SceneTree

## Headless Tier-2 UI playtesting robot (#2239).
##   godot --headless --path . --script res://tools/e2e/ui_playtest.gd
##   godot --headless --path . --script res://tools/e2e/ui_playtest.gd -- \
##     --viewport=desktop --seed=1400 --fail-file=.gd-tools/ui-playtest-failures.json

const MAIN_SCENE := "res://scenes/main.tscn"
const DEFAULT_WALL_BUDGET_SEC := 900.0
const DEFAULT_FAIL_FILE := ".gd-tools/ui-playtest-failures.json"

const VIEWPORTS := [
	{"name": "desktop", "w": 1600, "h": 900, "touch": false, "seed": 1400},
	{"name": "phone_landscape", "w": 913, "h": 411, "touch": true, "seed": 1401},
	{"name": "phone_portrait", "w": 411, "h": 914, "touch": true, "seed": 1402},
]

var started_msec := 0
var wall_budget_sec := DEFAULT_WALL_BUDGET_SEC
var fail_file := DEFAULT_FAIL_FILE
var only_viewport := ""
var only_screens: Dictionary = {}
var diff_local := false
var seed_override := -1
var scratch: E2EScratch = null
var gate: E2ERuntimeGate = null
var prefs_path := ""
var scene: Node = null


func _init() -> void:
	started_msec = Time.get_ticks_msec()
	_parse_args()
	gate = E2ERuntimeGate.new()
	gate.attach("ui-playtest")
	_setup_scratch()
	call_deferred("_run")


func _parse_args() -> void:
	var env_wall := OS.get_environment("UI_PLAYTEST_WALL")
	if not env_wall.is_empty() and env_wall.is_valid_float():
		wall_budget_sec = maxf(float(env_wall), 10.0)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--viewport="):
			only_viewport = arg.substr(11).strip_edges()
		elif arg.begins_with("--screens="):
			only_screens.clear()
			for tok in arg.substr(10).split(","):
				var sid := tok.strip_edges()
				if not sid.is_empty() and sid != "*":
					only_screens[sid] = true
		elif arg == "--diff-local":
			diff_local = true
		elif arg.begins_with("--seed="):
			seed_override = int(arg.substr(7))
		elif arg.begins_with("--fail-file="):
			fail_file = arg.substr(12).strip_edges()


func _setup_scratch() -> void:
	scratch = E2EScratch.new()
	scratch.setup("ui-playtest", true, false)
	prefs_path = scratch.prefs_path


func _use_viewport_save_dir(vp_name: String) -> void:
	LeagueSave.close()
	LeagueSave.dir = scratch.new_save_dir(vp_name)


func _run() -> void:
	var cat := UiRobotAudit.load_screens_yaml()
	var off_main := UiRobotAudit.load_coverage_yaml()
	var baseline := UiRobotAudit.load_known_findings()

	scene = load(MAIN_SCENE).instantiate()
	root.add_child(scene)
	for i in range(4):
		await process_frame
	if scene.get("menus") != null and scene.menus.shell != null:
		scene.menus.shell.prefs_path = prefs_path
	UiTypography.set_audit(true)

	var driver := UiRobotDriver.new(self, scene)
	var deadline := started_msec + int(wall_budget_sec * 1000.0)
	var all_findings: Array = []
	var all_visited: Dictionary = {}

	for vp in VIEWPORTS:
		if not only_viewport.is_empty() and str(vp["name"]) != only_viewport:
			continue
		if Time.get_ticks_msec() >= deadline:
			all_findings.append(UiRobotAudit.make_finding(
				"wall-budget", "wall_budget", str(vp["name"]),
				"wall budget %.0fs exceeded before viewport %s" % [wall_budget_sec, str(vp["name"])],
				str(vp["name"]), int(vp["seed"])))
			break
		var s: int = seed_override if seed_override >= 0 else int(vp["seed"])
		_use_viewport_save_dir(str(vp["name"]))
		var vp_res := await driver.set_viewport(str(vp["name"]), int(vp["w"]), int(vp["h"]),
			bool(vp["touch"]), s)
		if not bool(vp_res.get("ok", false)):
			all_findings.append(UiRobotAudit.make_finding(
				"viewport", "viewport_orientation", str(vp["name"]),
				str(vp_res.get("detail", "orientation mismatch")),
				str(vp["name"]), s))
			continue
		var route := UiRobotRouteOffMain.new(driver, cat["script_to_ids"], deadline,
			only_screens, scratch)
		if only_screens.is_empty():
			await route.run_full_route()
		else:
			await route.run_scoped_main()
		await route.run_off_main()
		for k in route.visited.keys():
			all_visited[k] = true
		all_findings.append_array(route.findings)
		print("UI_ROBOT viewport=%s seed=%d visited=%d findings=%d wall=%.1fs" % [
			str(vp["name"]), s, route.visited.size(), route.findings.size(),
			float(Time.get_ticks_msec() - started_msec) / 1000.0])

	if only_screens.is_empty():
		var cov_findings := UiRobotAudit.reconcile_coverage(cat["ids"], all_visited, off_main)
		all_findings.append_array(cov_findings)
	else:
		var filtered: Array = []
		for f in all_findings:
			var fsid := str(f.get("screen_id", ""))
			if fsid.is_empty() or fsid == "wall-budget" or fsid == "viewport" or only_screens.has(fsid):
				filtered.append(f)
		all_findings = filtered

	var reconciled := UiRobotAudit.reconcile_baseline(all_findings, baseline, "robot")
	var failures: Array = []
	failures.append_array(reconciled["new_findings"])
	if diff_local:
		var stale_count: int = (reconciled["stale_baseline"] as Array).size()
		if stale_count > 0:
			print("UI_ROBOT WARN stale_baseline=%d" % stale_count)
	else:
		failures.append_array(reconciled["stale_baseline"])

	var elapsed := float(Time.get_ticks_msec() - started_msec) / 1000.0
	if elapsed > wall_budget_sec:
		failures.append(UiRobotAudit.make_finding(
			"wall-budget", "wall_budget", "total",
			"elapsed %.1fs exceeded budget %.1fs" % [elapsed, wall_budget_sec]))
	for f in failures:
		UiRobotAuditReport.finish_playtest(f)

	if scene != null and is_instance_valid(scene):
		scene.queue_free()
		await process_frame
	if not gate.check("finished"):
		var runtime_errors := gate.unexpected()
		var summary := "unexpected runtime error"
		if not runtime_errors.is_empty():
			summary = "%s:%d: %s" % [
				str(runtime_errors[0].get("file", "?")), int(runtime_errors[0].get("line", 0)),
				str(runtime_errors[0].get("message", ""))]
		failures.append(UiRobotAudit.make_finding(
			"runtime-gate", "runtime_error", "total", summary))
	_cleanup_scratch()
	if not failures.is_empty():
		_write_failures(failures)
		printerr("UI_ROBOT FAIL count=%d visited=%d/%d wall=%.1fs" % [
			failures.size(), all_visited.size(), cat["ids"].size(), elapsed])
		for f in failures:
			for line in UiRobotAuditReport.console_lines(f):
				printerr(line)
		quit(1)
		return

	print("UI_ROBOT OK visited=%d/%d findings=0 wall=%.1fs" % [
		all_visited.size(), cat["ids"].size(), elapsed])
	quit(0)


func _write_failures(failures: Array) -> void:
	var dir := fail_file.get_base_dir()
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var f := FileAccess.open(fail_file, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(failures, "  "))
		f.close()


func _cleanup_scratch() -> void:
	LeagueSave.close()
	scratch.cleanup()
	gate.detach()
