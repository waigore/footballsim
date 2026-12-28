extends GdToolsTest


func before_all() -> void:
	SubstitutionsConstraints.assert_on_breach = false


func after_all() -> void:
	SubstitutionsConstraints.assert_on_breach = true


func _outfield(eng, t: int, skip: Array = []):
	for p in eng.players:
		if p.team == t and not p.is_gk and not p.sent_off and p.id < 200 \
				and not skip.has(p.id):
			return p
	return null


func _events(eng, kind: String) -> Array:
	var out: Array = []
	for e in eng.events:
		if str(e.get("type", "")) == kind:
			out.append(e)
	return out


func _at_stoppage(seed_in: int, clock_in: float = 3000.0) -> MatchEngine:
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1",
		Callable(CommentaryRender, "render"))
	eng.phase = "restart"
	eng.clock = clock_in
	eng.stoppage_seq = 5
	return eng


func _conditioned(bench: Array, wanted: String, for_gk: bool, appeared: Dictionary,
		conditions: Dictionary) -> Dictionary:
	return SubstitutionPicker.pick(bench, wanted, for_gk, appeared, conditions)


func test_the_left_wing_back_joins_the_left_back_group() -> void:
	assert_eq(SubstitutionPicker.role_family("LWB"), "LB",
		"a left wing-back is not read as a left back")
	assert_eq(SubstitutionPicker.role_family("RWB"), "RB",
		"a right wing-back is not read as a right back")


func test_the_bench_pick_reads_condition_adjusted_overall() -> void:
	var bench := [
		{"id": "a", "name": "A", "role": "CB", "number": 5, "ovr": 80},
		{"id": "b", "name": "B", "role": "CB", "number": 4, "ovr": 78},
		{"id": "c", "name": "C", "role": "ST", "number": 9, "ovr": 90},
	]
	var conditions := {"a": 0.30, "b": 1.0, "c": 1.0}
	var chosen: Dictionary = _conditioned(bench, "CB", false, {}, conditions)
	assert_eq(str(chosen["player"]["id"]), "b",
		"a knackered higher-rated defender beat the carrying condition")
	assert_almost_eq(float(chosen["score"]), 78.0, 0.001, "the picker lost the score")
	var fallback: Dictionary = _conditioned(bench, "LW", false, {}, conditions)
	assert_eq(str(fallback["player"]["id"]), "c", "the missing group did not fall back to the best body")
	assert_false(bool(fallback["family_matched"]), "the fallback claimed a group match")


func test_the_bench_pick_breaks_ties_by_shirt_number() -> void:
	var bench := [
		{"id": "high", "name": "High", "role": "CB", "number": 9, "ovr": 80},
		{"id": "low", "name": "Low", "role": "CB", "number": 3, "ovr": 80},
	]
	var chosen: Dictionary = _conditioned(bench, "CB", false, {}, {})
	assert_eq(str(chosen["player"]["id"]), "low", "the tie ignored the shirt number")


func test_nobody_who_already_appeared_comes_back_on() -> void:
	var eng := _at_stoppage(201)
	var first = _outfield(eng, 0)
	var brought := eng._bring_on(0, first, false, false, {})
	assert_true(brought, "the first change was refused")
	var named := eng._appeared_keys(0)
	var second: Dictionary = eng._pick_bench(0, first.role, false)
	assert_true(named.has(str(second.get("id", ""))) == false,
		"a body who already appeared was offered again")


func test_an_open_play_knock_spends_its_own_window() -> void:
	var eng := _at_stoppage(202)
	eng.phase = "play"
	eng.out_of_play = false
	var first = _outfield(eng, 0)
	eng._injure(first, "fatigue")
	assert_eq(int(eng.teams[0]["windows_used"]), 1, "the first knock spent no window")
	assert_eq(int(eng.stoppage_seq), 6, "the first knock did not start a stoppage")
	var second = _outfield(eng, 0, [first.id])
	eng._injure(second, "fatigue")
	assert_eq(int(eng.teams[0]["windows_used"]), 2, "the second knock reused a stoppage")


func test_an_injury_replacement_logs_one_injury_and_one_change() -> void:
	var eng := _at_stoppage(203)
	var hurt = _outfield(eng, 0)
	var hurt_name: String = hurt.name
	eng._injure(hurt)
	assert_eq(_events(eng, "injury").size(), 1, "the knock wrote more than one injury line")
	assert_eq(_events(eng, "substitution").size(), 1, "the replacement wrote no change line")
	var injury: Dictionary = _events(eng, "injury")[0]
	assert_eq(str(injury.get("reason", "")), "replaced", "the injury line lost its reason")
	var change: Dictionary = _events(eng, "substitution")[0]
	assert_eq(str(change.get("reason", "")), "injury", "the change line lost the injury reason")
	assert_true(str(change.get("text", "")).find(hurt_name) >= 0,
		"the change line does not name the injured player")
	assert_true(str(change.get("text", "")).find(str(change.get("player", ""))) >= 0,
		"the change line does not name the replacement")
	assert_eq(int(eng.teams[0]["subs_made"]), 1, "the change was not counted")
	assert_eq(int(eng.teams[0]["windows_used"]), 1, "the change spent no window")


func test_a_windowless_injury_plays_short_with_the_real_reason() -> void:
	var eng := _at_stoppage(204)
	eng.teams[0]["windows_used"] = 3
	eng.teams[0]["window_token"] = 4
	var hurt = _outfield(eng, 0)
	eng._injure(hurt)
	assert_true(hurt.sent_off, "the injured player stayed on with no window left")
	assert_eq(int(eng.teams[0]["subs_made"]), 0, "a refused change was charged")
	assert_eq(_events(eng, "injury").size(), 1, "the knock repeated its line")
	var line: Dictionary = _events(eng, "injury")[0]
	assert_eq(str(line.get("reason", "")), "no_window", "the line named the wrong reason")
	assert_eq(int(line.get("headcount", 0)), 10, "the line carries the wrong headcount")
	var lower := str(line.get("text", "")).to_lower()
	assert_true(lower.find("stoppage") >= 0 or lower.find("window") >= 0,
		"the line does not say the stoppages are used up")


func test_a_changeless_injury_plays_short_with_the_real_reason() -> void:
	var eng := _at_stoppage(205)
	eng.teams[0]["subs_left"] = 0
	eng.teams[0]["subs_made"] = 5
	var hurt = _outfield(eng, 0)
	eng._injure(hurt)
	assert_true(hurt.sent_off, "the injured player stayed on with no change left")
	assert_eq(_events(eng, "injury").size(), 1, "the knock repeated its line")
	var line: Dictionary = _events(eng, "injury")[0]
	assert_eq(str(line.get("reason", "")), "no_change", "the line named the wrong reason")
	assert_true(str(line.get("text", "")).find("change") >= 0,
		"the line does not say the changes are used up")


func test_an_injured_keeper_uses_the_bench_keeper_without_a_window() -> void:
	var eng := _at_stoppage(206)
	var bench: Dictionary = eng._bench_keeper(0)
	assert_false(bench.is_empty(), "the squad has no bench keeper")
	var keeper = eng._gk_of(0)
	eng._injure(keeper, "foul")
	assert_eq(int(eng.teams[0]["subs_made"]), 1, "the keeper change was not counted")
	assert_eq(int(eng.teams[0]["windows_used"]), 0, "the keeper change spent a window")
	var now = eng._gk_of(0)
	assert_not_null(now, "the goal was left empty")
	assert_eq(str(now.key), str(bench["id"]), "the bench keeper did not take the gloves")


func test_an_injured_keeper_with_no_bench_keeper_falls_to_the_stand_in() -> void:
	var eng := _at_stoppage(207)
	var data: Dictionary = eng.teams[0]["data"].duplicate(true)
	var bench: Array = []
	for b in data["bench"]:
		if str(b.get("role", "")) != "GK":
			bench.append(b)
	data["bench"] = bench
	eng.teams[0]["data"] = data
	eng.teams[0]["subs_left"] = 0
	var keeper = eng._gk_of(0)
	eng._injure(keeper, "foul")
	assert_true(keeper.sent_off, "the injured keeper stayed in the squad")
	assert_eq(int(eng.teams[0]["subs_made"]), 0, "a stand-in cover spent a change")
	assert_eq(int(eng.teams[0]["windows_used"]), 0, "a stand-in cover spent a window")
	assert_true(eng._cover_goal(0), "the goal was left unguarded")
	assert_not_null(eng._gk_of(0), "no stand-in reached the gloves")


func test_the_foul_injury_names_the_victim() -> void:
	var eng := _at_stoppage(208)
	var victim = _outfield(eng, 0)
	eng._injure(victim, "foul")
	var lines := _events(eng, "injury")
	assert_eq(lines.size(), 1, "the foul injury wrote no line")
	assert_eq(str(lines[0].get("player_key", "")), str(victim.key),
		"a foul injury hit someone other than the victim")


func test_a_fatigue_roll_knocks_only_in_open_play() -> void:
	var eng := _at_stoppage(210)
	var seed := _fatigue_seed()
	eng.phase = "restart"
	eng.out_of_play = true
	eng.injury_timer = 0.0
	eng.rng.seed = seed
	var before: int = int(eng.stats[0]["injuries"])
	eng._tick_injuries(0.0)
	assert_eq(int(eng.stats[0]["injuries"]), before, "a closed-play roll knocked a player")
	eng.phase = "play"
	eng.out_of_play = false
	eng.injury_timer = 0.0
	eng.rng.seed = seed
	eng._tick_injuries(0.0)
	assert_eq(int(eng.stats[0]["injuries"]), before + 1, "an open-play roll made no knock")


func _fatigue_seed() -> int:
	var probe := RandomNumberGenerator.new()
	for seed in range(1, 5000):
		probe.seed = seed
		if probe.randf() < 0.006 and probe.randf() < 0.20:
			return seed
	assert_true(false, "no seed rolled a fatigue knock")
	return 1


func test_the_fatigue_pick_tie_breaks_on_distance_and_skips_celebrating() -> void:
	var eng := _at_stoppage(211)
	var near = _outfield(eng, 0)
	var far = _outfield(eng, 0, [near.id])
	for q in eng.players:
		if q.team == 0 and not q.is_gk:
			q.stamina = 0.9
	near.stamina = 0.5
	far.stamina = 0.5
	near.pos = eng.to_world(0, near.base)
	far.pos = eng.to_world(0, far.base) + Vector2(0.0, 6.0)
	assert_eq(eng._most_tired_outfield(0).id, far.id,
		"a stamina tie ignored the travelled distance")
	far.celebrate = 2.0
	assert_eq(eng._most_tired_outfield(0).id, near.id,
		"a celebrating player was still considered for fatigue")


func test_the_hud_card_marks_an_injury_change() -> void:
	var eng := _at_stoppage(209)
	var hurt = _outfield(eng, 0)
	eng._injure(hurt)
	var hud := HudManagers.new(Color.BLACK, Color.WHITE, Color.WHITE, Color.GRAY)
	var game := {"paused": false}
	hud.tick(0.016, eng, game)
	assert_true(hud.visible(), "the change card did not show")
	hud.card = _events(eng, "substitution")[0].duplicate(true)
	assert_eq(HudManagersCopy.heading(hud.card), "INJURY CHANGE",
		"the card does not mark an injury change")
	var rows: Array = HudManagersCopy.lines(hud.card, eng)
	assert_true(str(rows[0]).to_lower().find("injur") >= 0,
		"the card text hides the injury")
