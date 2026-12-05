extends SceneTree


const WINDOWS := [
	{"formation": "4-2-3-1", "line": 0.5, "press": 0.5, "width": 0.5},
	{"formation": "4-3-3", "line": 0.7, "press": 0.7, "width": 0.6},
	{"formation": "4-4-2", "line": 0.3, "press": 0.4, "width": 0.5},
	{"formation": "3-5-2", "line": 0.5, "press": 0.6, "width": 0.7},
	{"formation": "5-3-2", "line": 0.2, "press": 0.3, "width": 0.4},
	{"formation": "3-4-3", "line": 0.6, "press": 0.5, "width": 0.8},
	{"formation": "4-1-4-1", "line": 0.4, "press": 0.6, "width": 0.3},
	{"formation": "4-2-3-1", "line": 0.8, "press": 0.8, "width": 0.6},
]

const SEED0 := 9100
const STRIDE := 17
const SIM_SECONDS := 240.0
const DT := 1.0 / 60.0


func _init() -> void:
	var index := -1
	var out := ""
	for i in range(OS.get_cmdline_user_args().size()):
		if OS.get_cmdline_user_args()[i] == "--out":
			out = OS.get_cmdline_user_args()[i + 1]
		if OS.get_cmdline_user_args()[i] == "--window":
			index = int(OS.get_cmdline_user_args()[i + 1])
	var result := run(index)
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(result))
		f.close()
	print("MOVEMENT_WINDOW " + JSON.stringify(result))
	quit()


func run(index: int) -> Dictionary:
	if index < 0:
		var all: Array = []
		for i in WINDOWS.size():
			all.append(run(i))
		return aggregate(all)
	return one(index)


func one(index: int) -> Dictionary:
	var spec: Dictionary = WINDOWS[index]
	var seed_in: int = SEED0 + STRIDE * index
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.verbose = false
	eng.record_trails = false
	MatchManagerTactics.apply(eng.manager, 0, {"formation": str(spec["formation"])}, "eval")
	MatchManagerTactics.apply(eng.manager, 1, {"formation": str(spec["formation"])}, "eval")
	for t in range(2):
		var style: Dictionary = eng.live_style[t].duplicate(true)
		style["line"] = float(spec["line"])
		style["press"] = float(spec["press"])
		style["width"] = float(spec["width"])
		eng.live_style[t] = style
	MatchMovementConstraints.enabled = true
	MatchMovementConstraints.assert_on_breach = false
	var meter := MatchMovementMetrics.new()
	meter.reset()
	var ticks := int(SIM_SECONDS / DT)
	var guard := 0
	while ticks > 0 and eng.phase != "full_time" and guard < 60 * 60 * 200:
		if eng.phase == "half_time":
			eng.begin_second_half()
		eng.tick()
		meter.sample(eng)
		ticks -= 1
		guard += 1
	var metrics: Dictionary = meter.summary(bool(MatchMovementConstraints.audit_last().get("ok", true)))
	metrics["seed"] = seed_in
	metrics["formation"] = str(spec["formation"])
	metrics["shots"] = int(eng.stats[0]["shots"]) + int(eng.stats[1]["shots"])
	metrics["xg"] = float(eng.stats[0]["xg"]) + float(eng.stats[1]["xg"])
	metrics["offsides"] = int(eng.stats[0]["offsides"]) + int(eng.stats[1]["offsides"])
	metrics["minutes"] = (SIM_SECONDS - float(ticks) * DT) / 60.0
	var stamina := 0.0
	var bodies := 0
	for p in eng.players:
		if not p.is_gk:
			stamina += float(p.stamina)
			bodies += 1
	metrics["end_stamina"] = stamina / maxf(1.0, bodies)
	return metrics


func aggregate(windows: Array) -> Dictionary:
	var agg := {
		"windows": windows.size(),
		"hard_ok": true,
		"width_oop_avg": 0.0, "block_len_avg": 0.0, "coupling_ok": 1.0,
		"runs_per_10min": 0.0, "active_runner_share": 0.0, "rest_defence_share": 1.0,
		"shots_per_game": 0.0, "xg_per_game": 0.0, "offsides_per_game": 0.0,
		"end_stamina_avg": 0.0, "run_to_pass": 0.0,
	}
	var n := maxf(1.0, float(windows.size()))
	for raw in windows:
		var w: Dictionary = raw
		agg["width_oop_avg"] = float(agg["width_oop_avg"]) + float(w.get("width_oop_avg", 0.0))
		agg["block_len_avg"] = float(agg["block_len_avg"]) + float(w.get("block_len_avg", 0.0))
		agg["coupling_ok"] = minf(float(agg["coupling_ok"]), float(w.get("coupling_ok", 1.0)))
		agg["runs_per_10min"] = float(agg["runs_per_10min"]) + float(w.get("runs_per_10min", 0.0))
		agg["active_runner_share"] = float(agg["active_runner_share"]) + float(w.get("active_runner_share", 0.0))
		agg["rest_defence_share"] = minf(float(agg["rest_defence_share"]), float(w.get("rest_defence_share", 1.0)))
		agg["shots_per_game"] = float(agg["shots_per_game"]) + float(w.get("shots", 0.0))
		agg["xg_per_game"] = float(agg["xg_per_game"]) + float(w.get("xg", 0.0))
		agg["offsides_per_game"] = float(agg["offsides_per_game"]) + float(w.get("offsides", 0.0))
		agg["end_stamina_avg"] = float(agg["end_stamina_avg"]) + float(w.get("end_stamina", 0.0))
		agg["run_to_pass"] = float(agg["run_to_pass"]) + float(w.get("run_to_pass", 0.0))
		agg["hard_ok"] = bool(agg["hard_ok"]) and bool(w.get("hard_ok", true))
	for key in ["width_oop_avg", "block_len_avg", "runs_per_10min", "active_runner_share",
			"shots_per_game", "xg_per_game", "offsides_per_game", "end_stamina_avg", "run_to_pass"]:
		agg[key] = float(agg[key]) / n
	return agg
