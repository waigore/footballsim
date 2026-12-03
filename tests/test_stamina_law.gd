extends GdToolsTest


const PLANT_PATH := "res://data/stamina_plants.json"
var SAVE_DIR := TestScratch.dir("saves_test_stamina_965")
var CACHE_DIR := TestScratch.dir("cache_test_stamina_965")
const SEED := 9650

var season: LeagueSeason = null


func before_all() -> void:
	StaminaConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = LeagueSeason.create("Stamina Season", "generated", "fixture_days", SEED)


func after_all() -> void:
	if season != null:
		season.close()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	SeasonCondition.reset_all()
	LeagueSeason.active = null


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func before_each() -> void:
	PLDatabase.execute("DELETE FROM player_condition;")


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _clean_record(scope: String) -> Dictionary:
	match scope:
		"tick":
			return {"phase": "play", "before": 0.72, "after": 0.68, "stamina": 0.68,
				"condition": 0.8}
		"start":
			return {"carried": 0.63, "start": 0.63, "is_sub": false, "entered": 0.0}
		"drain":
			return {"sta": 70.0, "intensity": 0.5, "venue": "neutral"}
		"read":
			return {"stamina": 0.6}
		"carry":
			return {"end_stamina": 0.58, "condition": 0.58, "day_raised": 0.0}
		"select":
			return {"picked_condition": 0.8, "passed_condition": 0.7,
				"picked_ovr": 80.0, "passed_ovr": 80.0, "short": false}
		"law":
			return {"start": 1.0, "sta": 70.0, "minutes": 90.0}
	return {}


func _probe(name: String) -> void:
	var spec := TestPlants.plant(PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	var scope := TestPlants.scope(spec, "tick")
	var clean := StaminaConstraints.audit(scope, _clean_record(scope))
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean state already reported %s" % raw_id)
	var state := _clean_record(scope)
	for key in TestPlants.overrides(spec):
		state[key] = TestPlants.overrides(spec)[key]
	var after := StaminaConstraints.audit(scope, state)
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])


func test_the_clean_registry_reads_eight_predicates() -> void:
	var counts := StaminaConstraints.registry_counts()
	assert_eq(int(counts["total"]), 8, "the registry should hold eight predicates")
	assert_eq(int(counts["checked"]), 8, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(StaminaConstraints.checked_ids().size(), 8, "eight predicates run at the oracle")


func test_an_unknown_scope_fails_closed() -> void:
	var report := StaminaConstraints.audit("moon", _clean_record("tick"))
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_every_plant_trips_its_predicate() -> void:
	for name in ["bounds_below_floor", "monotone_rises_in_play", "half_time_over_topped",
			"drain_breaks_the_law", "carry_drift", "select_passes_fresher",
			"select_starts_below_floor", "law_auto_diverges"]:
		_probe(name)


func test_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		if TestPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe(str(controls[0]))


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/stamina_constraints.json"))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not StaminaConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_the_drain_law_matches_the_engine_and_the_attr_helper() -> void:
	var fit := _stub({"sta": 95, "pac": 80, "phy": 90})
	var weak := _stub({"sta": 12, "pac": 80, "phy": 40})
	var speed := Attrs.max_speed(fit)
	var strong_drain := Attrs.stamina_drain(fit, speed, 1.0)
	var weak_drain := Attrs.stamina_drain(weak, speed, 1.0)
	assert_almost_eq(Attrs.stamina_factor(fit), 1.30 - 0.95 * 0.50, 0.001,
		"a STA 95 body does not carry the fast factor")
	assert_almost_eq(Attrs.stamina_factor(weak), 1.30 - 0.12 * 0.50, 0.001,
		"a STA 12 body does not carry the slow factor")
	assert_lt(strong_drain, weak_drain, "a fitter body drained faster than a weak one")
	assert_almost_eq(Attrs.stamina_drain(weak, speed, 1.0), weak_drain, 0.000001)


func test_the_move_scale_falls_with_stamina() -> void:
	assert_almost_eq(Attrs.stamina_move_scale(1.0), 1.0, 0.0001, "a fresh body moved at a cap")
	assert_almost_eq(Attrs.stamina_move_scale(0.0), 0.70, 0.0001, "an empty body kept its speed")
	assert_gt(Attrs.stamina_move_scale(0.75), Attrs.stamina_move_scale(0.4),
		"a fresher body did not move faster")


func test_an_exerted_span_separates_a_static_body_from_a_runner() -> void:
	var eng := MatchEngine.new(4242, "ENG-MUN1", "ENG-MCI1")
	var jogger = null
	for p in eng.players:
		if p.team == 0 and p.is_gk:
			jogger = p
			break
	var runner = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk and not p.sent_off:
			runner = p
			break
	assert_not_null(jogger, "the fixture had no keeper")
	assert_not_null(runner, "the fixture had no outfielder")
	var left := prize_spot(eng, runner, 0.15)
	var right := prize_spot(eng, runner, 0.85)
	runner.target = right
	for _i in range(9000):
		if runner.pos.distance_to(runner.target) < 4.0:
			runner.target = left if runner.target.is_equal_approx(right) else right
		jogger.target = jogger.base
		eng._move_players(1.0 / 60.0)
	assert_gt(jogger.stamina - runner.stamina, 0.02,
		"a running body drained no faster than a standing keeper")
	assert_gte(runner.stamina, Attrs.STAMINA_FLOOR - 0.0001, "a body fell under the floor")


func prize_spot(eng, p, frac: float) -> Vector2:
	return eng.to_world(p.team, Vector2(eng.L * frac, eng.W * 0.5))


func test_carried_condition_sets_the_start_and_the_floor() -> void:
	var club := str(TeamData.team_ids("PL")[0])
	var squad: Array = TeamData.get_team(club)["starters"]
	var tired_id := str(squad[0]["id"])
	var carried := {tired_id: 0.62}
	var eng := MatchEngine.new(7, club, str(TeamData.other(club)), Callable(), {"stamina": carried})
	var tired = null
	for p in eng.players:
		if str(p.key) == tired_id:
			tired = p
	assert_not_null(tired, "the carried player did not reach the engine")
	assert_almost_eq(tired.stamina, 0.62, 0.001, "the XI did not open at its carried condition")
	var clamped := {tired_id: 0.05}
	var starting := MatchEngine.new(7, club, str(TeamData.other(club)), Callable(),
		{"stamina": clamped})
	for p in starting.players:
		if str(p.key) == tired_id:
			assert_almost_eq(p.stamina, 0.25, 0.001, "a carried start escaped the 0.25 floor")


func test_a_substitute_enters_at_his_own_condition() -> void:
	var eng := MatchEngine.new(11, "ENG-MUN1", "ENG-MCI1")
	eng.phase = "play"
	eng.restart = {}
	var off = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			off = p
			break
	var bench_data: Array = eng.teams[0]["data"]["bench"]
	var squad_now := {}
	for p in eng.players:
		squad_now[str(p.name)] = true
	var candidate := {}
	for b in bench_data:
		if not squad_now.has(str(b.get("name", ""))):
			candidate = b
			break
	assert_false(candidate.is_empty(), "the squad had no bench body to bring on")
	eng.bench_rules["stamina"] = {str(candidate["id"]): 0.55}
	eng._bring_on(0, off, false, false, {"reason": "test"})
	assert_false(eng.players.has(off), "the substituted-off body stayed on the pitch")
	var brought = null
	for p in eng.players:
		if str(p.key) == str(candidate["id"]):
			brought = p
	assert_not_null(brought, "the substitute did not enter")
	assert_almost_eq(brought.stamina, 0.55, 0.001,
		"the substitute entered at %.2f, not his carried condition" % brought.stamina)


func test_the_half_time_top_up_is_capped() -> void:
	var eng := MatchEngine.new(13, "ENG-MUN1", "ENG-MCI1")
	eng.phase = "half_time"
	eng.half = 1
	for p in eng.players:
		p.stamina = 0.97
	eng.begin_second_half()
	for p in eng.players:
		assert_lte(p.stamina, 1.0 + 0.0001, "a half-time top-up escaped the 1.0 cap")
		assert_gte(p.stamina, 0.97, "the half-time break lowered a body")


func test_the_most_fatigued_body_reads_stamina_first() -> void:
	var eng := MatchEngine.new(17, "ENG-MUN1", "ENG-MCI1")
	var tired = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk and not p.sent_off:
			p.stamina = 0.9
			if tired == null:
				tired = p
	tired.stamina = 0.40
	assert_eq(eng._most_tired_outfield(0).id, tired.id,
		"the fatigue target was not the most tired body")


func test_a_carried_condition_round_trips_through_the_save() -> void:
	var club := str(TeamData.team_ids("PL")[0])
	var id := str(TeamData.get_team(club)["starters"][0]["id"])
	assert_true(SeasonCondition.write(id, 0.62, "2026-08-15"), "the condition did not land")
	assert_almost_eq(SeasonCondition.read(id), 0.62, 0.001, "the condition read back wrong")
	assert_eq(SeasonCondition.band(SeasonCondition.read(id)), "TIRED", "0.62 did not read tired")
	assert_true(SeasonCondition.write(id, 5.0, "2026-08-15"), "an over-one write was refused")
	assert_almost_eq(SeasonCondition.read(id), 1.0, 0.001, "condition did not clamp at 1.0")


func test_a_day_tick_recovers_a_tenth_a_day() -> void:
	var club := str(TeamData.team_ids("PL")[0])
	var id := str(TeamData.get_team(club)["starters"][1]["id"])
	SeasonCondition.write(id, 0.40, "2026-08-15")
	SeasonCondition.day_tick("2026-08-15", "2026-08-18")
	assert_almost_eq(SeasonCondition.read(id), 0.70, 0.001, "three days did not recover three tenths")
	SeasonCondition.day_tick("2026-08-18", "2026-08-22")
	assert_almost_eq(SeasonCondition.read(id), 1.0, 0.001, "the recovery did not cap at 1.0")


func test_the_auto_path_drains_with_the_same_law() -> void:
	var club := str(TeamData.team_ids("PL")[0])
	var xi := StrongestXI.pick(TeamData.get_team(club))
	var id := str(xi[0]["id"])
	SeasonCondition.write(id, 1.0, "2026-08-15")
	var sta := float(xi[0].get("sta", xi[0].get("phy", 50)))
	LeagueSettle.auto(season.record, "fx-stamina-auto", club,
		str(TeamData.other(club)), xi, TeamData.get_team(str(TeamData.other(club)))["starters"],
		[], SEED, "2026-08-15", 1)
	var expected := 1.0 - 0.42 * (90.0 / 90.0) * (1.30 - sta / 100.0 * 0.50)
	assert_almost_eq(SeasonCondition.read(id), expected, 0.01,
		"the auto path drifted from the watched law")


func test_a_watched_match_carries_end_stamina() -> void:
	var club := "ENG-MUN1"
	var eng := MatchEngine.new(SEED + 3, club, "ENG-MCI1")
	for _i in range(120):
		eng.tick()
	var tired = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			tired = p
			break
	SeasonCondition.apply_engine(eng)
	assert_almost_eq(SeasonCondition.read(str(tired.key)), tired.stamina, 0.001,
		"the watched end stamina did not become the carried condition")


func test_the_season_boundary_resets_condition() -> void:
	var club := str(TeamData.team_ids("PL")[0])
	var id := str(TeamData.get_team(club)["starters"][2]["id"])
	SeasonCondition.write(id, 0.35, "2026-08-15")
	SeasonCondition.reset_all()
	assert_almost_eq(SeasonCondition.read(id), 1.0, 0.001, "the boundary left a tired body")


func test_a_fresher_equal_overall_body_is_never_passed_over() -> void:
	var report := StaminaConstraints.audit("select", {
		"picked_condition": 0.55, "passed_condition": 0.90,
		"picked_ovr": 78.0, "passed_ovr": 78.0, "short": false,
	})
	assert_true(_ids(report).has("C-STAM-07"), "a fresher equal body passed over went uncaught")
	var clean := StaminaConstraints.audit("select", {
		"picked_condition": 0.90, "passed_condition": 0.55,
		"picked_ovr": 78.0, "passed_ovr": 78.0, "short": false,
	})
	assert_true(bool(clean.get("ok", false)), "a correct pick reported a breach")


func _stub(attrs: Dictionary) -> Variant:
	var stub := StaminaStub.new()
	for key in attrs:
		stub.attr[key] = attrs[key]
	return stub


class StaminaStub:
	var attr := {}
	var gk := {}
