extends GdToolsTest


var eng: Object = null
var trace: DebugMatchTrace = null
var truth := {}


func before_all() -> void:
	eng = MatchTraceConstraints.build(42001, "ENG-MUN1", "ENG-MCI1")
	trace = DebugMatchTrace.new()
	trace.follow(eng)
	eng.trace_frame.connect(func(tick: int) -> void:
		truth[str(tick)] = MatchTraceConstraints.sample(eng))
	MatchTraceConstraints.run(eng, 4200)


func after_all() -> void:
	trace.release()


func after_each() -> void:
	MatchTraceConstraints.clear()


func test_frames_match_the_engine_and_stay_on_the_grid() -> void:
	var frames := trace.frames()
	assert_eq(frames.size(), DebugMatchTrace.FRAME_CAP, "the ring holds 600 frames")
	var result := MatchTraceConstraints.audit("kinematics", {"frames": frames, "truth": truth})
	assert_true(bool(result["ok"]), "kinematics: %s" % str(MatchTraceConstraints.breaches()))
	var last: Dictionary = frames[-1]
	assert_eq(int(last["sim_tick"]) % MatchTrace.FRAME_EVERY, 0, "on the grid")
	assert_eq((last["ball"] as Array).size(), 7, "ball x y z vx vy vz owner")
	assert_eq((last["ref"] as Array).size(), 2, "referee")
	var row: Array = (last["players"] as Dictionary).values()[0]
	assert_eq(row.size(), 7, "player x y vx vy tx ty state")
	assert_true(row[6] is String, "state")


func test_the_action_ring_caps_at_one_thousand() -> void:
	assert_false(trace.actions.is_empty(), "the live run traced actions")
	var local := DebugMatchTrace.new()
	for i in range(DebugMatchTrace.ACTION_CAP + 5):
		local._on_entry({"seq": i, "sim_tick": i, "clock": 0.0, "kind": "pass"})
	assert_eq(local.actions.size(), DebugMatchTrace.ACTION_CAP, "capped")
	assert_eq(int(local.actions[0]["seq"]), 5, "oldest dropped first")
	local._on_frame(6)
	assert_eq(local.frame_count, 0, "no engine, no frame")


func test_queries_filter_by_window_type_and_player() -> void:
	var head := trace.head_clock()
	var all := trace.query({"window": 30.0, "limit": 5000})
	for entry in all["actions"]:
		assert_gte(float(entry["clock"]), head - 30.0 - 0.01, "inside the window")
	assert_eq((all["timeline"] as PackedStringArray).size(), (all["actions"] as Array).size(),
		"one line per action")
	assert_false(all.has("frames"), "frames only on request")
	var passes := trace.query({"window": 600.0, "types": ["pass"], "limit": 5000,
		"include": ["actions", "roster", "frames"]})
	assert_false((passes["actions"] as Array).is_empty(), "passes in ten minutes")
	for entry in passes["actions"]:
		assert_eq(str(entry["kind"]), "pass", "only passes")
	assert_true(passes.has("roster"), "roster on request")
	assert_false((passes["frames"] as Array).is_empty(), "frames on request")
	var who := int((passes["actions"] as Array)[0]["player"])
	var mine := trace.query({"window": 600.0, "player_id": who, "limit": 5000})
	for entry in mine["actions"]:
		assert_eq(int(entry["player"]), who, "only that player")
	var few := trace.query({"window": 600.0, "limit": 3})
	assert_eq((few["actions"] as Array).size(), 3, "limit keeps the newest")
	var ticks := trace.query({"since_clock": 0.0, "since_tick": 4000, "until_tick": 4100})
	for entry in ticks["actions"]:
		assert_between(int(entry["sim_tick"]), 4000, 4100, "tick window")


func test_export_carries_everything() -> void:
	var dump := trace.export_all()
	for key in ["meta", "roster", "actions", "timeline", "frames"]:
		assert_true(dump.has(key), "export has %s" % key)
	assert_eq(JSON.parse_string(JSON.stringify(dump["frames"][0]))["sim_tick"],
		float(dump["frames"][0]["sim_tick"]), "frames survive JSON")


func test_the_timeline_reads_as_play_by_play() -> void:
	var roster := {"7": {"team": 0, "team_short": "MUN", "number": 8, "name": "Fernandes"},
		"9": {"team": 0, "team_short": "MUN", "number": 10, "name": "Rashford"}}
	var line := DebugTraceFormat.line({"display_clock": "12:04", "kind": "pass",
		"variant": "through", "player": 7, "receiver": 9, "dist": 21.456, "pos": [40.0, 30.0]},
		roster)
	assert_eq(line, "12:04 pass (through) MUN #8 Fernandes to MUN #10 Rashford dist=21.46 @(40.0,30.0)",
		"one readable line")
	assert_eq(DebugTraceFormat.line({"display_clock": "1:00", "kind": "restart_set", "team": 0},
		roster), "1:00 restart_set MUN", "team fallback")
	assert_eq(DebugTraceFormat.team_of(1, roster), "team 1", "unknown team")
	assert_eq(DebugTraceFormat.name_of("x", roster), "", "non-id")
	assert_eq(DebugTraceFormat.name_of(99, roster), "", "unknown id")
	assert_eq(DebugTraceFormat._xy(Vector2(1, 2)), "(1.0,2.0)", "vector")
	assert_eq(DebugTraceFormat._xy("?"), "?", "other")


func test_release_and_rebind_switch_engines() -> void:
	var other: Object = MatchTraceConstraints.build(42002, "ENG-ARS1", "ENG-LIV1")
	var local := DebugMatchTrace.new()
	local.follow(other)
	assert_true(other.trace_enabled, "following turns tracing on")
	local.follow(other)
	assert_true(other.trace_fired.is_connected(local._on_entry), "idempotent")
	local.follow(null)
	assert_false(other.trace_enabled, "released")
	assert_false(other.trace_fired.is_connected(local._on_entry), "disconnected")
	assert_eq(local.actions.size(), 0, "cleared")
	assert_eq(local.head_clock(), 0.0, "no engine, no clock")
	assert_true(local.query()["actions"].is_empty(), "empty query")
