extends GdToolsTest


const PLANT_PATH := "res://data/match_trace_plants.json"
const FUZZ_SEEDS := [41001, 41002, 41003]
const FUZZ_TICKS := 2400


func after_each() -> void:
	MatchTraceConstraints.assert_on_breach = false
	MatchTraceConstraints.clear()


func test_the_plants_are_caught_and_the_control_passes() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLANT_PATH))
	assert_true(parsed is Dictionary, "the match trace plant corpus did not parse")
	var controls := 0
	for raw in (parsed as Dictionary).get("plants", []):
		var plant: Dictionary = raw
		var result: Dictionary = MatchTraceConstraints.audit(str(plant["scope"]),
			plant.get("overrides", {}))
		if bool(plant.get("miss", false)):
			controls += 1
			assert_true(bool(result["ok"]), "the control %s was caught" % str(plant["name"]))
			continue
		assert_false(bool(result["ok"]), "the plant %s was not caught" % str(plant["name"]))
		var ids: Array = []
		for row in result.get("breaches", []):
			ids.append(str((row as Dictionary).get("id", "")))
		for expected in plant["expected"]:
			assert_true(ids.has(str(expected)), "the plant %s did not report %s"
				% [str(plant["name"]), str(expected)])
	assert_gte(controls, 1, "the corpus has no control plant")


func test_an_unknown_scope_is_refused() -> void:
	var result := MatchTraceConstraints.audit("nope", {})
	assert_false(bool(result["ok"]), "unknown scope")
	assert_eq(str(result["reason"]), "unknown_scope", "reason")


func test_seeded_run_pairs_never_perturb_and_reconcile_the_ledger() -> void:
	for seed_in in FUZZ_SEEDS:
		var result := MatchTraceConstraints.pair(seed_in, "ENG-MUN1", "ENG-MCI1", FUZZ_TICKS)
		assert_true(bool(result["perturbation"]["ok"]), "seed %d perturbed: %s"
			% [seed_in, str(MatchTraceConstraints.breaches())])
		assert_true(bool(result["ledger"]["ok"]), "seed %d ledger: %s"
			% [seed_in, str(MatchTraceConstraints.breaches())])
		assert_gt(int(result["entries"]), 20, "seed %d traced actions" % seed_in)
	assert_true(MatchTraceConstraints.breaches().is_empty(), "no breach logged")


func test_tracing_off_emits_nothing() -> void:
	var eng: Object = MatchTraceConstraints.build(41010, "ENG-ARS1", "ENG-LIV1")
	var fired: Array = [0]
	eng.trace_fired.connect(func(_entry: Dictionary) -> void: fired[0] += 1)
	eng.trace_frame.connect(func(_tick: int) -> void: fired[0] += 1)
	MatchTraceConstraints.run(eng, 1200)
	assert_false(eng.trace_enabled, "off by default")
	assert_eq(int(fired[0]), 0, "no entries or frames while off")
	assert_eq(int(eng.trace_seq), 0, "no sequence spent")


func test_entries_carry_the_clock_and_a_rounded_payload() -> void:
	var eng: Object = MatchTraceConstraints.build(41011, "ENG-MUN1", "ENG-MCI1")
	var entries: Array = []
	eng.trace_enabled = true
	eng.trace_fired.connect(func(entry: Dictionary) -> void: entries.append(entry))
	MatchTraceConstraints.run(eng, 10800)
	var kinds := {}
	for entry in entries:
		kinds[str(entry["kind"])] = true
		for key in ["seq", "sim_tick", "clock", "display_clock", "half", "phase", "kind"]:
			assert_true(entry.has(key), "%s lacks %s" % [str(entry["kind"]), key])
	for kind in ["pass", "claim", "dribble", "tackle", "out_of_play"]:
		assert_true(kinds.has(kind), "a %s entry was traced" % kind)
	var pass_entry: Dictionary = {}
	for entry in entries:
		if str(entry["kind"]) == "pass":
			pass_entry = entry
			break
	assert_true(pass_entry["from"] is Array, "vectors become arrays")
	assert_eq(float(pass_entry["dist"]), snappedf(float(pass_entry["dist"]), 0.01), "rounded")


func test_meta_and_roster_describe_the_match() -> void:
	var eng: Object = MatchTraceConstraints.build(41012, "ENG-MUN1", "ENG-MCI1")
	var meta := MatchTrace.meta(eng)
	assert_eq(str(meta["home_id"]), "ENG-MUN1", "home")
	assert_eq(int(meta["frame_every_ticks"]), MatchTrace.FRAME_EVERY, "frame grid")
	assert_eq((meta["attacking_dir"] as Array).size(), 2, "both directions")
	var roster := MatchTrace.roster(eng)
	assert_eq(roster.size(), (eng.players as Array).size(), "every player")
	var first: Dictionary = roster.values()[0]
	for key in ["key", "name", "team", "team_short", "number", "role", "is_gk", "attrs"]:
		assert_true(first.has(key), "roster lacks %s" % key)
	var state := MatchTrace.player_state(eng.players[0])
	assert_true(state["pos"] is Array, "state positions are arrays")


func test_restart_events_map_to_restart_set() -> void:
	var fields := MatchTrace.from_event({"type": "corner", "id": 4, "clock": 10.0,
		"player": "A", "player_id": 7, "team": 1})
	assert_eq(str(fields["variant"]), "corner", "variant")
	assert_eq(int(fields["event_id"]), 4, "event id")
	assert_eq(int(fields["player"]), 7, "player is the id")
	assert_eq(str(fields["player_name"]), "A", "name kept")
	assert_false(fields.has("clock"), "clock comes from the entry")
	assert_eq(MatchTrace.event_kind("corner"), "restart_set", "restart")
	assert_eq(MatchTrace.event_kind("foul"), "foul", "plain events keep their kind")
	assert_false(MatchTrace.traced_event("shot"), "shots trace at the source")
	assert_eq(MatchTrace.pid(null), -1, "null player")
	assert_eq(MatchTrace.clean({"a": [Vector2(1.234, 2.0), 0.456]}),
		{"a": [[1.23, 2.0], 0.46]}, "nested clean")
