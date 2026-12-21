extends SceneTree

## Match-trace formal harness: play full seeded matches with tracing off and
## on, then audit zero perturbation, action-ledger parity and kinematics
## fidelity (frames recorded by DebugMatchTrace against engine samples).
##
##   godot --headless --path . --script res://tools/sim/match_trace.gd
##   godot --headless --path . --script res://tools/sim/match_trace.gd -- 4 31000
##   godot --headless --path . --script res://tools/sim/match_trace.gd -- 2 31000 ENG-ARS1 ENG-LIV1
##
## Args: [matches] [seed0] [home] [away]. Exits 1 on any breach.

const PAIRS := [["ENG-MUN1", "ENG-MCI1"], ["ENG-ARS1", "ENG-LIV1"], ["ENG-CHE1", "ENG-TOT1"]]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var wanted := int(args[0]) if args.size() > 0 else 3
	var seed0 := int(args[1]) if args.size() > 1 else 31000
	var failures := 0
	MatchTraceConstraints.clear()
	for i in range(wanted):
		var pair: Array = PAIRS[i % PAIRS.size()]
		if args.size() > 3:
			pair = [args[2], args[3]]
		var result := MatchTraceConstraints.pair(seed0 + i, str(pair[0]), str(pair[1]))
		var frames := _kinematics(seed0 + i, str(pair[0]), str(pair[1]))
		var ok: bool = bool(result["perturbation"]["ok"]) and bool(result["ledger"]["ok"]) \
			and bool(frames["audit"]["ok"])
		print("  %s v %s  seed %d  entries %d  frames %d  %s  %s" % [pair[0], pair[1], seed0 + i,
			int(result["entries"]), int(frames["frames"]), "full time" if bool(result["finished"]) else "unfinished",
			"ok" if ok else "BREACH"])
		if not ok:
			failures += 1
	for row in MatchTraceConstraints.breaches():
		print("  BREACH %s" % JSON.stringify(row))
	print("Match trace: %d of %d matches clean" % [wanted - failures, wanted])
	quit(1 if failures > 0 else 0)


func _kinematics(seed_in: int, home: String, away: String) -> Dictionary:
	var eng: Object = MatchTraceConstraints.build(seed_in, home, away)
	var trace := DebugMatchTrace.new()
	var truth := {}
	var recorded: Array = []
	trace.follow(eng)
	eng.trace_frame.connect(func(tick: int) -> void:
		truth[str(tick)] = MatchTraceConstraints.sample(eng))
	var guard := 0
	while eng.phase != "full_time" and guard < MatchTraceConstraints.MAX_TICKS:
		if eng.phase == "half_time":
			eng.begin_second_half()
		eng.tick()
		guard += 1
		if trace.frame_count == DebugMatchTrace.FRAME_CAP:
			recorded.append_array(trace.frames())
			trace.frame_count = 0
	recorded.append_array(trace.frames())
	trace.release()
	return {"frames": recorded.size(),
		"audit": MatchTraceConstraints.audit("kinematics", {"frames": recorded, "truth": truth})}
