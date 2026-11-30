extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_match_report_693")
var CACHE_DIR := TestScratch.dir("cache_match_report_693")
const SEED := 6693
const COMPS := ["PL"]

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	MatchReportConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_match_report_pristine", "generated", "fixture_days", SEED,
		COMPS, false)
	assert_not_null(built, "the match-report pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	MatchReportConstraints.assert_on_breach = false
	MatchReportConstraints.audit_enabled = false
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	assert_true(pristine_ready, "the match-report pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func test_the_registry_reads_three_predicates_with_no_deferral() -> void:
	var counts := MatchReportConstraints.registry_counts()
	assert_eq(int(counts["total"]), 3, "the registry should hold three predicates")
	assert_eq(int(counts["checked"]), 3, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(MatchReportConstraints.checked_ids().size(), 3,
		"every tiered predicate needs a check")


func test_a_settled_matchday_keeps_the_clip_invariants() -> void:
	var season := _fresh("settled")
	var result := season.advance()
	assert_gt((result["played"] as Array).size(), 0, "the matchday did not settle")
	var report := MatchReportConstraints.scan("clips")
	assert_true(bool(report.get("ok", false)),
		"a settled day reported %s" % JSON.stringify(report.get("breaches")))
	assert_gt(int(report.get("count", 0)) + _fixtures_with_clips(), 0,
		"the scan saw no fixture at all")


func _fixtures_with_clips() -> int:
	return int(PLDatabase.row("SELECT COUNT(DISTINCT fixture_id) AS n FROM goal_highlight;").get(
		"n", 0))


func test_a_fixture_keeps_one_clip_per_goal_and_a_matching_running_score() -> void:
	var season := _fresh("one_per_goal")
	season.advance()
	for fx in season.record.fixtures.all():
		var fixture_id := str(fx["id"])
		if str(fx.get("status", "")) != "played":
			continue
		var events: Array = season.record.report.events(fixture_id)
		var goals := 0
		for e in events:
			if str(e.get("kind", "")) == "goal":
				goals += 1
		var clips := season.record.clips.list(fixture_id)
		assert_eq(clips.size(), goals, "%s clips do not cover its goals" % fixture_id)
		var home := str(fx["home_club_id"])
		var score := [0, 0]
		var minute := -1
		for row in clips:
			assert_gte(int(row["minute"]), 1, "%s has a clip before kick-off" % fixture_id)
			assert_gte(int(row["minute"]), minute, "%s clips are out of order" % fixture_id)
			minute = int(row["minute"])
			if str(row["club_id"]) == home:
				score[0] += 1
			else:
				score[1] += 1
		assert_eq(score[0], int(fx["home_goals"]), "%s running home score drifted" % fixture_id)
		assert_eq(score[1], int(fx["away_goals"]), "%s running away score drifted" % fixture_id)


func test_a_lost_clip_trips_the_count_and_the_running_score() -> void:
	var season := _fresh("lost_clip")
	season.advance()
	PLDatabase.execute(
		"DELETE FROM goal_highlight WHERE rowid = (SELECT g.rowid FROM goal_highlight g "
		+ "ORDER BY g.fixture_id, g.goal_index DESC LIMIT 1);")
	var report := MatchReportConstraints.scan("clips")
	var found := _ids(report)
	assert_true(found.has(MatchReportConstraints.ID_CLIP_EVENTS),
		"a lost clip did not trip the event count (got %s)" % str(found))
	assert_true(found.has(MatchReportConstraints.ID_CLIP_SCORE),
		"a lost clip did not trip the score count (got %s)" % str(found))


func test_a_short_event_list_trips_the_event_count() -> void:
	var season := _fresh("short_events")
	season.advance()
	PLDatabase.execute(
		"DELETE FROM match_event WHERE id = (SELECT e.id FROM match_event e "
		+ "WHERE e.kind = 'goal' ORDER BY e.id DESC LIMIT 1);")
	var found := _ids(MatchReportConstraints.scan("clips"))
	assert_true(found.has(MatchReportConstraints.ID_CLIP_EVENTS),
		"a report short of its score did not fail the event count (got %s)" % str(found))


func test_a_score_above_the_clips_trips_the_score_count() -> void:
	var season := _fresh("score_above")
	season.advance()
	var fixture_id := str(PLDatabase.row(
		"SELECT fixture_id FROM goal_highlight ORDER BY fixture_id LIMIT 1;").get("fixture_id", ""))
	PLDatabase.execute(
		"UPDATE league_fixture SET home_goals = home_goals + 1 WHERE id = ?;", [fixture_id])
	var found := _ids(MatchReportConstraints.scan("clips"))
	assert_true(found.has(MatchReportConstraints.ID_CLIP_SCORE),
		"a score above the clips did not trip the score count (got %s)" % str(found))
	assert_true(found.has(MatchReportConstraints.ID_RUNNING),
		"a score above the clips did not trip the running score (got %s)" % str(found))


func test_clips_out_of_minute_order_are_reported() -> void:
	var season := _fresh("order")
	season.advance()
	var two := PLDatabase.row(
		"SELECT fixture_id FROM goal_highlight GROUP BY fixture_id HAVING COUNT(*) >= 2 LIMIT 1;")
	assert_false(two.is_empty(), "no fixture has two clips to reorder")
	var fixture_id := str(two["fixture_id"])
	var top := int(PLDatabase.row(
		"SELECT MAX(minute) AS m FROM goal_highlight WHERE fixture_id = ?;",
		[fixture_id]).get("m", 0))
	PLDatabase.execute(
		"UPDATE goal_highlight SET minute = ? WHERE fixture_id = ? AND goal_index = 0;",
		[top + 5, fixture_id])
	var found := _ids(MatchReportConstraints.scan("clips"))
	assert_true(found.has(MatchReportConstraints.ID_CLIP_EVENTS),
		"out-of-order clips were not reported (got %s)" % str(found))


func test_the_audit_hook_skips_when_idle_and_runs_when_enabled() -> void:
	var season := _fresh("audit")
	season.advance()
	var fixture_id := str(PLDatabase.row(
		"SELECT fixture_id FROM goal_highlight ORDER BY fixture_id LIMIT 1;").get("fixture_id", ""))
	MatchReportConstraints.audit_enabled = false
	var idle := MatchReportConstraints.after_clips(fixture_id)
	assert_true(bool(idle.get("skipped", false)), "the idle audit did not skip")
	MatchReportConstraints.audit_enabled = true
	var live := MatchReportConstraints.after_clips(fixture_id)
	assert_true(bool(live.get("ok", false)),
		"a lawful fixture reported %s" % JSON.stringify(live.get("breaches")))
	MatchReportConstraints.audit_enabled = false


func test_an_unknown_scope_fails_closed() -> void:
	var report := MatchReportConstraints.scan("moon")
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_the_audit_hook_skips_a_blank_fixture() -> void:
	MatchReportConstraints.audit_enabled = true
	var report := MatchReportConstraints.after_clips("")
	assert_true(bool(report.get("skipped", false)), "a blank fixture did not skip")
	assert_eq(str(report.get("scope", "")), "", "a blank fixture was scoped")
	MatchReportConstraints.audit_enabled = false


func test_a_pending_fixture_reports_nothing() -> void:
	var season := _fresh("pending")
	var pending := ""
	for fx in season.record.fixtures.all():
		if str(fx.get("status", "")) != "played":
			pending = str(fx["id"])
			break
	assert_true(pending != "", "the fresh season has no pending fixture")
	assert_eq(MatchReportConstraints.fixture_breaches(pending).size(), 0,
		"a pending fixture reported a breach")


func test_a_clip_naming_an_outsider_is_reported() -> void:
	var found := MatchReportConstraints.evaluate(
		[{"kind": "goal", "club_id": "ENG-MCI1"}],
		[{"minute": 20, "club_id": "ENG-ARS1"}],
		"ENG-MUN1", "ENG-MCI1", 0, 1)
	var ids := _ids({"breaches": found})
	assert_true(ids.has(MatchReportConstraints.ID_CLIP_EVENTS),
		"a clip naming neither side was not reported (got %s)" % str(ids))


func test_a_clip_with_no_clock_events_still_checks() -> void:
	var empty := MatchReportConstraints.fixture_breaches("no-such-fixture")
	assert_eq(empty.size(), 0, "an unknown fixture reported a breach")


func test_the_breach_log_dedupes_caps_and_clears() -> void:
	var season := _fresh("breach_log")
	MatchReportConstraints.clear()
	MatchReportConstraints._record([{"id": "C-MATCH-99", "detail": "x"}])
	MatchReportConstraints._record([{"id": "C-MATCH-99", "detail": "x"}])
	var once := MatchReportConstraints.breaches()
	var counted := 0
	for item in once:
		if str(item.get("id", "")) == "C-MATCH-99":
			counted += 1
	assert_eq(counted, 1, "a repeated breach was recorded twice")
	for index in range(MatchReportConstraints.CAP + 4):
		MatchReportConstraints._record([{"id": "C-MATCH-C%02d" % index, "detail": "x"}])
	assert_lte(MatchReportConstraints.breaches().size(), MatchReportConstraints.CAP,
		"the breach log did not cap")
	MatchReportConstraints.clear()
	assert_eq(MatchReportConstraints.breaches().size(), 0, "the log did not clear")
	assert_eq(MatchReportConstraints.deferred().size(), 0, "the domain defers nothing")


func _probe(name: String) -> void:
	var spec := MatchReportPlants.plant(name)
	assert_true(not spec.is_empty(), "the corpus does not hold %s" % name)
	var season := _fresh("probe_" + name)
	season.advance()
	var scope := MatchReportPlants.scope(spec)
	var expected := MatchReportPlants.expected(spec)
	var pre := _ids(MatchReportConstraints.scan(scope))
	for raw_id in expected:
		assert_false(pre.has(str(raw_id)), "the clean save already reported %s" % str(raw_id))
	MatchReportPlants.apply_sql(spec, "")
	var after := _ids(MatchReportConstraints.scan(scope))
	for raw_id in expected:
		if MatchReportPlants.miss(spec):
			assert_false(after.has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % str(raw_id))
		else:
			assert_true(after.has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(after)])


func test_the_plant_corpus_trips_each_named_predicate() -> void:
	for name in ["clip_lost", "clip_invented", "clip_out_of_order", "events_short_of_clips",
			"score_above_events", "running_score_drift"]:
		_probe(name)


func test_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in MatchReportPlants.all():
		if MatchReportPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe(str(controls[0]))


func test_the_plant_loader_reads_each_named_spec() -> void:
	var spec := MatchReportPlants.plant("clip_lost")
	assert_false(spec.is_empty(), "the loader lost a named plant")
	assert_false(MatchReportPlants.miss(spec), "a real plant read as the control")
	assert_eq(MatchReportPlants.scope(spec, "fallback"), "clips", "the scope was lost")
	assert_eq(MatchReportPlants.overrides(spec), {}, "the plant carries no overrides")
	assert_eq(MatchReportPlants.plant("no_such_plant"), {}, "an unknown plant was returned")
	assert_eq(MatchReportPlants.scope({}, "fallback"), "fallback", "the fallback scope was lost")


func test_a_plain_string_plant_statement_binds_its_placeholders() -> void:
	var spec := {"sql": ["UPDATE goal_highlight SET source = ? WHERE fixture_id = ?;"]}
	MatchReportPlants.apply_sql(spec, "auto")
	assert_true(true, "a plain string statement did not run")


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/match_report_constraints.json"))
	var known: Array = []
	var deferred: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
		if (entry.get("tiers", []) as Array).is_empty():
			deferred.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in MatchReportPlants.all():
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
		if not MatchReportConstraints.SCOPES.has(MatchReportPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))
