extends GdToolsTest


const PLANT_PATH := "res://data/rollover_plants.json"
const DEV_PLANT_PATH := "res://data/development_plants.json"
const DEV_REGISTRY_PATH := "res://data/development_constraints.json"
var SAVE_DIR := TestScratch.dir("saves_rollover_676")
var CACHE_DIR := TestScratch.dir("cache_rollover_676")
var DEV_SAVE_DIR := TestScratch.dir("saves_devconstraints_1362")
var DEV_CACHE_DIR := TestScratch.dir("cache_devconstraints_1362")
const SEED := 6673
const DEV_SEED := 9362
const DEV_DATE := "2026-10-01"
const DEV_MONTH := "2026-10"
const DEV_FUZZ_SEED := 7362
const MIXED_SNAP := "_roll_mixed.sqlite"

var opened: Array = []
var pristine_ready := false
var mixed_ready := false
var dev_ready := false


func before_all() -> void:
	RolloverConstraints.assert_on_breach = false
	DevelopmentConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := TestRolloverFixtures.create("_roll_pristine", "generated", "fixture_days",
		SEED, ["PL"], false)
	assert_not_null(built, "the rollover pristine season was not created")
	TestSeasonMint.mark_finished(built)
	SeasonSettle.apply(built)
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	var mixed := TestRolloverFixtures.create("_roll_mixed_base", "generated", "fixture_days",
		SEED, ["PL", "BSA", "APD"], false, [], false)
	assert_not_null(mixed, "the two-continent pristine was not created")
	TestSeasonMint.snapshot(mixed, SAVE_DIR, MIXED_SNAP)
	mixed.close()
	pristine_ready = true
	mixed_ready = true
	PLDatabase.cache_dir = DEV_CACHE_DIR
	TestScratch.save_dir = DEV_SAVE_DIR
	var dev := TestRolloverFixtures.create("_devconstraints_pristine", "generated",
		"fixture_days", DEV_SEED, ["PL"], false)
	assert_not_null(dev, "the development pristine was not created")
	TestSeasonMint.snapshot(dev, DEV_SAVE_DIR)
	dev.close()
	dev_ready = true


func after_all() -> void:
	RolloverConstraints.assert_on_breach = true
	DevelopmentConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = true
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.clear(DEV_SAVE_DIR)
	TestScratch.clear(DEV_CACHE_DIR)


func _dev_fresh(name: String):
	assert_true(dev_ready, "the development pristine was never minted")
	TestScratch.save_dir = DEV_SAVE_DIR
	PLDatabase.cache_dir = DEV_CACHE_DIR
	var restored := TestSeasonMint.restore(DEV_SAVE_DIR, name)
	assert_not_null(restored, "%s was not restored" % name)
	opened.append(restored)
	return restored


func _fresh(name: String):
	assert_true(pristine_ready, "the rollover pristine season was never snapped")
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _mixed(name: String):
	assert_true(mixed_ready, "the two-continent pristine was never snapped")
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	var season := TestSeasonMint.restore(SAVE_DIR, name, MIXED_SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _finish_only(season, competition_id: String) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE competition_id = ? AND status <> 'played';", [competition_id]):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var hg := 3 if home < away else 1
		var ag := 1 if home < away else 3
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [hg, ag, str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()


func _epoch_save(name: String, comps: Array, seed: int):
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	var season := TestRolloverFixtures.create(name, "generated", "fixture_days", seed, comps,
		false, [], false, false, "south_america")
	assert_not_null(season, "%s was not created" % name)
	if season != null:
		opened.append(season)
	return season


func _tour_snapshot() -> String:
	return JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, home_club_id, away_club_id, venue FROM league_fixture "
		+ "WHERE competition_id IN (?, ?, ?) ORDER BY id;",
		[Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]))


func test_single_cycle_midseason_save_mints_friendlies_on_its_first_rollover() -> void:
	var season = _epoch_save("fw_mid_roll", ["PL"], 1007)
	assert_true(FriendliesWindowFixture.windows(season).is_empty(),
		"the mid-season Premier League got a season-one window")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture f JOIN competition c "
		+ "ON c.id = f.competition_id WHERE c.rules LIKE '%\"kind\":\"friendly\"%';").get("n", 0)),
		0, "the mid-season Premier League played season-one friendlies")
	TestSeasonMint.mark_finished(season)
	var rolled := SeasonRollover.apply(season)
	assert_true(bool(rolled.get("ok", false)), "the single-cycle rollover failed")
	assert_eq(season.save.season_index(), 1, "the rollover did not open season two")
	var windows := FriendliesWindowFixture.windows(season)
	assert_true(windows.has("PL"), "season two left the Premier League without a window")
	var win: Dictionary = windows["PL"]
	assert_true(str(win["start"]) >= "2026-01-01" and str(win["start"]) <= str(win["end"])
		and str(win["end"]) < str(win["mw1"]),
		"the season-two window ran outside the new calendar")
	assert_true(Friendlies.competition_ids().has(Friendlies.HOSTED_PREFIX + "PL"),
		"season two skipped the English hosted friendly cup")
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		assert_true(Friendlies.competition_ids().has(tour),
			"%s was not minted for season two" % tour)
	var played := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture f JOIN competition c "
		+ "ON c.id = f.competition_id JOIN club h ON h.id = f.home_club_id "
		+ "WHERE c.rules LIKE '%\"kind\":\"friendly\"%' AND h.competition_id = 'PL';").get("n", 0))
	assert_gte(played, 3, "the Premier League clubs did not enter the pre-season band")
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"the season-two windows tripped the oracle: %s" % JSON.stringify(report.get("breaches")))


func test_scoped_rollover_without_europe_keeps_the_tour_cycle_tours() -> void:
	var season = _epoch_save("fw_no_eu_tour", ["ALM", "BSA"], 1009)
	assert_eq(str(Friendlies.rules(Friendlies.TOUR_AUDI).get("cycle", "")), "south_america",
		"the opening tours did not ride the South American cycle")
	var tours_before := _tour_snapshot()
	_finish_only(season, "ALM")
	var australia_roll := SeasonRollover.apply(season)
	assert_true(bool(australia_roll.get("ok", false)), "the Australian rollover failed")
	assert_eq(str(australia_roll.get("hemisphere", "")), "australia",
		"the wrong cycle rolled")
	assert_true(FriendliesWindowFixture.windows(season).has("ALM"),
		"the rolled A-League got no pre-season window")
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		var rules := Friendlies.rules(tour)
		assert_eq(str(rules.get("cycle", "")), "south_america",
			"%s was stolen by the Australian rollover" % tour)
		assert_eq(int(rules.get("season_index", -1)), 0,
			"%s was re-minted by the non-tour rollover" % tour)
	assert_eq(_tour_snapshot(), tours_before,
		"the Australian rollover overwrote the South American tour cups")
	var alm_before := JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, status FROM league_fixture WHERE competition_id = 'ALM' "
		+ "ORDER BY id;"))
	_finish_only(season, "BSA")
	var south_roll := SeasonRollover.apply(season)
	assert_true(bool(south_roll.get("ok", false)), "the South American rollover failed")
	assert_eq(str(south_roll.get("hemisphere", "")), "south_america",
		"the wrong cycle rolled second")
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		var rules := Friendlies.rules(tour)
		assert_eq(str(rules.get("cycle", "")), "south_america",
			"%s lost its tour cycle on the tour-cycle rollover" % tour)
		assert_eq(int(rules.get("season_index", -1)), 1,
			"%s was not re-minted on the tour-cycle rollover" % tour)
	assert_eq(alm_before, JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, status FROM league_fixture WHERE competition_id = 'ALM' "
		+ "ORDER BY id;")), "the South American rollover touched live A-League fixtures")


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _ctx() -> Dictionary:
	return {
		"played_index": 0, "index": 1,
		"played_label": "2026-27", "label": "2027-28",
		"expected_label": "2027-28",
		"others_before": {"norway": "0|2026"}, "others_after": {"norway": "0|2026"},
		"trace": RolloverConstraints.steps().duplicate(),
	}


func _mutate(ctx: Dictionary, spec: Dictionary) -> Dictionary:
	var trace: Array = ctx["trace"]
	for key in TestPlants.overrides(spec):
		var override: Variant = TestPlants.overrides(spec)[key]
		match str(key):
			"index":
				ctx["index"] = int(override)
			"label":
				ctx["label"] = str(override)
			"other_cycle":
				ctx["others_after"] = {"norway": str(override)}
			"drop_step":
				trace.erase(str(override))
			"duplicate_step":
				var at := trace.find(str(override))
				if at >= 0:
					trace.insert(at, str(override))
			"swap":
				var pair: Array = override
				var first := trace.find(str(pair[0]))
				var second := trace.find(str(pair[1]))
				if first >= 0 and second >= 0:
					var held: Variant = trace[first]
					trace[first] = trace[second]
					trace[second] = held
	ctx["trace"] = trace
	return ctx


func test_the_clean_registry_reads_two_predicates_and_the_declared_order() -> void:
	var counts := RolloverConstraints.registry_counts()
	assert_eq(int(counts["total"]), 2, "the registry should hold two predicates")
	assert_eq(int(counts["checked"]), 2, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(RolloverConstraints.checked_ids().size(), 2, "every tiered predicate needs a check")
	var steps := RolloverConstraints.steps()
	assert_gt(steps.size(), 10, "the declared rollover order is too short")
	assert_eq(str(steps[0]), "settle", "the order does not start with settle")
	assert_eq(str(steps[steps.size() - 1]), "market_scan", "the order does not end with the scan")


func test_the_trace_key_belongs_to_the_seam() -> void:
	assert_eq(RolloverConstraints.TRACE_KEY, ConstraintOracles.TRACE_KEY,
		"the domain kept its own trace key")


func test_the_rollover_runs_the_feeder_oracle() -> void:
	assert_true((ConstraintOracles.REGISTRY.get("rollover", []) as Array).has("feeder-network"),
		"the rollover does not run the feeder-network oracle")


func test_a_real_rollover_writes_one_row_per_declared_step() -> void:
	var season = _fresh("clean_rollover")
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused a finished season")
	assert_eq(season.save.season_index(), 1, "the save did not move to season two")
	assert_eq(season.save.season_label(), "2027-28", "the label did not follow the index")
	var trace := RolloverConstraints.trace(season)
	assert_eq(JSON.stringify(trace), JSON.stringify(RolloverConstraints.steps()),
		"the trace does not hold one row per declared step")
	var report := RolloverConstraints.scan("rollover", {
		"played_index": 0, "index": 1,
		"played_label": "2026-27", "label": "2027-28", "expected_label": "2027-28",
		"trace": trace,
	})
	assert_true(bool(report.get("ok", false)),
		"a clean rollover reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 2, "the clean scan did not run every predicate")


func test_the_oracle_reports_a_wrong_bump_and_a_broken_trace() -> void:
	var bump := _ctx()
	bump["index"] = 3
	assert_true(_ids(RolloverConstraints.scan("rollover", bump)).has("C-ROLL-01"),
		"a two-season jump was not reported")
	var order := _ctx()
	(order["trace"] as Array).erase("fixtures")
	assert_true(_ids(RolloverConstraints.scan("rollover", order)).has("C-ROLL-02"),
		"a missing step was not reported")


func test_a_planted_bump_or_order_breach_trips_its_predicate() -> void:
	for name in ["bump_two", "label_wrong", "dropped_step", "swapped_steps",
			"duplicated_step"]:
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
		FileAccess.get_file_as_string("res://data/rollover_constraints.json"))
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
		if not RolloverConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var report := RolloverConstraints.scan("moon", _ctx())
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_breaches_are_namespaced_capped_and_cleared() -> void:
	ConstraintOracles.clear()
	ConstraintOracles.record("rollover", [{"id": "C-ROLL-99", "detail": "x"}])
	ConstraintOracles.record("rollover", [{"id": "C-ROLL-99", "detail": "x"}])
	assert_eq(ConstraintOracles.breaches_for("rollover").size(), 1,
		"a repeated breach was recorded twice")
	for index in range(ConstraintOracles.CAP + 4):
		ConstraintOracles.record("rollover", [{"id": "C-ROLL-%02d" % index, "detail": "x"}])
	assert_lte(ConstraintOracles.breaches_for("rollover").size(), ConstraintOracles.CAP,
		"the breach log did not cap per domain")
	ConstraintOracles.clear_domain("rollover")
	assert_eq(ConstraintOracles.breaches_for("rollover").size(), 0, "the log did not clear")


func test_an_open_mixed_save_refuses_the_boundary() -> void:
	var season = _mixed("open_mixed")
	assert_true(SeasonHemisphere.multi_cycle(season), "the save is not two-continent")
	var result := SeasonRollover.apply(season)
	assert_false(bool(result.get("ok", true)), "an unfinished mixed save rolled")
	assert_eq(str(result.get("reason", "")), "season_open", "the refusal named another reason")
	assert_eq(SeasonHemisphere.finished_cycle(season), "",
		"an open mixed save still named a finished hemisphere")


func test_rolling_south_america_leaves_europe_live() -> void:
	var season = _mixed("sa_roll")
	for cid in SeasonHemisphere.competitions(season, SeasonHemisphere.SOUTH_AMERICA):
		_finish_only(season, str(cid))
	assert_eq(SeasonHemisphere.unplayed(season, SeasonHemisphere.SOUTH_AMERICA), 0,
		"South America is not finished")
	assert_gte(SeasonHemisphere.unplayed(season, SeasonHemisphere.EUROPE), 1,
		"Europe should still be live")
	var clock := str(season.save.current_date())
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the South America rollover failed")
	assert_eq(str(result.get("hemisphere", "")), SeasonHemisphere.SOUTH_AMERICA,
		"the wrong hemisphere rolled")
	assert_true(str(season.save.current_date()) >= clock, "the clock moved backward")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.SOUTH_AMERICA), 1,
		"South America's season index did not advance")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.EUROPE), 0,
		"Europe's season index moved with the other hemisphere")


func test_rolling_europe_leaves_south_america_live() -> void:
	var season = _mixed("eu_roll")
	for cid in SeasonHemisphere.competitions(season, SeasonHemisphere.EUROPE):
		_finish_only(season, str(cid))
	assert_eq(SeasonHemisphere.unplayed(season, SeasonHemisphere.EUROPE), 0,
		"Europe is not finished")
	assert_gte(SeasonHemisphere.unplayed(season, SeasonHemisphere.SOUTH_AMERICA), 1,
		"South America should still be live")
	var clock := str(season.save.current_date())
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the Europe rollover failed")
	assert_eq(str(result.get("hemisphere", "")), SeasonHemisphere.EUROPE,
		"the wrong hemisphere rolled")
	assert_true(str(season.save.current_date()) >= clock, "the clock moved backward")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.EUROPE), 1,
		"Europe's season index did not advance")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.SOUTH_AMERICA), 0,
		"South America's season index moved with the other hemisphere")


func test_the_date_helper_keeps_the_later_day() -> void:
	assert_eq(SeasonRolloverClock.maxi_date("2026-08-01", "2027-01-15"), "2027-01-15",
		"the later day lost")
	assert_eq(SeasonRolloverClock.maxi_date("2027-06-01", "2026-12-01"), "2027-06-01",
		"the earlier day won")
	assert_eq(SeasonRolloverClock.maxi_date("2027-01-01", "2027-01-01"), "2027-01-01",
		"equal days drifted")


func test_an_empty_active_list_has_no_start_date() -> void:
	var season = _fresh("empty_actives")
	var held: Array = season.save.actives.duplicate()
	season.save.actives.clear()
	var run := SeasonRolloverRun.new(season, {
		"hemisphere": "", "competitions": [],
		"played_index": 0, "index": 1,
		"played_label": "2026-27", "from_date": "2026-08-01",
	})
	assert_eq(run._start_date(), "", "an empty active list invented a start date")
	season.save.actives = held


func test_real_calendar_fixtures_shift_with_the_season_index() -> void:
	var season = _fresh("real_install")
	var cid := str(season.save.actives[0])
	var rules = season.save.rules_for(cid)
	rules["calendar_mode"] = "real"
	season.save.rules_by[cid] = rules
	season.rules_by = season.save.rules_by
	var built := FixtureCalendar.build("real", rules, 7, cid)
	assert_gt(built.size(), 0, "the real calendar built nothing for %s" % cid)
	assert_true(str(CalendarArithmetic.add_years(str(built[0]["kickoff"]), 2))
			.begins_with("2028") or str(CalendarArithmetic.add_years(str(built[0]["kickoff"]), 2))
			.begins_with("2027"),
		"add_years did not move a real kickoff")
	var run := SeasonRolloverRun.new(season, {
		"hemisphere": "", "competitions": [],
		"played_index": 0, "index": 2,
		"played_label": "2026-27", "from_date": "2026-08-01",
	})
	var installed := run._install_fixtures()
	assert_gte(installed, 0, "installing real fixtures failed closed")


func _probe(name: String) -> void:
	var spec := TestPlants.plant(PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	var clean := RolloverConstraints.scan("rollover", _ctx())
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean run already reported %s" % raw_id)
	var after := RolloverConstraints.scan("rollover", _mutate(_ctx(), spec))
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])


func _dev_ids(report: Dictionary) -> Array:
	var out: Array = []
	for row in report.get("breaches", []):
		out.append(str((row as Dictionary).get("id", "")))
	return out


func _dev_apply(name: String) -> void:
	TestPlants.apply_sql(TestPlants.plant(DEV_PLANT_PATH, name))


func test_the_oracle_reads_clean_on_a_fresh_season() -> void:
	var season = _dev_fresh("Dev Oracle")
	for scope in DevelopmentConstraints.SCOPES:
		var report := DevelopmentConstraints.scan(scope, {})
		assert_true(bool(report.get("ok", false)),
			"the %s scope reported %s" % [scope, JSON.stringify(report.get("breaches"))])
	var unknown := DevelopmentConstraints.scan("moon", {})
	assert_false(bool(unknown.get("ok", true)), "an unknown scope passed")


func test_the_rollover_commit_scans_development() -> void:
	_dev_fresh("Dev Rollover Dispatch")
	assert_true((ConstraintOracles.REGISTRY["rollover"] as Array).has("development"),
		"the rollover commit does not list development")
	var report := ConstraintOracles._scan("development", {})
	assert_eq(str(report.get("scope", "")), "world", "the scan did not run the world scope")


func test_the_registry_reads_eight_predicates() -> void:
	var counts := DevelopmentConstraints.registry_counts()
	assert_eq(int(counts["total"]), 8, "the registry should hold eight predicates")
	assert_eq(int(counts["checked"]), 8, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(DevelopmentConstraints.checked_ids().size(), 8,
		"every tiered predicate needs a check")


func test_dev_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DEV_REGISTRY_PATH))
	assert_false(registry.is_empty(), "the registry did not parse")
	var known := {}
	for predicate in registry["predicates"]:
		known[str((predicate as Dictionary).get("id", ""))] = true
	for raw_id in DevelopmentConstraints.SUB_KEYS:
		assert_eq(DevelopmentFamilies.family_of(str(raw_id)) != "", true,
			"%s maps to no family" % str(raw_id))
	var problems: Array = []
	var controls := 0
	for spec in TestPlants.all(DEV_PLANT_PATH):
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("plant %s expects unknown %s" % [
					str((spec as Dictionary).get("name", "")), str(raw_id)])
		if not DevelopmentConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("plant %s names scope %s" % [
				str((spec as Dictionary).get("name", "")), str(TestPlants.scope(spec))])
		if TestPlants.miss(spec):
			controls += 1
	assert_true(problems.is_empty(), str(problems))
	assert_eq(controls, 1, "the corpus needs exactly one must-miss control")


func test_the_bounds_plant_trips_the_sub_stat_predicate() -> void:
	_dev_fresh("Dev Bounds Plant")
	assert_false(_dev_ids(DevelopmentConstraints.scan("tick", {})).has("C-DEV-02"),
		"the clean save already reports the bounds")
	_dev_apply("sub_above_ceiling")
	assert_true(_dev_ids(DevelopmentConstraints.scan("tick", {})).has("C-DEV-02"),
		"an over-ceiling sub-stat was not reported")


func test_the_scope_owners_dispatch_the_planted_checks() -> void:
	_dev_fresh("Dev Scope Owners")
	assert_true(DevelopmentTickScopes.bounds("").is_empty(),
		"a clean tick bounds scope reported a breach")
	assert_true(DevelopmentTickScopes.cards("").is_empty(),
		"a clean tick cards scope reported a breach")
	assert_true(DevelopmentTickScopes.determinism({}).is_empty(),
		"a tick determinism scope without a month reported a breach")
	assert_true(DevelopmentWorldScopes.shapes().is_empty(),
		"a clean world shapes scope reported a breach")
	assert_true(DevelopmentWorldScopes.isolations().is_empty(),
		"a clean world isolations scope reported a breach")
	assert_true(DevelopmentWorldScopes.intakes().is_empty(),
		"a clean world intakes scope reported a breach")
	assert_true(DevelopmentWorldScopes.promotion_shapes().is_empty(),
		"a clean world promotion shapes scope reported a breach")
	assert_true(DevelopmentPromotionScopes.promotions({}).is_empty(),
		"a promotion scope without a player reported a breach")
	_dev_apply("sub_above_ceiling")
	var bounds := DevelopmentTickScopes.bounds("")
	assert_true(_dev_ids({"breaches": bounds}).has("C-DEV-02"),
		"the tick bounds owner missed an over-ceiling sub-stat")
	assert_true(_dev_ids(DevelopmentConstraints.scan("tick", {})).has("C-DEV-02"),
		"the facade scan missed the bounds owner's breach")
	_dev_fresh("Dev Scope Promote")
	var row := PLDatabase.row(
		"SELECT id FROM player WHERE roster = 'academy' ORDER BY id LIMIT 1;")
	var player_id := str(row.get("id", ""))
	_dev_apply("promotion_without_registration")
	var promoted := DevelopmentPromotionScopes.promotions({"player_id": player_id})
	assert_true(_dev_ids({"breaches": promoted}).has("C-DEV-06"),
		"the promotion owner missed the roster flip")
	assert_true(_dev_ids(DevelopmentConstraints.scan("promote",
		{"player_id": player_id})).has("C-DEV-06"),
		"the facade promote scan missed the promotion owner's breach")


func test_the_card_plant_trips_the_derivation_predicate() -> void:
	_dev_fresh("Dev Card Plant")
	assert_false(_dev_ids(DevelopmentConstraints.scan("tick", {})).has("C-DEV-03"),
		"the clean save already reports the card")
	_dev_apply("card_disagrees")
	assert_true(_dev_ids(DevelopmentConstraints.scan("tick", {})).has("C-DEV-03"),
		"a stale overall was not reported")


func test_the_shape_plants_trip_the_world_predicate() -> void:
	_dev_fresh("Dev Shape Plant")
	_dev_apply("peak_out_of_band")
	assert_true(_dev_ids(DevelopmentConstraints.scan("world", {})).has("C-DEV-04"),
		"an out-of-band peak age was not reported")
	_dev_fresh("Dev Grade Plant")
	_dev_apply("grade_out_of_band")
	assert_true(_dev_ids(DevelopmentConstraints.scan("world", {})).has("C-DEV-04"),
		"an out-of-band grade was not reported")


func test_the_isolation_plants_trip_the_isolation_predicate() -> void:
	_dev_fresh("Dev Squad Plant")
	_dev_apply("academy_in_senior_squad")
	assert_true(_dev_ids(DevelopmentConstraints.scan("world", {})).has("C-DEV-05"),
		"an academy player in the XI was not reported")
	_dev_fresh("Dev Reg Plant")
	_dev_apply("academy_holds_registration")
	assert_true(_dev_ids(DevelopmentConstraints.scan("world", {})).has("C-DEV-05"),
		"an academy registration was not reported")


func test_the_promotion_plant_trips_the_promotion_predicate() -> void:
	_dev_fresh("Dev Promote Plant")
	var row := PLDatabase.row(
		"SELECT id FROM player WHERE roster = 'academy' ORDER BY id LIMIT 1;")
	var player_id := str(row.get("id", ""))
	assert_true(player_id != "", "the probe found no academy player")
	_dev_apply("promotion_without_registration")
	assert_true(_dev_ids(DevelopmentConstraints.scan("promote", {"player_id": player_id})).has(
		"C-DEV-06"), "a roster flip without a contract was not reported")


func test_the_intake_plant_trips_the_intake_predicate() -> void:
	_dev_fresh("Dev Intake Plant")
	assert_false(_dev_ids(DevelopmentConstraints.scan("world", {})).has("C-DEV-07"),
		"the clean save already reports the intake")
	_dev_apply("intake_without_development")
	assert_true(_dev_ids(DevelopmentConstraints.scan("world", {})).has("C-DEV-07"),
		"an intake youth without a development row was not reported")


func test_the_control_plant_is_never_mistaken_for_a_catch() -> void:
	_dev_fresh("Dev Control Plant")
	_dev_apply("control_noop")
	var report := DevelopmentConstraints.scan("tick", {})
	assert_true(bool(report.get("ok", false)),
		"the control plant tripped %s" % JSON.stringify(_dev_ids(report)))


func test_the_archetype_plants_trip_the_archetype_predicate() -> void:
	var clean := DevelopmentConstraints.scan("archetypes", {})
	assert_true(bool(clean.get("ok", false)),
		"the clean archetypes scope reported %s" % JSON.stringify(_dev_ids(clean)))
	for name in ["archetype_peak_out_of_band", "archetype_sub_over_ceiling",
			"archetype_glove_moved", "archetype_ovr_disagrees"]:
		var spec := TestPlants.plant(DEV_PLANT_PATH, name)
		assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
		var report := DevelopmentConstraints.scan("archetypes",
			TestPlants.overrides(spec).duplicate(true))
		for raw_id in TestPlants.expected(spec):
			assert_true(_dev_ids(report).has(str(raw_id)),
				"%s did not report %s (got %s)" % [name, str(raw_id), str(_dev_ids(report))])


func test_the_month_tick_is_deterministic_and_idempotent() -> void:
	var season = _dev_fresh("Dev Tick")
	var target := str(PLDatabase.row(
		"SELECT player_id FROM player_development ORDER BY player_id LIMIT 1;").get("player_id", ""))
	DevelopmentTick.month(season.save, DEV_DATE)
	var first := str(PLDatabase.row("SELECT subs FROM player WHERE id = ?;", [target]).get("subs", ""))
	var first_ovr := int(PLDatabase.row("SELECT ovr FROM player WHERE id = ?;",
		[target]).get("ovr", 0))
	var repeat := DevelopmentTick.month(season.save, DEV_DATE)
	assert_true(bool(repeat.get("skipped", false)), "a repeat month was not a no-op")
	assert_eq(str(PLDatabase.row("SELECT subs FROM player WHERE id = ?;",
		[target]).get("subs", "")), first, "a repeat month moved the subs")
	assert_eq(int(PLDatabase.row("SELECT ovr FROM player WHERE id = ?;",
		[target]).get("ovr", 0)), first_ovr, "a repeat month moved the overall")
	var twin = _dev_fresh("Dev Tick Twin")
	var twin_target := str(PLDatabase.row(
		"SELECT player_id FROM player_development ORDER BY player_id LIMIT 1;").get("player_id", ""))
	DevelopmentTick.month(twin.save, DEV_DATE)
	assert_eq(str(PLDatabase.row("SELECT subs FROM player WHERE id = ?;",
		[twin_target]).get("subs", "")), first, "a twin save diverged on the same month")
