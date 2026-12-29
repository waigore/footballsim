class_name ProfileScenario
extends Node


const SCENARIOS := ["all-leagues-create", "busy-continue", "market-window", "match-watch",
	"goal-clip", "live"]
const EPOCHS := ["europe", "south_america"]
const BUSY_DUE := 40
const BUSY_WALK := 90
const MARKET_DAYS := 21
const CLIP_MAX_ROWS := 3
const FRAME_CAP_MS := ProfileScenarioHud.FRAME_CAP_MS

var game = null
var scenario := ""
var perf_hud := false
var enabled := false
var seed_value := 1200
var profile_epoch := "europe"

var save_dir := ""
var cache_dir := ""
var frames: Array = []
var worst_ms := 0.0
var over_cap := 0
var finished := false
var hud: ProfileScenarioHud = ProfileScenarioHud.new()
var runs: ProfileScenarioRuns = null


func parse(args: Array = OS.get_cmdline_user_args()) -> void:
	for a in args:
		if a.begins_with("--profile-scenario="):
			scenario = str(a.substr(19)).strip_edges()
			enabled = SCENARIOS.has(scenario)
			if not enabled:
				printerr("PROFILE unknown scenario '%s' (want %s)" % [
					scenario, ", ".join(PackedStringArray(SCENARIOS))])
		elif a.begins_with("--profile-seed="):
			seed_value = int(a.substr(15))
		elif a.begins_with("--profile-epoch="):
			var chosen := str(a.substr(16)).strip_edges()
			if EPOCHS.has(chosen):
				profile_epoch = chosen
			else:
				printerr("PROFILE unknown epoch '%s' (want %s)" % [
					chosen, ", ".join(PackedStringArray(EPOCHS))])
		elif a == "--perf-hud":
			perf_hud = true


func is_enabled() -> bool:
	return enabled


func scratch_save_dir() -> String:
	if save_dir == "":
		save_dir = "user://profile_%d_saves" % OS.get_process_id()
	return save_dir


func scratch_cache_dir() -> String:
	if cache_dir == "":
		cache_dir = "user://profile_%d_cache" % OS.get_process_id()
	return cache_dir


# gd-tools: no cover start
func apply_scratch() -> void:
	DirAccess.make_dir_recursive_absolute(scratch_save_dir())
	DirAccess.make_dir_recursive_absolute(scratch_cache_dir())
	LeagueSave.dir = scratch_save_dir()
	PLDatabase.cache_dir = scratch_cache_dir()
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func restore_scratch() -> void:
	LeagueSave.close()
	PLDatabase.reset()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR


func _ready() -> void:
	runs = ProfileScenarioRuns.new(self)
	if not enabled:
		return
	call_deferred("_run")


func _process(delta: float) -> void:
	if not enabled or finished:
		return
	frames.append(delta * 1000.0)
	worst_ms = maxf(worst_ms, delta * 1000.0)
	if delta * 1000.0 > FRAME_CAP_MS:
		over_cap += 1
	if perf_hud:
		hud.tick(delta, frames, worst_ms, over_cap)


func _run() -> void:
	for i in range(4):
		await get_tree().process_frame
	apply_scratch()
	_device_line()
	await runs.dispatch()
	hud.close()
	_print_frame_summary()
	restore_scratch()
	finished = true
	print("PROFILE scenario=%s done" % scenario)
	for i in range(3):
		await get_tree().process_frame
	get_tree().quit(0)


func marker(phase: String, edge: String, wall_ms: int, extra: Dictionary = {}) -> void:
	var parts := PackedStringArray(["PERF scenario=%s phase=%s edge=%s wall_ms=%d" % [
		scenario, phase, edge, wall_ms]])
	for key in extra:
		parts.append("%s=%s" % [key, extra[key]])
	print(" ".join(parts))


func _device_line() -> void:
	print("DEVICE model=%s os=%s renderer=%s cpus=%d scenario=%s seed=%d" % [
		OS.get_model_name(), OS.get_version(), RenderingServer.get_video_adapter_name(),
		OS.get_processor_count(), scenario, seed_value])


func _print_frame_summary() -> void:
	if frames.is_empty():
		print("PERF scenario=%s frames=0" % scenario)
		return
	var sorted_frames := frames.duplicate()
	sorted_frames.sort()
	var p95 := float(sorted_frames[int((sorted_frames.size() - 1) * 0.95)])
	print("PERF scenario=%s frames=%d p50_ms=%.2f p95_ms=%.2f worst_ms=%.2f over_cap=%d wall_ms=%.1f" % [
		scenario, frames.size(), float(sorted_frames[(sorted_frames.size() - 1) / 2]), p95,
		worst_ms, over_cap, ProfileScenarioHud.frames_seconds(frames) * 1000.0])
# gd-tools: no cover end
