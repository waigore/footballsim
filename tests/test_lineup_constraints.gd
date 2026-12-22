extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_lineup_671")
var CACHE_DIR := TestScratch.dir("cache_lineup_671")
var SUB_SAVE_DIR := TestScratch.dir("saves_substitutions_676")
var SUB_CACHE_DIR := TestScratch.dir("cache_substitutions_676")
const PLANT_PATH := "res://data/lineup_plants.json"
const SUB_PLANT_PATH := "res://data/substitutions_plants.json"
const SEED := 6671
const SUB_SEED := 6674
const COMP := "PL"
const LOW_MAX := 0.35
const HIGH_MIN := 0.55
const TOP_CAP := 0.10
const MARGIN := 0.10
const MIN_CLUBS := 100
const FUZZ_ITERATIONS := 40

var opened: Array = []
var pristine_ready := false
var sub_pristine_ready := false


func before_all() -> void:
	LineupConstraints.assert_on_breach = false
	SubstitutionsConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonCore.create("_lineup_pristine", "generated", "fixture_days", SEED,
		[COMP], false)
	assert_not_null(built, "the lineup pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true
	PLDatabase.cache_dir = SUB_CACHE_DIR
	TestScratch.save_dir = SUB_SAVE_DIR
	var sub := LeagueSeasonCore.create("_sub_pristine", "generated", "fixture_days", SUB_SEED,
		[COMP], false)
	assert_not_null(sub, "the substitutions pristine season was not created")
	TestSeasonMint.snapshot(sub, SUB_SAVE_DIR)
	sub.close()
	sub_pristine_ready = true


func after_all() -> void:
	LineupConstraints.assert_on_breach = true
	SubstitutionsConstraints.assert_on_breach = true
	for season in opened:
		(season as LeagueSeasonCore).close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.clear(SUB_SAVE_DIR)
	TestScratch.clear(SUB_CACHE_DIR)


func _fresh(name: String) -> LeagueSeasonCore:
	assert_true(pristine_ready, "the lineup pristine season was never snapped")
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _sub_fresh(name: String) -> LeagueSeasonCore:
	assert_true(sub_pristine_ready, "the substitutions pristine season was never snapped")
	TestScratch.save_dir = SUB_SAVE_DIR
	PLDatabase.cache_dir = SUB_CACHE_DIR
	var season := TestSeasonMint.restore(SUB_SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY name LIMIT 1;",
		[COMP]).get("id", ""))


func _ids(xi: Array) -> Array:
	var out: Array = []
	for p in xi:
		out.append(str(p.get("id", "")))
	return out


func _has(xi: Array, player_id: String) -> bool:
	return _ids(xi).has(player_id)


func _report_ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _suspend(club: String, player_id: String, matches: int = 2,
		competition_id: String = COMP) -> void:
	SeasonAvailability.suspend(player_id, club, matches, "red", "2026-08-15", competition_id)


func _bench_player(club: String, role: String = "") -> String:
	var sql := "SELECT id FROM player WHERE club_id = ? AND squad = 'bench'"
	var bindings: Array = [club]
	if role != "":
		sql += " AND role = ?"
		bindings.append(role)
	sql += " ORDER BY ord LIMIT 1;"
	return str(PLDatabase.row(sql, bindings).get("id", ""))


func _saved(club: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? AND squad = 'starters' ORDER BY ord;",
			[club]):
		out.append(str(row.get("id", "")))
	return out


func test_the_clean_registry_reads_thirteen_predicates_with_no_deferral() -> void:
	var counts := LineupConstraints.registry_counts()
	assert_eq(int(counts["total"]), 13, "the registry should hold thirteen predicates")
	assert_eq(int(counts["checked"]), 13, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(LineupConstraints.checked_ids().size(), 13, "every tiered predicate needs a check")


func test_the_clean_xi_is_green() -> void:
	var season := _fresh("clean")
	var club := _club()
	assert_true(LineupSelection.apply(club, COMP), "the XI was not saved")
	PLDatabase.invalidate_caches()
	var report := LineupConstraints.scan("xi", club, COMP)
	assert_true(bool(report.get("ok", false)),
		"a clean XI reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 13, "the clean scan did not run every predicate")


func test_every_greek_super_league_xi_holds_the_matchday_sheet() -> void:
	var season := _fresh("greek_sheet")
	var clubs := PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'GSL' AND stub = 0;")
	assert_eq(clubs.size(), 14, "the seed does not carry fourteen Super League clubs")
	for row in clubs:
		var team := PLRepositoryCatalogue.shared().team(str(row.get("id", "")))
		var xi := LineupSelection.pick(team, "GSL")
		var ids: Array = []
		for item in LineupConstraints.evaluate(team, "GSL", "", xi):
			ids.append(str(item.get("id", "")))
		assert_false(ids.has("C-LINEUP-13"),
			"%s fielded past the five-non-EU matchday sheet" % str(row.get("id", "")))


func test_an_ineligible_player_is_never_fielded_when_short() -> void:
	var season := _fresh("short_ineligible")
	var club := _club()
	var team := PLRepositoryCatalogue.shared().team(club)
	var excluded := _bench_player(club, "ST")
	assert_true(excluded != "", "the squad has no bench striker to exclude")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, state) "
		+ "VALUES (?, ?, ?, 'ineligible');", [excluded, COMP, club])
	var pool: Array = []
	pool.append_array(team["starters"])
	pool.append_array(team["bench"])
	for p in pool:
		var id := str(p.get("id", ""))
		if id == excluded:
			continue
		_suspend(club, id)
		PLDatabase.execute("UPDATE player SET squad = 'bench' WHERE id = ?;", [id])
	PLDatabase.invalidate_caches()
	var xi := LineupSelection.pick(PLRepositoryCatalogue.shared().team(club), COMP)
	assert_false(_has(xi, excluded),
		"an ineligible player was fielded when fewer than eleven were fit")


func test_an_unavailable_player_is_never_fielded_even_when_short() -> void:
	var season := _fresh("unavailable_window")
	var club := _club()
	var team := PLRepositoryCatalogue.shared().team(club)
	var hurt := str(team["starters"][9]["id"])
	SeasonAvailability.injure(hurt, club, "2026-08-15", "knock", 5, 1.0)
	PLDatabase.invalidate_caches()
	var full := LineupSelection.pick(PLRepositoryCatalogue.shared().team(club), COMP)
	assert_false(_has(full, hurt), "an injured player was fielded with eleven fit")
	var forced: Array = full.duplicate()
	forced.append(team["starters"][9])
	var with_eleven_fit := LineupConstraints.evaluate(PLRepositoryCatalogue.shared().team(club), COMP, "", forced)
	var ids: Array = []
	for item in with_eleven_fit:
		ids.append(str(item.get("id", "")))
	assert_true(ids.has("C-LINEUP-02"),
		"an injured player fielded with eleven fit was not reported")
	for p in team["starters"]:
		if str(p.get("id", "")) == hurt:
			continue
		_suspend(club, str(p.get("id", "")))
	PLDatabase.invalidate_caches()
	var short := LineupConstraints.evaluate(PLRepositoryCatalogue.shared().team(club), COMP, "", forced)
	var short_ids: Array = []
	for item in short:
		short_ids.append(str(item.get("id", "")))
	assert_true(short_ids.has("C-LINEUP-02"),
		"a ruled-out body fielded to reach eleven was not reported")
	var short_pick := LineupSelection.pick(PLRepositoryCatalogue.shared().team(club), COMP)
	assert_false(_has(short_pick, hurt), "the injured player was picked to reach eleven")


func test_exactly_one_keeper_when_a_keeper_is_fit() -> void:
	var season := _fresh("keeper")
	var club := _club()
	var xi := LineupSelection.pick(PLRepositoryCatalogue.shared().team(club), COMP)
	var keepers := 0
	for p in xi:
		if str(p.get("role", "")) == "GK":
			keepers += 1
	assert_eq(keepers, 1, "the XI did not hold exactly one keeper")
	var report := LineupConstraints.evaluate(PLRepositoryCatalogue.shared().team(club), COMP, "", xi)
	var ids: Array = []
	for item in report:
		ids.append(str(item.get("id", "")))
	assert_false(ids.has("C-LINEUP-03"), "a one-keeper XI reported the keeper breach")


func test_an_unavailable_keeper_does_not_count_as_the_one_keeper() -> void:
	var season := _fresh("keeper_unavailable")
	var club := _club()
	var keepers: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? AND role = 'GK' ORDER BY ord;", [club]):
		keepers.append(str(row.get("id", "")))
	assert_gte(keepers.size(), 2, "the squad needs two keepers for this check")
	_suspend(club, str(keepers[0]))
	PLDatabase.invalidate_caches()
	var xi := LineupSelection.pick(PLRepositoryCatalogue.shared().team(club), COMP)
	var fielded := 0
	for p in xi:
		if str(p.get("role", "")) == "GK":
			fielded += 1
	assert_eq(fielded, 1, "the XI did not field the one available keeper")
	assert_true(_has(xi, str(keepers[1])), "the available keeper was not fielded")
	assert_false(_has(xi, str(keepers[0])), "the suspended keeper was fielded")
	var report := LineupConstraints.evaluate(PLRepositoryCatalogue.shared().team(club), COMP, "", xi)
	var ids: Array = []
	for item in report:
		ids.append(str(item.get("id", "")))
	assert_false(ids.has("C-LINEUP-03"), "the fit keeper reported the keeper breach")


func test_the_saved_xi_is_the_xi_both_paths_field() -> void:
	var season := _fresh("saved")
	var club := _club()
	assert_true(LineupSelection.apply(club, COMP), "the XI was not saved")
	PLDatabase.invalidate_caches()
	assert_true(LineupConstraints.saved_matches(club, COMP),
		"the saved XI disagrees with the composed XI")
	var report := LineupConstraints.scan("xi", club, COMP, "", {"check_saved": true})
	assert_false(_report_ids(report).has("C-LINEUP-04"), "a matching saved XI drifted")


func test_a_saved_xi_drift_is_reported() -> void:
	var season := _fresh("saved_drift")
	var club := _club()
	assert_true(LineupSelection.apply(club, COMP), "the XI was not saved")
	var benched := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND squad = 'starters' AND role <> 'GK' "
		+ "ORDER BY ord DESC LIMIT 1;", [club]).get("id", ""))
	PLDatabase.execute("UPDATE player SET squad = 'bench' WHERE id = ?;", [benched])
	PLDatabase.invalidate_caches()
	var report := LineupConstraints.scan("xi", club, COMP, "", {"check_saved": true})
	assert_true(_report_ids(report).has("C-LINEUP-04"), "a drifted saved XI was not reported")


func test_an_off_catalogue_shape_is_reported_but_a_catalogue_one_is_not() -> void:
	var season := _fresh("off_catalogue")
	var club := _club()
	assert_true(LineupSelection.apply(club, COMP), "the XI was not saved")
	PLDatabase.invalidate_caches()
	assert_false(_report_ids(LineupConstraints.scan("xi", club, COMP)).has("C-LINEUP-08"),
		"a catalogue shape was reported off the catalogue")
	PLDatabase.execute("UPDATE club SET formation = '9-9-9' WHERE id = ?;", [club])
	PLDatabase.invalidate_caches()
	var report := LineupConstraints.scan("xi", club, COMP)
	assert_true(_report_ids(report).has("C-LINEUP-08"), "an off-catalogue shape was not reported")


func test_the_lineup_shape_and_keeper_scopes_own_their_breaches() -> void:
	var season := _fresh("scope_sheets")
	var club := _club()
	assert_true(LineupSelection.apply(club, COMP), "the XI was not saved")
	PLDatabase.invalidate_caches()
	var team := PLRepositoryCatalogue.shared().team(club)
	assert_true(LineupShapeScopes.catalogue_breaches(team).is_empty(),
		"a catalogue shape failed the catalogue scope")
	assert_true(LineupShapeScopes.shirt_breaches(team, COMP, "").is_empty(),
		"a saved XI failed the shirt scope")
	assert_true(LineupShapeScopes.selection_breaches(team, COMP, "").is_empty(),
		"a settled shape failed the selection scope")
	assert_true(LineupKeeperScopes.saved_names_keeper(team, COMP, ""),
		"a saved XI failed the keeper scope")
	var keeper := {"id": "k1", "role": "GK"}
	var first := {"id": "p1", "role": "ST", "def": 90}
	var second := {"id": "p2", "role": "ST", "def": 10}
	assert_eq(LineupKeeperScopes.keepers_in([keeper, first, second]), 1,
		"the keeper scope miscounted the keeper")
	assert_eq(LineupKeeperScopes.keepers_fit([keeper, first, second], {}, {}), 1,
		"the keeper scope miscounted the fit keeper")
	assert_true(LineupKeeperScopes.nominated_first([first, second], {}),
		"the keeper scope missed the nominated stand-in")
	assert_false(LineupKeeperScopes.nominated_first([second, first], {}),
		"the keeper scope accepted a later stand-in first")
	PLDatabase.execute("UPDATE club SET formation = '9-9-9' WHERE id = ?;", [club])
	PLDatabase.invalidate_caches()
	var broken := PLRepositoryCatalogue.shared().team(club)
	var ids := _report_ids({"breaches": LineupShapeScopes.catalogue_breaches(broken)})
	assert_true(ids.has("C-LINEUP-08"), "the catalogue scope missed an off-catalogue shape")


func _probe(name: String) -> void:
	var spec := TestPlants.plant(PLANT_PATH, name)
	assert_true(not spec.is_empty(), "the corpus does not hold %s" % name)
	var season := _fresh("probe_" + name)
	var club := _club()
	assert_true(LineupSelection.apply(club, COMP), "the probe XI was not saved")
	PLDatabase.invalidate_caches()
	var scope := TestPlants.scope(spec, "xi")
	var overrides := TestPlants.overrides(spec)
	var clean := LineupConstraints.scan(scope, club, COMP, "", overrides)
	var expected := TestPlants.expected(spec)
	var pre := _report_ids(clean)
	for raw_id in expected:
		assert_false(pre.has(str(raw_id)), "the clean save already reported %s" % str(raw_id))
	TestPlants.apply_sql(spec, {"club": club})
	PLDatabase.invalidate_caches()
	var after := LineupConstraints.scan(scope, club, COMP, "", overrides)
	var found := _report_ids(after)
	for raw_id in expected:
		if TestPlants.miss(spec):
			assert_false(found.has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % str(raw_id))
		else:
			assert_true(found.has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(found)])


func test_the_plant_corpus_trips_each_named_predicate() -> void:
	for name in ["field_ineligible", "field_unavailable", "two_keepers", "saved_xi_drift",
			"off_catalogue_shape", "short_kickoff"]:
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
		FileAccess.get_file_as_string("res://data/lineup_constraints.json"))
	var known: Array = []
	var deferred: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
		if (entry.get("tiers", []) as Array).is_empty():
			deferred.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		var expected: Array = spec.get("expected", [])
		if expected.is_empty():
			problems.append("%s: no expected id" % name)
		for raw_id in expected:
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
			if deferred.has(str(raw_id)):
				problems.append("%s: %s is deferred" % [name, str(raw_id)])
		if not LineupConstraints.SCOPES.has(TestPlants.scope(spec, "xi")):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var season := _fresh("bad_scope")
	var club := _club()
	var report := LineupConstraints.scan("moon", club, COMP)
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_an_unknown_club_fails_closed() -> void:
	var report := LineupConstraints.scan("xi", "NOPE", COMP)
	assert_false(bool(report.get("ok", true)), "an unknown club passed")
	assert_eq(str(report.get("reason", "")), "no_club", "the scan named another reason")
	assert_false(LineupSelection.apply("NOPE"), "an unknown club got an XI")
	assert_true(LineupConstraints.saved_matches("NOPE", COMP),
		"an unknown club is not treated as matching")


func test_an_outfield_player_takes_the_slot_when_no_keeper_is_fit() -> void:
	var season := _fresh("keeper_fallback")
	var club := _club()
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? AND role = 'GK';", [club]):
		_suspend(club, str(row.get("id", "")))
	PLDatabase.invalidate_caches()
	var team := PLRepositoryCatalogue.shared().team(club)
	var xi := LineupSelection.pick(team, COMP)
	var keepers := 0
	for p in xi:
		if str(p.get("role", "")) == "GK":
			keepers += 1
	assert_eq(keepers, 0, "a keeper was fielded with no keeper fit")
	assert_true(xi.size() >= 11, "the XI did not fall back to eleven outfielders")
	assert_true(LineupSelection.apply(club, COMP), "the keeperless XI was not saved")
	PLDatabase.invalidate_caches()
	assert_true(bool(LineupConstraints.scan("xi", club, COMP).get("ok", false)),
		"an outfielder in goal reported a breach")


func test_the_saved_xi_names_the_stand_in_when_no_keeper_is_fit() -> void:
	var season := _fresh("stand_in_named")
	var club := _club()
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? AND role = 'GK';", [club]):
		_suspend(club, str(row.get("id", "")))
	PLDatabase.invalidate_caches()
	assert_true(LineupSelection.apply(club, COMP), "the keeperless XI was not saved")
	PLDatabase.invalidate_caches()
	var claimed := LineupConstraints.saved_xi(PLRepositoryCatalogue.shared().team(club))
	assert_eq(claimed.size(), 11, "the saved XI is not eleven")
	var named: Variant = KeeperNomination.pick(claimed)
	assert_not_null(named, "the saved XI names no keeper")
	assert_ne(str((named as Dictionary)["role"]), "GK", "the saved XI kept a card keeper")
	assert_eq(str((claimed[0] as Dictionary).get("id", "")), str((named as Dictionary)["id"]),
		"the saved XI does not name the stand-in in the keeper slot")
	var report := LineupConstraints.scan("xi", club, COMP, "", {"check_saved": true})
	assert_true(bool(report.get("ok", false)),
		"the stand-in XI reported %s" % JSON.stringify(report.get("breaches")))


func test_a_saved_xi_with_another_keeper_is_caught() -> void:
	var season := _fresh("stand_in_drift")
	var club := _club()
	var starters: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? AND squad = 'starters' ORDER BY ord;",
			[club]):
		starters.append(str(row.get("id", "")))
	assert_gte(starters.size(), 3, "the club has too few starters")
	PLDatabase.execute("UPDATE player SET ord = 1000 WHERE id = ?;", [starters[0]])
	PLDatabase.execute("UPDATE player SET ord = 1 WHERE id = ?;", [starters[2]])
	PLDatabase.execute("UPDATE player SET ord = 3 WHERE id = ?;", [starters[0]])
	PLDatabase.invalidate_caches()
	var report := LineupConstraints.scan("xi", club, COMP, "", {"check_saved": true})
	var ids: Array = []
	for item in report.get("breaches", []):
		ids.append(str(item.get("id", "")))
	assert_true(ids.has("C-LINEUP-04"),
		"a saved XI naming another keeper was not reported")


func test_the_audit_hook_checks_the_saved_xi_when_enabled() -> void:
	var season := _fresh("audit")
	var club := _club()
	var idle := LineupConstraints.after_xi({}, COMP, "", [])
	assert_true(bool(idle.get("skipped", false)), "the idle audit did not skip")
	LineupConstraints.audit_enabled = true
	assert_true(LineupSelection.apply(club, COMP), "the XI was not saved")
	PLDatabase.invalidate_caches()
	var report := LineupConstraints.after_xi(PLRepositoryCatalogue.shared().team(club), COMP, "", [])
	assert_true(report.has("ok"), "the audit hook returned no report")
	LineupConstraints.audit_enabled = false


func test_the_breach_log_dedupes_caps_and_clears() -> void:
	var season := _fresh("breach_log")
	LineupConstraints.clear()
	LineupConstraints.scan("xi", _club(), COMP)
	ConstraintOracles.record(LineupConstraints.DOMAIN, [{"id": "C-LINEUP-99", "detail": "x"}])
	ConstraintOracles.record(LineupConstraints.DOMAIN, [{"id": "C-LINEUP-99", "detail": "x"}])
	var once := LineupConstraints.breaches()
	var counted := 0
	for item in once:
		if str(item.get("id", "")) == "C-LINEUP-99":
			counted += 1
	assert_eq(counted, 1, "a repeated breach was recorded twice")
	for index in range(LineupConstraints.CAP + 4):
		ConstraintOracles.record(LineupConstraints.DOMAIN,
			[{"id": "C-LINEUP-C%02d" % index, "detail": "x"}])
	assert_lte(LineupConstraints.breaches().size(), LineupConstraints.CAP,
		"the breach log did not cap")
	LineupConstraints.clear()
	assert_eq(LineupConstraints.breaches().size(), 0, "the log did not clear")
	assert_eq(LineupConstraints.deferred().size(), 0, "the domain defers nothing")

func _candidates() -> Array:
	var out: Array = []
	for row in PLRepositoryCatalogue.shared().leagues():
		var cid := str(row.get("id", ""))
		for club_id in PLRepositoryCatalogue.shared().club_ids(cid):
			var team := PLRepositoryCatalogue.shared().team(club_id)
			var preferred := str(team.get("preferred_formation", ""))
			if preferred == "" or not Formations.is_catalogue(preferred):
				preferred = str(team.get("formation", ""))
			var second := str(team.get("second_formation", ""))
			if not Formations.is_catalogue(preferred) or not Formations.is_catalogue(second) \
					or second == preferred:
				continue
			out.append({"club_id": str(club_id), "team": team, "preferred": preferred,
				"second": second,
				"stubborn": float(ManagerData.profile(str(club_id)).get("stubborn", 0.5))})
	return out


func _bucket(stubborn: float, low: Dictionary, mid: Dictionary, high: Dictionary) -> Dictionary:
	if stubborn <= LOW_MAX:
		return low
	if stubborn >= HIGH_MIN:
		return high
	return mid


func _rate(bucket: Dictionary) -> float:
	return float(int(bucket["switch"])) / maxf(float(int(bucket["n"])), 1.0)


func test_flexible_profiles_switch_more_than_stubborn_ones_on_a_first_choice_absence() -> void:
	var season := _fresh("calibration")
	assert_not_null(season, "the lineup calibration season is missing")
	var cands := _candidates()
	assert_gte(cands.size(), MIN_CLUBS,
		"only %d clubs carry a distinct catalogue second shape" % cands.size())
	var low := {"n": 0, "switch": 0}
	var mid := {"n": 0, "switch": 0}
	var high := {"n": 0, "switch": 0}
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for entry in cands:
		var club_id := str(entry["club_id"])
		var team: Dictionary = entry["team"]
		var second := str(entry["second"])
		var bucket := _bucket(float(entry["stubborn"]), low, mid, high)
		var already := SeasonAvailability.unavailable(club_id, "")
		for p in LineupSelection.pick_in(team, str(entry["preferred"]), "", ""):
			var pid := str(p.get("id", ""))
			if already.has(pid):
				continue
			SeasonAvailability.injure(pid, club_id, "2026-08-15", "knock", 5, 1.0)
			var chose := str(LineupSelection.choose(team, "", "").get("chosen", ""))
			PLDatabase.execute(
				"DELETE FROM league_absence WHERE player_id = ? AND competition_id = '';", [pid])
			bucket["n"] = int(bucket["n"]) + 1
			if chose == second:
				bucket["switch"] = int(bucket["switch"]) + 1
	PLDatabase.transaction("COMMIT;")
	var low_rate := _rate(low)
	var mid_rate := _rate(mid)
	var high_rate := _rate(high)
	print("CALIBRATION one-out clubs=%d low=%d/%d (%.1f%%) mid=%d/%d (%.1f%%) high=%d/%d (%.1f%%) margin=%.1f points" % [
		cands.size(), int(low["switch"]), int(low["n"]), low_rate * 100.0,
		int(mid["switch"]), int(mid["n"]), mid_rate * 100.0,
		int(high["switch"]), int(high["n"]), high_rate * 100.0,
		(low_rate - high_rate) * 100.0])
	assert_gt(int(low["n"]), 0, "the low-stubbornness quartile drew no samples")
	assert_gt(int(mid["n"]), 0, "the mid-stubbornness band drew no samples")
	assert_gt(int(high["n"]), 0, "the high-stubbornness quartile drew no samples")
	assert_gt(low_rate, mid_rate,
		"flexible sides switched %.1f%% and the middle band %.1f%%" % [
			low_rate * 100.0, mid_rate * 100.0])
	assert_gt(mid_rate, high_rate,
		"the middle band switched %.1f%% and stubborn sides %.1f%%" % [
			mid_rate * 100.0, high_rate * 100.0])
	assert_lte(high_rate, TOP_CAP,
		"the top stubbornness quartile switched %.1f%% of fixtures, over the %.0f%% cap" % [
			high_rate * 100.0, TOP_CAP * 100.0])
	assert_gte(low_rate - high_rate, MARGIN,
		"the bottom quartile leads the top by only %.1f points, under %.0f" % [
			(low_rate - high_rate) * 100.0, MARGIN * 100.0])


func test_the_xi_is_eleven_distinct_players() -> void:
	var xi := LineupSelection.pick(PLRepositoryCatalogue.shared().team("ENG-MCI1"))
	assert_eq(xi.size(), 11, "the strongest XI is not eleven players")
	var seen := {}
	for p in xi:
		var id := str(p["id"])
		assert_false(seen.has(id), "%s was picked twice" % id)
		seen[id] = true


func test_every_slot_is_filled_by_its_own_line() -> void:
	var team := PLRepositoryCatalogue.shared().team("ENG-MUN1")
	var xi := LineupSelection.pick(team)
	var jobs: Array = Formations.jobs(str(team["formation"]))
	assert_eq(xi.size(), jobs.size(), "the XI does not cover the formation")
	for i in range(jobs.size()):
		var slot := str(jobs[i])
		var role := str(xi[i]["role"])
		if slot == "GK":
			assert_eq(role, "GK", "an outfielder is in goal")
		else:
			assert_true(str(StrongestXI.FAMILY.get(role, role))
				== str(StrongestXI.FAMILY.get(slot, slot)),
				"%s is not covered by a %s player" % [slot, role])
		assert_eq(int(xi[i]["shirt"]), i + 1, "the XI does not carry its shirt index")


func test_the_best_player_in_a_role_starts() -> void:
	var team := PLRepositoryCatalogue.shared().team("ENG-LIV1")
	var xi := LineupSelection.pick(team)
	var picked := {}
	for p in xi:
		picked[str(p["id"])] = true
	var best_striker := {}
	for p in team["starters"] + team["bench"]:
		if str(p["role"]) == "ST" and (best_striker.is_empty()
				or int(p["ovr"]) > int(best_striker["ovr"])):
			best_striker = p
	assert_false(best_striker.is_empty(), "the squad has no striker")
	assert_true(picked.has(str(best_striker["id"])), "the best striker did not start")


func test_the_choice_is_written_into_the_save() -> void:
	var season := _fresh("xi_season")
	assert_not_null(season, "the season was not created")
	var applied := LineupSelection.apply_all()
	assert_eq(applied, 20, "not every club got its XI")
	for club_id in ["ENG-MUN1", "ENG-MCI1", "ENG-ARS1"]:
		var team := PLRepositoryCatalogue.shared().team(club_id)
		assert_eq(team["starters"].size(), 11, "%s does not field eleven" % club_id)
		var xi := LineupSelection.pick(team)
		assert_eq(str(xi[0]["id"]), str(team["starters"][0]["id"]),
			"%s did not keep its chosen XI" % club_id)
		var rows: Array = PLRepositoryCatalogue.shared().squad(club_id)
		for i in range(rows.size()):
			var row: Dictionary = rows[i]
			var expected := "starters" if i < 11 else "bench"
			assert_eq(str(row["squad"]), expected, "%s does not carry its XI order" % club_id)


func test_an_unknown_club_is_not_applied() -> void:
	_fresh("xi_errors")
	assert_false(LineupSelection.apply("NOPE"), "an unknown club got an XI")
	assert_eq(LineupSelection.pick({}).size(), 0, "an empty team produced players")


func test_the_bar_matches_the_agreed_reference_values() -> void:
	assert_almost_eq(LineupSelection.stubbornness_bar({"stubborn": 0.68, "reactive": 0.40, "risk": 0.36}),
		12.56, 0.01, "the Forest bar drifted")
	assert_almost_eq(LineupSelection.stubbornness_bar({"stubborn": 0.5, "reactive": 0.5, "risk": 0.5}),
		9.0, 0.01, "the neutral bar drifted")
	assert_eq(LineupSelection.stubbornness_bar({"stubborn": 0.0, "reactive": 1.0, "risk": 1.0}), 0.0,
		"the bar does not clamp at zero")
	assert_gt(LineupSelection.stubbornness_bar({"stubborn": 0.68, "reactive": 0.40, "risk": 0.36}),
		LineupSelection.stubbornness_bar({"stubborn": 0.34, "reactive": 0.70, "risk": 0.60}),
		"the stubborn manager's bar is not the wider one")


func test_a_stubborn_manager_keeps_his_shape_and_a_flexible_one_switches() -> void:
	var fires := 0
	var stubborn := 0
	for club_id in PLRepositoryCatalogue.shared().club_ids():
		var team := PLRepositoryCatalogue.shared().team(club_id)
		var profile := ManagerData.profile(club_id)
		var preferred := str(team.get("preferred_formation", ""))
		var second := str(team.get("second_formation", ""))
		if preferred == "" or second == "" or second == preferred:
			continue
		var choice := LineupSelection.choose(team, "", "")
		var gap := LineupSelection.shirt_score_sum(LineupSelection.pick_in(team, second)) \
			- LineupSelection.shirt_score_sum(LineupSelection.pick_in(team, preferred))
		if int(choice["chosen"]) == int(preferred):
			assert_true(gap <= LineupSelection.stubbornness_bar(profile) or gap == 0.0,
				"%s kept its shape though the gap clears the bar" % club_id)
			stubborn += 1
		else:
			assert_true(gap > LineupSelection.stubbornness_bar(profile),
				"%s switched inside its bar" % club_id)
			fires += 1
		assert_eq(str(choice["chosen"]), str(LineupSelection.choose(team, "", "")["chosen"]),
			"%s is not a pure pick" % club_id)


func test_the_shirt_score_reads_overall_and_the_fill_is_stable() -> void:
	var team := PLRepositoryCatalogue.shared().team("ENG-MUN1")
	var first := LineupSelection.pick_in(team, "4-4-2")
	var again := LineupSelection.pick_in(team, "4-4-2")
	assert_eq(first.size(), 11, "a catalogue shape did not fill eleven shirts")
	assert_eq(LineupSelection.shirt_score_sum(first), LineupSelection.shirt_score_sum(again),
		"the same squad scored two shapes differently")
	var total := 0.0
	for p in first:
		total += float(p.get("ovr", 0))
	assert_almost_eq(total, LineupSelection.shirt_score_sum(first), 0.0001,
		"the shirt score does not sum the picked overalls")


func _roster(club: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM player WHERE club_id = ? ORDER BY id;", [club]):
		out.append(str(row.get("id", "")))
	return out


func _draw(rng: RandomNumberGenerator, roster: Array) -> Dictionary:
	PLDatabase.execute("DELETE FROM league_absence WHERE club_id = ?;", [_club()])
	PLDatabase.execute("DELETE FROM player_registration WHERE competition_id = ?;", [COMP])
	var ineligible: Array = []
	var unavailable: Array = []
	for id in roster:
		if rng.randf() < 0.18:
			ineligible.append(id)
			PLDatabase.execute(
				"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, "
				+ "state) VALUES (?, ?, ?, 'ineligible');", [id, COMP, _club()])
		if rng.randf() < 0.35:
			unavailable.append(id)
			PLDatabase.execute(
				"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, "
				+ "grade, days_left, matches_left) VALUES (?, ?, ?, 'injury', 'knock', 5, 0);",
				[id, COMP, _club()])
	if rng.randf() < 0.30:
		for row in PLDatabase.rows(
				"SELECT id FROM player WHERE club_id = ? AND role = 'GK';", [_club()]):
			var id := str(row.get("id", ""))
			if unavailable.has(id):
				continue
			unavailable.append(id)
			PLDatabase.execute(
				"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, "
				+ "grade, days_left, matches_left) VALUES (?, ?, ?, 'injury', 'knock', 5, 0);",
				[id, COMP, _club()])
	PLDatabase.invalidate_caches()
	return {"ineligible": ineligible, "unavailable": unavailable}


func _assert_invariants(club: String, team: Dictionary, drawn: Dictionary) -> void:
	var ineligible := {}
	for id in drawn["ineligible"]:
		ineligible[str(id)] = true
	var unavailable := {}
	for id in drawn["unavailable"]:
		unavailable[str(id)] = true
	var pool: Array = []
	pool.append_array(team.get("starters", []))
	pool.append_array(team.get("bench", []))
	var fit := 0
	for p in pool:
		var id := str(p.get("id", ""))
		if not ineligible.has(id) and not unavailable.has(id):
			fit += 1
	var xi := LineupSelection.pick(team, COMP)
	for p in xi:
		var id := str(p.get("id", ""))
		assert_false(ineligible.has(id),
			"the XI fielded an ineligible player while %d were fit" % fit)
		assert_false(unavailable.has(id),
			"the XI fielded an unavailable player while %d were fit" % fit)
	if not xi.is_empty():
		var shirts := {}
		for i in range(xi.size()):
			var shirt := int((xi[i] as Dictionary).get("shirt", 0))
			assert_eq(shirt, i + 1, "a short XI shirt is not contiguous from one")
			shirts[shirt] = true
		assert_eq(shirts.size(), xi.size(), "two starters shared a shirt")
	var keepers_fit := 0
	for p in pool:
		var id := str(p.get("id", ""))
		if str(p.get("role", "")) == "GK" and not ineligible.has(id) and not unavailable.has(id):
			keepers_fit += 1
	var expected_xi := mini(fit, 11)
	if keepers_fit > 0:
		expected_xi = mini(1 + mini(maxi(fit - keepers_fit, 0), 10), mini(fit, 11))
	assert_eq(xi.size(), expected_xi, "the XI size is not the fieldable fit count")
	if keepers_fit > 0:
		var keepers := 0
		for p in xi:
			if str(p.get("role", "")) == "GK":
				keepers += 1
		assert_eq(keepers, 1, "the XI did not hold exactly one keeper while one was fit")
	elif not xi.is_empty():
		var fit_outfield: Array = []
		for p in xi:
			var pid := str(p.get("id", ""))
			if str(p.get("role", "")) == "GK" or unavailable.has(pid) or ineligible.has(pid):
				continue
			fit_outfield.append(p)
		var named: Variant = KeeperNomination.stand_in(fit_outfield)
		if named == null:
			named = KeeperNomination.stand_in(xi)
		assert_not_null(named, "the keeperless XI named no stand-in")
		assert_eq(str((xi[0] as Dictionary).get("id", "")), str((named as Dictionary)["id"]),
			"the keeper slot is not the highest-def fit outfielder")
		for p in xi:
			assert_ne(str(p.get("role", "")), "GK",
				"a card keeper was fielded while none was fit")


func _other_club(club_id: String) -> String:
	for id in PLRepositoryCatalogue.shared().club_ids(COMP):
		if str(id) != club_id:
			return str(id)
	return ""


func _assert_saved_parity(season: LeagueSeasonCore, club: String) -> void:
	assert_true(LineupSelection.apply(club, COMP), "the fuzz XI was not saved")
	PLDatabase.invalidate_caches()
	var team := PLRepositoryCatalogue.shared().team(club)
	var saved := LineupConstraints.saved_xi(team)
	var picked := LineupSelection.pick(team, COMP)
	assert_eq(_ids(saved), _ids(picked), "the saved XI is not the XI the pick fields")
	assert_true(LineupConstraints.saved_matches(club, COMP),
		"the saved-XI parity check reported a drift")
	var fixture := {"competition_id": COMP, "matchday": 1}
	var brief := PreMatchModel.build(club, _other_club(club), fixture, season)
	assert_eq(_ids(brief.get("home_xi", [])), _ids(saved),
		"the pre-match XI is not the saved XI")


func test_the_fuzzed_saved_xi_matches_both_paths() -> void:
	var season := _fresh("saved_parity")
	var club := _club()
	var roster := _roster(club)
	var rng := RandomNumberGenerator.new()
	for iteration in range(FUZZ_ITERATIONS):
		rng.seed = SEED + iteration * 977
		_draw(rng, roster)
		_assert_saved_parity(season, club)
	var saved := LineupConstraints.saved_xi(PLRepositoryCatalogue.shared().team(club))
	assert_true(saved.size() > 0, "the saved XI is empty")
	var benched := str((saved[0] as Dictionary).get("id", ""))
	PLDatabase.execute("UPDATE player SET squad = 'bench' WHERE id = ?;", [benched])
	PLDatabase.invalidate_caches()
	assert_false(LineupConstraints.saved_matches(club, COMP),
		"a drifted saved XI passed the parity check")
	assert_true(LineupSelection.apply(club, COMP), "the XI was not restored after the drift control")
	PLDatabase.invalidate_caches()
	assert_true(LineupConstraints.saved_matches(club, COMP),
		"the restored saved XI still drifts")


func test_a_seeded_corpus_never_fields_an_ineligible_or_unavailable_player() -> void:
	var season := _fresh("fuzz")
	var club := _club()
	var roster := _roster(club)
	var rng := RandomNumberGenerator.new()
	for iteration in range(FUZZ_ITERATIONS):
		rng.seed = SEED + iteration * 977
		var drawn := _draw(rng, roster)
		var team := PLRepositoryCatalogue.shared().team(club)
		_assert_invariants(club, team, drawn)


func test_the_same_seed_draws_the_same_masks() -> void:
	var season := _fresh("fuzz_seed")
	var club := _club()
	var roster := _roster(club)
	var first := RandomNumberGenerator.new()
	first.seed = SEED
	var one := _draw(first, roster)
	var second := RandomNumberGenerator.new()
	second.seed = SEED
	var two := _draw(second, roster)
	assert_eq(one["ineligible"], two["ineligible"], "the same seed split eligibility differently")
	assert_eq(one["unavailable"], two["unavailable"],
		"the same seed split availability differently")


func _base() -> Dictionary:
	return {
		"named": 9, "changes": 5, "stoppages": 3,
		"bench_named": 9, "subs_made": 0, "sub_limit": 5, "subs_left": 5,
		"windows_used": 0, "window_limit": 3,
		"extra_time": false, "et_extra_sub": true, "et_extra_opportunity": true,
		"et_grant_changes": 0, "et_grant_windows": 0,
		"injuries": 0, "injury_subs": 0, "players_on": 11,
		"emergency_gk_window": false, "concussion_extra": false,
		"keeper_on": true, "cover_kind": "", "cover_changes": 0, "cover_windows": 0,
		"pick_for_gk": false, "pick_family_matched": true, "pick_rank_ok": true,
		"pick_reentered": false, "pick_unused_outfield": false, "pick_off_role": "",
		"injury_cause": "", "injury_replaced": false, "injury_changes": 0,
		"injury_windows": 0, "injury_open_play": false, "injury_token_advanced": false,
		"injury_keeper": false, "injury_cover_kind": "", "injury_same_group_empty": false,
		"injury_unused_outfield": false, "injury_played_short": false,
		"injury_stand_in_possible": false, "fatigue_open_play": true,
		"fatigue_picked_keeper": false, "foul_victim_matches": true,
		"entry_fresh_wrong": false, "tired_fired": false, "tired_off_ok": true,
		"tired_below_floor": false, "tired_too_early": false, "tired_gap_short": false,

	}


func test_a_nine_fit_side_fields_nine_starters_and_an_empty_named_bench() -> void:
	var season := _fresh("short_nine")
	var club := _club()
	var other := _other_club(club)
	var team := PLRepositoryCatalogue.shared().team(club)
	var pool: Array = []
	pool.append_array(team["starters"])
	pool.append_array(team["bench"])
	var keep := {}
	var kept := 0
	for p in pool:
		if str(p.get("role", "")) == "GK" and not keep.has(str(p["id"])):
			keep[str(p["id"])] = true
			kept += 1
			break
	for p in pool:
		if kept >= 9:
			break
		if str(p.get("role", "")) == "GK" or keep.has(str(p["id"])):
			continue
		keep[str(p["id"])] = true
		kept += 1
	for p in pool:
		var id := str(p.get("id", ""))
		if not keep.has(id):
			_suspend(club, id)
	PLDatabase.invalidate_caches()
	var fresh := PLRepositoryCatalogue.shared().team(club)
	var xi := LineupSelection.pick(fresh, COMP)
	assert_eq(xi.size(), 9, "a nine-fit side did not field nine")
	for i in range(xi.size()):
		assert_eq(int((xi[i] as Dictionary).get("shirt", 0)), i + 1,
			"the short XI shirts are not 1..N")
	assert_true(LineupSelection.apply(club, COMP), "the short XI was not saved")
	PLDatabase.invalidate_caches()
	var report := LineupConstraints.scan("xi", club, COMP)
	assert_true(bool(report.get("ok", false)),
		"a short XI before kickoff reported %s" % JSON.stringify(report.get("breaches")))
	var rules := MatchBenchRules.for_fixture(COMP, "", 1, true, {},
		{"id": "short-nine", "home_club_id": club, "away_club_id": other})
	var named_team := PLRepositoryCatalogue.shared().team(club)
	var bench := MatchBenchSheet.named_bench(club, named_team, rules)
	assert_eq((bench["named"] as Array).size(), 0, "a short side named a bench")
	var starters: Array = named_team.get("starters", [])
	assert_eq(starters.size(), 9, "the short side fielded another body")


func test_a_short_keeperless_xi_fills_slot_one_with_the_stand_in() -> void:
	var season := _fresh("keeperless_short")
	var club := _club()
	var team := PLRepositoryCatalogue.shared().team(club)
	var pool: Array = []
	pool.append_array(team["starters"])
	pool.append_array(team["bench"])
	var keep := {}
	for p in pool:
		if str(p.get("role", "")) == "GK":
			_suspend(club, str(p.get("id", "")))
	var kept := 0
	for p in pool:
		var id := str(p.get("id", ""))
		if str(p.get("role", "")) != "GK" and kept < 9:
			keep[id] = true
			kept += 1
		elif str(p.get("role", "")) != "GK":
			_suspend(club, id)
	PLDatabase.invalidate_caches()
	var fresh := PLRepositoryCatalogue.shared().team(club)
	var fit_outfield: Array = []
	for p in pool:
		if keep.has(str(p.get("id", ""))):
			fit_outfield.append(p)
	var best: Variant = KeeperNomination.stand_in(fit_outfield)
	assert_not_null(best, "the short outfield pool has no stand-in")
	var xi := LineupSelection.pick(fresh, COMP)
	assert_eq(xi.size(), 9, "a keeperless nine-fit side did not field nine")
	assert_eq(str((xi[0] as Dictionary).get("id", "")), str((best as Dictionary)["id"]),
		"slot 1 did not hold the highest-def fit stand-in")
	for i in range(xi.size()):
		assert_eq(int((xi[i] as Dictionary).get("shirt", 0)), i + 1,
			"the keeperless short shirts are not 1..N")
	assert_true(LineupSelection.apply(club, COMP), "the keeperless short XI was not saved")
	PLDatabase.invalidate_caches()
	var report := LineupConstraints.scan("xi", club, COMP)
	assert_true(bool(report.get("ok", false)),
		"a keeperless short XI reported %s" % JSON.stringify(report.get("breaches")))


func test_the_turkey_bench_cap_reads_the_on_pitch_foreigners() -> void:
	var data := {
		"starters": [
			{"id": "h1", "role": "CB"}, {"id": "h2", "role": "CB"},
			{"id": "h3", "role": "CB"}, {"id": "h4", "role": "CB"},
			{"id": "f1", "role": "ST"}, {"id": "f2", "role": "ST"},
		],
		"bench": [
			{"id": "bf1", "role": "ST", "ovr": 80},
			{"id": "bh1", "role": "CB", "ovr": 70},
		],
	}
	var bench: Array = [{"id": "bf1"}, {"id": "bh1"}]
	var foreign := {"f1": true, "f2": true, "bf1": true}
	var rules := {
		"turkey_matchday_cap": {"TST": 2},
		"turkey_matchday_foreign": {"TST": foreign},
	}
	var keys := ["h1", "h2", "h3", "h4", "f1", "f2"]
	var capped := MatchBenchSheet.turkey_on_pitch_bench("TST", data, bench,
		{"id": "h1"}, rules, keys)
	assert_eq(capped.size(), 1, "the capped bench kept a foreign body")
	assert_eq(str((capped[0] as Dictionary).get("id", "")), "bh1",
		"the capped bench dropped the home body")
	var swapped := MatchBenchSheet.turkey_on_pitch_bench("TST", data, bench,
		{"id": "f1"}, rules, keys)
	assert_eq(swapped.size(), 2, "a foreign-for-foreign swap lost its bench options")
	var loose := MatchBenchSheet.turkey_on_pitch_bench("TST", data, bench,
		{"id": "h1"}, {"turkey_matchday_cap": {"TST": 2},
			"turkey_matchday_foreign": {"TST": {}}}, keys)
	assert_eq(loose.size(), 2, "an empty foreign map still capped the bench")
	assert_eq(MatchBenchSheet.injury_reason(5, false, true), "no_bench",
		"an available window with an empty bench reported another reason")


func test_the_named_bench_excludes_ruled_out_and_ineligible_bodies() -> void:
	var season := _fresh("bench_filter")
	var club := _club()
	var other := _other_club(club)
	var team := PLRepositoryCatalogue.shared().team(club)
	var bench: Array = team["bench"]
	assert_gte(bench.size(), 2, "the club has too few bench bodies")
	var hurt := str((bench[0] as Dictionary).get("id", ""))
	var ineligible := str((bench[1] as Dictionary).get("id", ""))
	_suspend(club, hurt)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, state) "
		+ "VALUES (?, ?, ?, 'ineligible');", [ineligible, COMP, club])
	PLDatabase.invalidate_caches()
	var rules := MatchBenchRules.for_fixture(COMP, "", 1, true, {},
		{"id": "bench-filter", "home_club_id": club, "away_club_id": other})
	var named_team := PLRepositoryCatalogue.shared().team(club)
	var bench_now := MatchBenchSheet.named_bench(club, named_team, rules)
	var named := {}
	for row in (bench_now["named"] as Array):
		named[str((row as Dictionary).get("id", ""))] = true
	assert_false(named.is_empty(), "the club named no bench bodies")
	assert_false(named.has(hurt), "a suspended body sat on the named bench")
	assert_false(named.has(ineligible), "an ineligible body sat on the named bench")
	var unavailable := SeasonAvailability.unavailable(club, COMP)
	var banned := LineupEligibility.ineligible(club, COMP, "")
	for id in named:
		assert_false(unavailable.has(str(id)), "%s was named on the bench while unavailable" % id)
		assert_false(banned.has(str(id)), "%s was named on the bench while ineligible" % id)


func test_a_friendly_lineup_fields_fit_bodies_only() -> void:
	var season := _fresh("friendly_fit")
	var club := _club()
	var team := PLRepositoryCatalogue.shared().team(club)
	var pool: Array = []
	pool.append_array(team["starters"])
	pool.append_array(team["bench"])
	var keep := {}
	var kept := 0
	for p in pool:
		if str(p.get("role", "")) == "GK" and kept == 0:
			keep[str(p["id"])] = true
			kept += 1
			break
	for p in pool:
		if kept >= 9:
			break
		if str(p.get("role", "")) == "GK" or keep.has(str(p["id"])):
			continue
		keep[str(p["id"])] = true
		kept += 1
	var injured: Array = []
	for p in pool:
		var id := str(p.get("id", ""))
		if not keep.has(id):
			SeasonAvailability.injure(id, club, "2026-08-15", "knock", 5, 1.0)
			injured.append(id)
	var banned := str((pool[0] as Dictionary).get("id", ""))
	_suspend(club, banned)
	var xi := FriendlyLineup.pick(PLRepositoryCatalogue.shared().team(club), Friendlies.ONE_OFF_ID, "")
	assert_eq(xi.size(), 9, "the friendly did not kick off short with nine fit bodies")
	for i in range(xi.size()):
		assert_eq(int((xi[i] as Dictionary).get("shirt", 0)), i + 1,
			"the friendly short XI shirts are not 1..N")
	for id in injured:
		assert_false(_has(xi, str(id)), "%s was fielded in a friendly while injured" % str(id))


func test_the_new_sub_plant_corpus_trips_the_short_bench_rule() -> void:
	_sub_probe("unavailable_bench_sub")
	_sub_probe("short_side_names_bench")


func test_saving_six_fit_does_not_breach_the_floor_until_kickoff() -> void:
	var season := _fresh("six_before_kickoff")
	var club := _club()
	var team := PLRepositoryCatalogue.shared().team(club)
	var pool: Array = []
	pool.append_array(team["starters"])
	pool.append_array(team["bench"])
	var keep := {}
	for p in pool:
		if str(p.get("role", "")) == "GK" and keep.is_empty():
			keep[str(p["id"])] = true
			break
	for p in pool:
		if keep.size() >= 6:
			break
		if keep.has(str(p["id"])) or str(p.get("role", "")) == "GK":
			continue
		keep[str(p["id"])] = true
	for p in pool:
		var id := str(p.get("id", ""))
		if not keep.has(id):
			_suspend(club, id)
	PLDatabase.invalidate_caches()
	assert_true(LineupSelection.apply(club, COMP), "a six-fit XI was not saved")
	PLDatabase.invalidate_caches()
	var saved := _report_ids(LineupConstraints.scan("xi", club, COMP))
	assert_false(saved.has("C-LINEUP-05"),
		"saving six fit before a forfeit false-breached the floor (%s)" % str(saved))
	var kicked := _report_ids(LineupConstraints.scan("xi", club, COMP, "", {"kicked_off": true}))
	assert_true(kicked.has("C-LINEUP-05"),
		"a six-fit side that kicked off was not reported as below the floor")


func test_the_clean_registry_reads_fourteen_predicates() -> void:
	var counts := SubstitutionsConstraints.registry_counts()
	assert_eq(int(counts["total"]), 14, "the registry should hold fourteen predicates")
	assert_eq(int(counts["checked"]), 14, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(SubstitutionsConstraints.checked_ids().size(), 14,
		"every tiered predicate needs a check")


func test_a_clean_kickoff_full_time_and_extra_time_are_green() -> void:
	for scope in ["kickoff", "full_time", "et_start", "removal", "selection", "injury",
			"injury_cause", "entry", "tired_legs", "batch"]:
		var report := SubstitutionsConstraints.audit(scope, _base())
		assert_true(bool(report.get("ok", false)),
			"%s reported %s" % [scope, JSON.stringify(report.get("breaches"))])
		assert_eq(int(report.get("checked", 0)), 14, "%s did not run every predicate" % scope)


func test_the_substitution_scope_sheets_own_their_predicates() -> void:
	var state := _base()
	assert_true(SubstitutionUsageScopes.bench_breaches(state).is_empty(),
		"a clean bench breached")
	assert_true(SubstitutionUsageScopes.change_breaches(state).is_empty(),
		"clean changes breached")
	assert_true(SubstitutionUsageScopes.window_breaches(state).is_empty(),
		"clean windows breached")
	assert_true(SubstitutionUsageScopes.extra_time_breaches(state).is_empty(),
		"clean extra time breached")
	assert_true(SubstitutionUsageScopes.selection_breaches(state).is_empty(),
		"a clean pick breached")
	assert_true(SubstitutionUsageScopes.who_off_breaches(state).is_empty(),
		"a clean who-off breached")
	assert_true(SubstitutionUsageScopes.trigger_breaches(state).is_empty(),
		"a clean trigger breached")
	assert_true(SubstitutionUsageScopes.batch_breaches(state).is_empty(),
		"a clean batch breached")
	assert_true(SubstitutionInjuryScopes.injury_breaches(state).is_empty(),
		"clean injuries breached")
	assert_true(SubstitutionInjuryScopes.keeper_breaches(state).is_empty(),
		"a clean keeper breached")
	assert_true(SubstitutionInjuryScopes.cover_breaches(state).is_empty(),
		"clean cover breached")
	assert_true(SubstitutionInjuryScopes.cause_breaches(state).is_empty(),
		"a clean cause breached")
	assert_true(SubstitutionInjuryScopes.entry_breaches(state).is_empty(),
		"clean entry breached")
	assert_true(SubstitutionInjuryScopes.bench_availability_breaches(state, "kickoff").is_empty(),
		"a clean bench availability breached")
	var cases := [
		[SubstitutionUsageScopes.bench_breaches, "bench_named", 99, "C-SUB-01"],
		[SubstitutionUsageScopes.change_breaches, "subs_made", 9, "C-SUB-02"],
		[SubstitutionUsageScopes.window_breaches, "windows_used", 9, "C-SUB-03"],
		[SubstitutionUsageScopes.extra_time_breaches, "et_grant_changes", 1, "C-SUB-05"],
		[SubstitutionUsageScopes.selection_breaches, "pick_reentered", true, "C-SUB-08"],
		[SubstitutionUsageScopes.trigger_breaches, "tired_roll_over_cap", true, "C-SUB-12"],
		[SubstitutionUsageScopes.batch_breaches, "ordinary_batch_changes", 4, "C-SUB-14"],
		[SubstitutionInjuryScopes.keeper_breaches, "keeper_on", false, "C-SUB-06"],
		[SubstitutionInjuryScopes.cause_breaches, "injury_cause", "moon", "C-SUB-09"],
		[SubstitutionInjuryScopes.entry_breaches, "entry_fresh_wrong", true, "C-SUB-10"],
	]
	for row in cases:
		var probe := _base()
		probe[row[1]] = row[2]
		var ids := _report_ids({"breaches": row[0].call(probe)})
		assert_true(ids.has(str(row[3])), "%s missed %s" % [str(row[0]), str(row[3])])
	var who := _base()
	who["tired_fired"] = true
	who["tired_off_ok"] = false
	var who_ids := _report_ids({"breaches": SubstitutionUsageScopes.who_off_breaches(who)})
	assert_true(who_ids.has("C-SUB-11"), "the who-off scope missed a wrong body")
	var injured := _base()
	injured["injury_replaced"] = true
	injured["injury_changes"] = 2
	var injury_ids := _report_ids({"breaches": SubstitutionInjuryScopes.injury_breaches(injured)})
	assert_true(injury_ids.has("C-SUB-04"), "the injury scope missed an oversized replacement")
	var cover := _base()
	cover["cover_kind"] = "bench_keeper"
	cover["cover_changes"] = 0
	var cover_ids := _report_ids({"breaches": SubstitutionInjuryScopes.cover_breaches(cover)})
	assert_true(cover_ids.has("C-SUB-07"), "the cover scope missed a free bench keeper")
	var bench := _base()
	bench["bench_out"] = 1
	var bench_ids := _report_ids(
		{"breaches": SubstitutionInjuryScopes.bench_availability_breaches(bench, "kickoff")})
	assert_true(bench_ids.has("C-SUB-13"), "the bench scope missed an unavailable body")


func test_the_state_of_a_real_team_matches_the_bench_rules() -> void:
	var season := _sub_fresh("real_team")
	var club := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY name LIMIT 1;",
		[COMP]).get("id", ""))
	assert_true(club != "", "the save holds no club")
	var rules := MatchBenchRules.for_fixture(COMP, "", 1)
	var state := SubstitutionsConstraints.state_of(PLRepositoryCatalogue.shared().team(club), rules)
	assert_true(SubstitutionsConstraints.audit("kickoff", state).get("ok", false),
		"a real kickoff state breached")
	assert_eq(int(state.get("changes", 0)), int(rules.get("changes", 5)),
		"state_of lost the change limit")


func test_a_planted_counter_breach_trips_its_predicate() -> void:
	for name in ["bench_over_cap", "sixth_change", "extra_window", "double_window_stoppage",
			"injury_left_on", "et_grant_too_big", "emergency_gk_window", "keeperless_goal",
			"stand_in_change", "bench_keeper_window", "injury_short_with_bench",
			"open_play_knock_reuses_stoppage", "keeper_injury_spends_window",
			"bench_pick_reentry", "bench_pick_rank_inverted", "fatigue_in_closed_play",
			"fatigue_keeps_keeper", "foul_hits_wrong_player", "entry_fresh_wrong",
			"tired_off_wrong", "tired_below_floor", "tired_too_early", "tired_gap_short",
			"unavailable_bench_sub", "short_side_names_bench", "stale_stoppage_token",
			"window_reused_prior", "final_window_refused", "tired_roll_over_cap",
			"follow_roll_over_cap", "ordinary_batch_oversize", "follow_on_below_floor",
			"ordinary_reserve_spent"]:
		_sub_probe(name)


func test_a_short_side_with_no_window_is_not_an_injury_breach() -> void:
	var state := _base()
	state["windows_used"] = 3
	state["subs_left"] = 2
	state["players_on"] = 10
	state["injuries"] = 1
	state["injury_subs"] = 0
	state["injury_replaced"] = false
	state["injury_same_group_empty"] = true
	state["injury_unused_outfield"] = true
	state["injury_played_short"] = true
	state["injury_can_replace"] = false
	var report := SubstitutionsConstraints.audit("injury", state)
	assert_true(bool(report.get("ok", false)),
		"a side short with no window left was flagged: %s" % JSON.stringify(report.get("breaches")))
	state["injury_can_replace"] = true
	var breach := SubstitutionsConstraints.audit("injury", state)
	assert_true(_report_ids(breach).has("C-SUB-04"), "a replaceable short side passed")


func test_sub_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in TestPlants.all(SUB_PLANT_PATH):
		if TestPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_sub_probe(str(controls[0]))


func test_sub_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/substitutions_constraints.json"))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in TestPlants.all(SUB_PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not SubstitutionsConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_sub_an_unknown_scope_fails_closed() -> void:
	var report := SubstitutionsConstraints.audit("moon", _base())
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_breaches_are_namespaced_capped_and_cleared() -> void:
	ConstraintOracles.clear()
	ConstraintOracles.record("substitutions", [{"id": "C-SUB-99", "detail": "x"}])
	ConstraintOracles.record("substitutions", [{"id": "C-SUB-99", "detail": "x"}])
	assert_eq(ConstraintOracles.breaches_for("substitutions").size(), 1,
		"a repeated breach was recorded twice")
	for index in range(ConstraintOracles.CAP + 4):
		ConstraintOracles.record("substitutions",
			[{"id": "C-SUB-%02d" % index, "detail": "x"}])
	assert_lte(ConstraintOracles.breaches_for("substitutions").size(), ConstraintOracles.CAP,
		"the breach log did not cap per domain")
	ConstraintOracles.clear_domain("substitutions")
	assert_eq(ConstraintOracles.breaches_for("substitutions").size(), 0, "the log did not clear")


func _sub_probe(name: String) -> void:
	var spec := TestPlants.plant(SUB_PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	var scope := TestPlants.scope(spec, "kickoff")
	var clean := SubstitutionsConstraints.audit(scope, _base())
	for raw_id in TestPlants.expected(spec):
		assert_false(_report_ids(clean).has(str(raw_id)), "the clean state already reported %s" % raw_id)
	var state := _base()
	for key in TestPlants.overrides(spec):
		state[key] = TestPlants.overrides(spec)[key]
	var after := SubstitutionsConstraints.audit(scope, state)
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_report_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_report_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_report_ids(after))])


func test_the_matchday_bench_keeps_the_five_non_eu_sheet_cap() -> void:
	var current := LeagueSeasonCore.create("_greek_bench_pristine", "generated", "fixture_days",
		SEED, ["GSL", "GSL2"], false)
	assert_not_null(current, "the Greek bench season was not created")
	opened.append(current)
	var club := str(PLRepositoryCatalogue.shared().club_ids("GSL")[0])
	var other := str(PLRepositoryCatalogue.shared().club_ids("GSL")[1])
	PLDatabase.execute("UPDATE player SET nationality = 'GRE' WHERE club_id = ?;", [club])
	var team := PLRepositoryCatalogue.shared().team(club)
	var starters: Array = team["starters"]
	var bench: Array = team["bench"]
	assert_gte(bench.size(), 6, "the club has too few bench players")
	var foreign := {}
	var strongest := ""
	var strongest_ovr := -1
	for i in range(2):
		var sid := str((starters[i] as Dictionary)["id"])
		PLDatabase.execute("UPDATE player SET nationality = 'BRA' WHERE id = ?;", [sid])
	for i in range(6):
		var bid := str((bench[i] as Dictionary)["id"])
		PLDatabase.execute("UPDATE player SET nationality = 'BRA' WHERE id = ?;", [bid])
		foreign[bid] = true
		var ovr := int((bench[i] as Dictionary).get("ovr", 0))
		if ovr > strongest_ovr:
			strongest_ovr = ovr
			strongest = bid
	PLRepositoryCatalogue.shared().invalidate()
	var rules := MatchBenchRules.for_fixture("GSL", "", 1, true, {},
		{"id": "gre-bench", "home_club_id": club, "away_club_id": other})
	var named_team := PLRepositoryCatalogue.shared().team(club)
	var bench_now := MatchBenchSheet.named_bench(club, named_team, rules)
	var named: Array = bench_now["named"]
	var named_non_eu := 0
	var kept_strongest := false
	for raw in named:
		var id := str((raw as Dictionary).get("id", ""))
		if foreign.has(id):
			named_non_eu += 1
			if id == strongest:
				kept_strongest = true
	assert_lte(named_non_eu, 3,
		"the named bench carried more non-EU players than the five-player sheet allows")
	assert_true(kept_strongest, "the matchday cap dropped the strongest non-EU bench player")


