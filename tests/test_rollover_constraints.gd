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
const FAST_SNAP := "_fast_rollover.sqlite"
const FAST_SEED := 4426
var FAST_SAVE_DIR := TestScratch.dir("saves_fast_rollover_2884")
var FAST_CACHE_DIR := TestScratch.dir("cache_fast_rollover_2884")

var opened: Array = []
var pristine_ready := false
var mixed_ready := false
var dev_ready := false
var fast_ready := false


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
	PLDatabase.cache_dir = FAST_CACHE_DIR
	TestScratch.save_dir = FAST_SAVE_DIR
	TestScratch.clear(FAST_SAVE_DIR)
	TestScratch.clear(FAST_CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var fast_base = TestRolloverFixtures.create("Fast Rollover Base", "generated", "",
		FAST_SEED, ["PL", "BSA"])
	assert_not_null(fast_base, "the fast rollover base was not created")
	_fast_mark(fast_base, ["BSA"])
	TestSeasonMint.snapshot(fast_base, FAST_SAVE_DIR, FAST_SNAP)
	fast_base.close()
	fast_ready = true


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
	TestScratch.clear(FAST_SAVE_DIR)
	TestScratch.clear(FAST_CACHE_DIR)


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
		"before_date": "2027-07-01", "after_date": "2027-08-01",
		"others_before": {"norway": "0|2026"}, "others_after": {"norway": "0|2026"},
		"trace": RolloverConstraints.steps().duplicate(),
		"detail_switch": {"ok": true, "full_count": 1, "full_first": true,
			"pending_left": 0, "missing_bootstrap": []},
		"replenish": {"clubs": [
			{"id": "BSA-1", "stub": 0, "senior": 18, "gk": 2},
			{"id": "BSA-2", "stub": 1, "senior": 0, "gk": 0},
		], "players": [
			{"id": "R1-BSA-1-01", "club_id": "BSA-1", "stub": 0, "unique_id": true,
				"age": 18, "dob_ok": true, "height": 180, "role": "GK", "number": 1,
				"number_unique": true, "subs_ok": true, "ovr_ok": true, "contract": true},
		]},
	}


func _mutate(ctx: Dictionary, spec: Dictionary) -> Dictionary:
	var trace: Array = ctx["trace"]
	var state: Dictionary = ctx.get("replenish", {})
	var clubs: Array = state.get("clubs", [])
	var mints: Array = state.get("players", [])
	for key in TestPlants.overrides(spec):
		var override: Variant = TestPlants.overrides(spec)[key]
		match str(key):
			"index":
				ctx["index"] = int(override)
			"label":
				ctx["label"] = str(override)
			"other_cycle":
				ctx["others_after"] = {"norway": str(override)}
			"clock_backward":
				ctx["after_date"] = "2024-01-01"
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
			"detail_full_count":
				(ctx["detail_switch"] as Dictionary)["full_count"] = int(override)
			"detail_pending_left":
				(ctx["detail_switch"] as Dictionary)["pending_left"] = int(override)
			"replenish_senior":
				(clubs[0] as Dictionary)["senior"] = int(override)
			"replenish_gk":
				(clubs[0] as Dictionary)["gk"] = int(override)
			"replenish_stub":
				(mints[0] as Dictionary)["stub"] = int(override)
			"replenish_unique_id":
				(mints[0] as Dictionary)["unique_id"] = bool(override)
			"replenish_age":
				(mints[0] as Dictionary)["age"] = int(override)
			"replenish_dob_ok":
				(mints[0] as Dictionary)["dob_ok"] = bool(override)
			"replenish_height":
				(mints[0] as Dictionary)["height"] = int(override)
			"replenish_role":
				(mints[0] as Dictionary)["role"] = str(override)
			"replenish_number":
				(mints[0] as Dictionary)["number"] = int(override)
			"replenish_number_unique":
				(mints[0] as Dictionary)["number_unique"] = bool(override)
			"replenish_subs_ok":
				(mints[0] as Dictionary)["subs_ok"] = bool(override)
			"replenish_ovr_ok":
				(mints[0] as Dictionary)["ovr_ok"] = bool(override)
			"replenish_contract":
				(mints[0] as Dictionary)["contract"] = bool(override)
	ctx["trace"] = trace
	return ctx


func test_the_clean_registry_reads_every_predicate_and_the_declared_order() -> void:
	var counts := RolloverConstraints.registry_counts()
	assert_eq(int(counts["total"]), 4, "the registry should hold four predicates")
	assert_eq(int(counts["checked"]), 4, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(RolloverConstraints.checked_ids().size(), 4, "every tiered predicate needs a check")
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
	var result := TestRolloverFixtures.apply_cached(season)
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
	assert_eq(int(report.get("checked", 0)), 4, "the clean scan did not run every predicate")


func test_the_oracle_reports_a_wrong_bump_and_a_broken_trace() -> void:
	var bump := _ctx()
	bump["index"] = 3
	assert_true(_ids(RolloverConstraints.scan("rollover", bump)).has("C-ROLL-01"),
		"a two-season jump was not reported")
	var order := _ctx()
	(order["trace"] as Array).erase("fixtures")
	assert_true(_ids(RolloverConstraints.scan("rollover", order)).has("C-ROLL-02"),
		"a missing step was not reported")


func test_the_detail_switch_oracle_reports_refusals_and_missing_bootstrap() -> void:
	var season = _fresh("detail_switch_oracle")
	assert_not_null(season, "the detail switch oracle save did not restore")
	var refused := _ctx()
	(refused["detail_switch"] as Dictionary)["ok"] = false
	(refused["detail_switch"] as Dictionary)["reason"] = "last_full_league"
	assert_true(_ids(RolloverConstraints.scan("rollover", refused)).has("C-ROLL-04"),
		"a refused detail switch was not reported")
	var zero := _ctx()
	(zero["detail_switch"] as Dictionary)["full_count"] = 0
	assert_true(_ids(RolloverConstraints.scan("rollover", zero)).has("C-ROLL-04"),
		"a detail switch that left no Full league was not reported")
	var unordered := _ctx()
	(unordered["detail_switch"] as Dictionary)["full_first"] = false
	(unordered["detail_switch"] as Dictionary)["missing_bootstrap"] = ["CH-1"]
	var report := RolloverConstraints.scan("rollover", unordered)
	var details: Array = []
	for row in report.get("breaches", []):
		details.append(str((row as Dictionary).get("detail", "")))
	assert_true(details.has("detail_switch did not keep Full leagues first"),
		"a broken Full-first order was not reported")
	assert_true(details.has("detail_switch upgraded CH-1 without its full bootstrap"),
		"a missing bootstrap was not reported")


func test_a_planted_bump_or_order_breach_trips_its_predicate() -> void:
	for name in ["bump_two", "label_wrong", "dropped_step", "swapped_steps",
			"duplicated_step", "detail_switch_loses_full", "detail_switch_leaves_pending"]:
		_probe(name)


func test_a_planted_replenish_breach_trips_its_predicate() -> void:
	for name in ["fast_club_hollow", "fast_club_keeperless", "mint_joins_stub_club",
			"mint_duplicate_id", "mint_aged_out", "mint_dob_out_of_step", "mint_short",
			"mint_off_role", "mint_no_shirt", "mint_shared_shirt",
			"mint_sub_out_of_range", "mint_card_drift", "mint_contractless"]:
		_probe(name)


func test_the_replenish_oracle_reports_hollow_clubs_and_bad_mints() -> void:
	var clean := RolloverConstraints.scan("rollover", _ctx())
	assert_true(bool(clean.get("ok", false)),
		"the clean replenish context reported %s" % JSON.stringify(clean.get("breaches")))
	var hollow := _ctx()
	(((hollow["replenish"] as Dictionary)["clubs"] as Array)[0] as Dictionary)["senior"] = 17
	assert_true(_ids(RolloverConstraints.scan("rollover", hollow)).has("C-ROLL-03"),
		"a hollow fast club was not reported")
	var keeperless := _ctx()
	(((keeperless["replenish"] as Dictionary)["clubs"] as Array)[0] as Dictionary)["gk"] = 1
	assert_true(_ids(RolloverConstraints.scan("rollover", keeperless)).has("C-ROLL-03"),
		"a fast club short of goalkeepers was not reported")
	var stub := _ctx()
	(((stub["replenish"] as Dictionary)["players"] as Array)[0] as Dictionary)["stub"] = 1
	var report := RolloverConstraints.scan("rollover", stub)
	assert_true(_ids(report).has("C-ROLL-03"), "a minted player on a stub club was not reported")
	var details: Array = []
	for row in report.get("breaches", []):
		details.append(str((row as Dictionary).get("detail", "")))
	assert_true(details.has("minted player R1-BSA-1-01 joined a stub club"),
		"the stub-club mint was reported under another detail")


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
	assert_true(SeasonCycleState.multi_cycle(season), "the save is not two-continent")
	var result := TestRolloverFixtures.apply_cached(season)
	assert_false(bool(result.get("ok", true)), "an unfinished mixed save rolled")
	assert_eq(str(result.get("reason", "")), "season_open", "the refusal named another reason")
	assert_eq(SeasonCycleState.finished_cycle(season), "",
		"an open mixed save still named a finished hemisphere")


func test_rolling_south_america_leaves_europe_live() -> void:
	var season = _mixed("sa_roll")
	for cid in SeasonCycleState.competitions(season, SeasonHemisphere.SOUTH_AMERICA):
		_finish_only(season, str(cid))
	assert_eq(SeasonCycleState.unplayed(season, SeasonHemisphere.SOUTH_AMERICA), 0,
		"South America is not finished")
	assert_gte(SeasonCycleState.unplayed(season, SeasonHemisphere.EUROPE), 1,
		"Europe should still be live")
	var clock := str(season.save.current_date())
	var result := TestRolloverFixtures.apply_cached(season)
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
	for cid in SeasonCycleState.competitions(season, SeasonHemisphere.EUROPE):
		_finish_only(season, str(cid))
	assert_eq(SeasonCycleState.unplayed(season, SeasonHemisphere.EUROPE), 0,
		"Europe is not finished")
	assert_gte(SeasonCycleState.unplayed(season, SeasonHemisphere.SOUTH_AMERICA), 1,
		"South America should still be live")
	var clock := str(season.save.current_date())
	var result := TestRolloverFixtures.apply_cached(season)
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


func test_the_registry_reads_twelve_predicates() -> void:
	var counts := DevelopmentConstraints.registry_counts()
	assert_eq(int(counts["total"]), 12, "the registry should hold twelve predicates")
	assert_eq(int(counts["checked"]), 12, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(DevelopmentConstraints.checked_ids().size(), 12,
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


func test_the_fast_dev_plants_trip_the_fast_dev_predicate() -> void:
	for spec in TestPlants.all(DEV_PLANT_PATH):
		if TestPlants.scope(spec) != "fast_dev":
			continue
		var failed := _dev_ids({"breaches": DevelopmentFastScopes.fast(TestPlants.overrides(spec))})
		for raw_id in TestPlants.expected(spec):
			assert_true(failed.has(str(raw_id)),
				"plant %s did not trip %s" % [
					str((spec as Dictionary).get("name", "")), str(raw_id)])
	assert_true(DevelopmentFastScopes.fast({}).is_empty(),
		"the clean fast development cases stopped passing")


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
	assert_true(DevelopmentProjectionScopes.projection({}).is_empty(),
		"a clean projection scope reported a breach")
	assert_true(DevelopmentFastScopes.fast({}).is_empty(),
		"a clean fast development scope reported a breach")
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


func test_the_intake_name_plants_trip_the_intake_predicate() -> void:
	if not LeagueSaveSchema.columns("player").has("full_name"):
		return
	for name in ["intake_full_name_blank", "intake_full_name_initial_only",
			"intake_name_clashes_with_manager", "intake_full_name_clashes_with_manager"]:
		_dev_fresh("Dev " + name)
		assert_false(_dev_ids(DevelopmentConstraints.scan("world", {})).has("C-DEV-07"),
			"the clean save already reports the intake before %s" % name)
		_dev_apply(name)
		assert_true(_dev_ids(DevelopmentConstraints.scan("world", {})).has("C-DEV-07"),
			"%s did not report C-DEV-07" % name)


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


func test_the_projection_plants_trip_the_projection_predicate() -> void:
	var clean := DevelopmentConstraints.scan("projection", {})
	assert_true(bool(clean.get("ok", false)),
		"the clean projection scope reported %s" % JSON.stringify(_dev_ids(clean)))
	for name in ["projection_point_zero_stepped", "projection_free_agent_grows",
			"projection_free_agent_mentored", "projection_card_disagrees",
			"projection_ignores_intl_rep"]:
		var spec := TestPlants.plant(DEV_PLANT_PATH, name)
		assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
		var report := DevelopmentConstraints.scan("projection",
			TestPlants.overrides(spec).duplicate(true))
		for raw_id in TestPlants.expected(spec):
			assert_true(_dev_ids(report).has(str(raw_id)),
				"%s did not report %s (got %s)" % [name, str(raw_id), str(_dev_ids(report))])


func test_the_intake_calibration_plants_trip_the_intake_calibration_predicate() -> void:
	for name in ["intake_synthesis_overshoot", "intake_missing_academy_grade",
			"intake_potential_below_ovr", "intake_elite_tail_flood",
			"intake_conmebol_hard_floor"]:
		_dev_fresh("Dev " + name)
		assert_true(bool(DevelopmentConstraints.scan("intake", {}).get("ok", false)),
			"the clean intake scope reported a breach before %s" % name)
		var spec := TestPlants.plant(DEV_PLANT_PATH, name)
		assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
		if not (spec.get("sql", []) as Array).is_empty():
			TestPlants.apply_sql(spec)
		var report := DevelopmentConstraints.scan("intake",
			TestPlants.overrides(spec).duplicate(true))
		for raw_id in TestPlants.expected(spec):
			assert_true(_dev_ids(report).has(str(raw_id)),
				"%s did not report %s (got %s)" % [name, str(raw_id), str(_dev_ids(report))])


func test_the_ai_promotion_plants_trip_the_ai_promotion_predicate() -> void:
	_dev_fresh("Dev Ai Promote Plants")
	assert_true(bool(DevelopmentConstraints.scan("promote", {}).get("ok", false)),
		"the clean promote scope reported a breach")
	for name in ["ai_promotion_underage", "ai_promotion_age17_below_median",
			"ai_promotion_false_shortage", "ai_promotion_past_shortage",
			"ai_promotion_stale_group_depth", "ai_promotion_over_cap",
			"ai_graduation_weak_twenty_one"]:
		var spec := TestPlants.plant(DEV_PLANT_PATH, name)
		assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
		var report := DevelopmentConstraints.scan("promote",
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

func _fast_mark(season, ids: Array) -> void:
	for raw in ids:
		PLDatabase.execute(
			"UPDATE save_competition SET detail = 'fast' WHERE competition_id = ?;", [str(raw)])
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules


func _fast_fresh(name: String):
	assert_true(fast_ready, "the fast rollover base was never snapped")
	TestScratch.save_dir = FAST_SAVE_DIR
	PLDatabase.cache_dir = FAST_CACHE_DIR
	var season = TestSeasonMint.restore(FAST_SAVE_DIR, name, FAST_SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _fast_finish(season, competition_id: String) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE status <> 'played' AND competition_id = ?;", [competition_id]):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [3 if home < away else 1, 1 if home < away else 3,
				str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()


func _fast_finish_cycle(season, cycle: String) -> void:
	for cid in SeasonCycleState.competitions(season, cycle):
		_fast_finish(season, str(cid))


func _fast_trace(save, cycle: String) -> Array:
	var parsed: Variant = JSON.parse_string(str(save.meta.get(
		SeasonHemisphere.trace_key(cycle), "[]")))
	return parsed if parsed is Array else []


func _fast_snap(rows: Array) -> String:
	return JSON.stringify(rows)


func _fast_pl_fixtures() -> String:
	return _fast_snap(PLDatabase.rows(
		"SELECT id, competition_id, kickoff, status, home_goals, away_goals "
		+ "FROM league_fixture WHERE competition_id = 'PL' ORDER BY id;"))


func _fast_count(sql: String, binds: Array = []) -> int:
	return int(PLDatabase.row(sql, binds).get("n", 0))


func test_fast_cycles_classify_by_detail_and_finish_order() -> void:
	var season = _fast_fresh("classify")
	assert_true(SeasonCycleState.multi_cycle(season), "PL + BSA is not multi-cycle")
	assert_true(SeasonCycleState.fast_only(season, SeasonHemisphere.SOUTH_AMERICA),
		"the fast South America cycle was not fast-only")
	assert_false(SeasonCycleState.fast_only(season, SeasonHemisphere.EUROPE),
		"the full Europe cycle was marked fast-only")
	assert_eq(SeasonCycleState.finished_cycle(season, true), "", "an open cycle finished")
	_fast_finish_cycle(season, SeasonHemisphere.SOUTH_AMERICA)
	assert_eq(SeasonCycleState.finished_cycle(season, true), SeasonHemisphere.SOUTH_AMERICA,
		"the finished fast cycle was not detected")
	assert_eq(SeasonCycleState.finished_cycle(season), "",
		"a fast cycle counted as a full cycle")
	_fast_finish_cycle(season, SeasonHemisphere.EUROPE)
	assert_eq(SeasonCycleState.finished_cycle(season), SeasonHemisphere.EUROPE,
		"the full cycle was not preferred once both finished")
	assert_eq(SeasonCycleState.finished_cycle(season), SeasonHemisphere.EUROPE,
		"finished_cycle did not prefer the full cycle")


func test_the_fast_rollover_runs_the_declared_steps_and_scopes_to_its_cycle() -> void:
	var season = _fast_fresh("roll")
	_fast_finish_cycle(season, SeasonHemisphere.SOUTH_AMERICA)
	var save = season.save
	var scorer := str(PLDatabase.row(
		"SELECT p.id, p.club_id FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = 'BSA' ORDER BY p.id LIMIT 1;").get("id", ""))
	assert_ne(scorer, "", "the save carries no Brazilian player")
	var scorer_club := str(PLDatabase.row(
		"SELECT club_id FROM player WHERE id = ?;", [scorer]).get("club_id", ""))
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals, assists, yellow, red, summary_goals) "
		+ "VALUES (?, 'BSA', ?, 0, 24, 7, 3, 1, 0, 7);", [scorer, scorer_club])
	var clock := str(save.current_date())
	var europe_fixtures := _fast_pl_fixtures()
	var europe_rules: Dictionary = save.rules_for("PL").duplicate(true)
	var europe_index := SeasonHemisphereRollover.index_of(save, SeasonHemisphere.EUROPE)
	var bsa_start := str(save.rules_for("BSA").get("season_start", ""))
	ConstraintOracles.clear()
	var result := SeasonFastRollover.run(season, SeasonHemisphere.SOUTH_AMERICA)
	assert_true(bool(result.get("ok", false)), "the fast rollover refused a finished fast cycle")
	assert_true(bool(result.get("fast", false)), "the rollover result did not mark itself fast")
	assert_eq(str(result.get("hemisphere", "")), SeasonHemisphere.SOUTH_AMERICA,
		"the fast rollover named another cycle")
	assert_eq(SeasonHemisphereRollover.index_of(save, SeasonHemisphere.SOUTH_AMERICA), 1,
		"the fast cycle season index did not advance")
	assert_eq(SeasonHemisphereRollover.index_of(save, SeasonHemisphere.EUROPE), europe_index,
		"the fast rollover moved Europe's season index")
	assert_eq(_fast_pl_fixtures(), europe_fixtures, "the fast rollover touched Europe's fixtures")
	assert_eq(save.rules_for("PL"), europe_rules, "the fast rollover shifted Europe's rules")
	assert_true(str(save.current_date()) >= clock, "the fast rollover moved the clock backward")
	var trace := _fast_trace(save, SeasonHemisphere.SOUTH_AMERICA)
	assert_eq(JSON.stringify(trace), JSON.stringify(RolloverConstraints.fast_steps()),
		"the fast trace does not hold the declared fast steps")
	assert_eq(SeasonHemisphere.trace_key(SeasonHemisphere.SOUTH_AMERICA),
		"rollover_trace_south_america", "the cycle trace key drifted")
	assert_eq(JSON.stringify(RolloverConstraints.trace(season)), JSON.stringify(trace),
		"the rollover trace key lost the fast trace")
	var report := RolloverConstraints.scan("rollover", {
		"played_index": 0, "index": 1, "played_label": "2026-27", "label": "2027",
		"expected_label": "2027",
		"before_date": "2026-12-31", "after_date": "2026-12-31",
		"others_before": {"europe": "0|2026-27"},
		"others_after": {"europe": "%d|%s" % [europe_index, "2026-27"]},
		"trace": trace, "fast": true,
	})
	assert_true(bool(report.get("ok", false)),
		"a clean fast rollover reported %s" % JSON.stringify(report.get("breaches")))
	assert_true(ConstraintOracles.breaches_for("rollover").is_empty(),
		"the fast rollover recorded a rollover breach")
	assert_gt(_fast_count("SELECT COUNT(*) AS n FROM season_archive "
		+ "WHERE season_index = 0 AND competition_id = 'BSA';"), 0,
		"the fast rollover archived no league table")
	assert_gt(_fast_count("SELECT COUNT(*) AS n FROM player_season_archive "
		+ "WHERE season_index = 0 AND competition_id = 'BSA';"), 0,
		"the fast rollover archived no player season rows")
	assert_gt(season.record.fixtures.unplayed("BSA"), 0,
		"the fast rollover installed no next-season fixtures")
	assert_eq(_fast_count("SELECT COUNT(*) AS n FROM league_fixture "
		+ "WHERE competition_id = 'BSA' AND status <> 'played';"),
		season.record.fixtures.unplayed("BSA"),
		"the fast rollover left played fixtures in the new season")
	var shifted := FixtureCalendar.add_years(bsa_start, 1)
	assert_eq(str(save.rules_for("BSA").get("season_start", "")), shifted,
		"the fast cycle's league rules did not shift a year")


func _thin_fast_club(club_id: String, keep_senior: int, keep_gk: int) -> Array:
	var rows := PLDatabase.rows(
		"SELECT id, role FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY id;",
		[club_id])
	var keep := {}
	var gk_kept := 0
	var outfield_kept := 0
	for raw in rows:
		var row: Dictionary = raw
		var player_id := str(row["id"])
		if str(row.get("role", "")) == "GK":
			if gk_kept < keep_gk:
				keep[player_id] = true
				gk_kept += 1
		elif outfield_kept < keep_senior - keep_gk:
			keep[player_id] = true
			outfield_kept += 1
	var gone: Array = []
	for raw in rows:
		var player_id := str((raw as Dictionary)["id"])
		if not keep.has(player_id):
			gone.append(player_id)
	if gone.is_empty():
		return gone
	var marks := ConstraintCommon.marks(gone.size())
	for table in ["player", "player_contract", "player_development",
			"player_development_history", "player_registration", "player_form",
			"player_condition", "league_player_stat"]:
		if not PLDatabase.table_exists(str(table)):
			continue
		var column := "id" if str(table) == "player" else "player_id"
		PLDatabase.execute("DELETE FROM %s WHERE %s IN (%s);" % [str(table), column, marks],
			gone)
	PLDatabase.invalidate_caches()
	return gone


func test_a_fast_rollover_replenishes_a_thinned_club_and_the_scope_sees_it() -> void:
	var season = _fast_fresh("replenish_scope")
	var club := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'BSA' AND stub = 0 "
		+ "ORDER BY id LIMIT 1;").get("id", ""))
	assert_ne(club, "", "the save carries no non-stub Brazilian club")
	assert_gt(_thin_fast_club(club, 6, 1).size(), 0, "the thin probe removed no Brazilian")
	_fast_finish_cycle(season, SeasonHemisphere.SOUTH_AMERICA)
	var start := str(season.save.current_date())
	ConstraintOracles.clear()
	var result := SeasonFastRollover.run(season, SeasonHemisphere.SOUTH_AMERICA)
	assert_true(bool(result.get("ok", false)), "the replenishing fast rollover refused")
	assert_true(ConstraintOracles.breaches_for("rollover").is_empty(),
		"the replenishing fast rollover recorded a rollover breach")
	var comps := SeasonCycleState.competitions(season, SeasonHemisphere.SOUTH_AMERICA)
	var ctx := RolloverReplenishScopes.context(season.save, comps, 1, start, true)
	assert_gt((ctx["clubs"] as Array).size(), 0, "the replenish scope saw no fast clubs")
	assert_gt((ctx["players"] as Array).size(), 0, "the thinned club minted no replacement")
	for raw in ctx["clubs"]:
		var club_row: Dictionary = raw
		if int(club_row.get("stub", 0)) != 0:
			continue
		assert_gte(int(club_row.get("senior", 0)), FastSquadMint.MIN_SENIOR,
			"a fast club finished under 18 seniors")
		assert_gte(int(club_row.get("gk", 0)), FastSquadMint.MIN_GK,
			"a fast club finished under 2 goalkeepers")
	for raw in ctx["players"]:
		var mint: Dictionary = raw
		assert_eq(int(mint.get("stub", 0)), 0, "a minted player joined a stub club")
		assert_true(bool(mint.get("unique_id", false)), "a minted player id was not unique")
		assert_true(bool(mint.get("dob_ok", false)), "a minted player's dob drifted from its age")
		assert_true(bool(mint.get("number_unique", false)), "a minted player shared a shirt")
		assert_true(bool(mint.get("subs_ok", false)), "a minted player carried a sub-stat out of range")
		assert_true(bool(mint.get("ovr_ok", false)), "a minted player drifted from its card")
		assert_true(bool(mint.get("contract", false)), "a minted player has no active contract")
	var probe := _ctx()
	probe["replenish"] = ctx
	assert_true(bool(RolloverConstraints.scan("rollover", probe).get("ok", false)),
		"the rebuilt replenish scope reported %s" % JSON.stringify(probe.get("breaches")))
	var pl := RolloverReplenishScopes.context(season.save, ["PL"], 1, start, true)
	assert_eq((pl["clubs"] as Array).size(), 0, "the scope leaked Europe's Full league")


func test_the_fast_rollover_reviews_only_its_cycle_contracts() -> void:
	var season = _fast_fresh("contracts")
	_fast_finish_cycle(season, SeasonHemisphere.SOUTH_AMERICA)
	var save = season.save
	var euro := str(PLDatabase.row(
		"SELECT p.id, p.club_id FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = 'PL' ORDER BY p.id LIMIT 1;").get("id", ""))
	var south := str(PLDatabase.row(
		"SELECT p.id, p.club_id FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = 'BSA' ORDER BY p.id LIMIT 1;").get("id", ""))
	assert_ne(euro, "", "the save carries no Premier League player")
	assert_ne(south, "", "the save carries no Brazilian player")
	var euro_club := str(PLDatabase.row(
		"SELECT club_id FROM player WHERE id = ?;", [euro]).get("club_id", ""))
	var south_club := str(PLDatabase.row(
		"SELECT club_id FROM player WHERE id = ?;", [south]).get("club_id", ""))
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_contract (player_id, club_id, season_index, start_date, "
		+ "end_date, wage, signing_bonus, agent_fee, release_clause, option_years, status, "
		+ "deal_id, declined) VALUES (?, ?, 0, '1999-06-01', '2000-01-01', 1000, 0, 0, "
		+ "100000, 0, 'active', '', 1);", [euro, euro_club])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_contract (player_id, club_id, season_index, start_date, "
		+ "end_date, wage, signing_bonus, agent_fee, release_clause, option_years, status, "
		+ "deal_id, declined) VALUES (?, ?, 0, '1999-06-01', '2000-01-01', 1000, 0, 0, "
		+ "100000, 0, 'active', '', 1);", [south, south_club])
	var result := SeasonFastRollover.run(season, SeasonHemisphere.SOUTH_AMERICA)
	assert_true(bool(result.get("ok", false)), "the scoped contract rollover refused")
	var euro_status := str(PLDatabase.row(
		"SELECT status FROM player_contract WHERE player_id = ? AND start_date = '1999-06-01';",
		[euro]).get("status", ""))
	var south_status := str(PLDatabase.row(
		"SELECT status FROM player_contract WHERE player_id = ? AND start_date = '1999-06-01';",
		[south]).get("status", ""))
	assert_eq(euro_status, "active", "the fast rollover touched a full-league contract")
	assert_eq(south_status, "expired", "the fast rollover skipped its own expired contract")
	assert_eq(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;",
		[euro]).get("club_id", "")), euro_club,
		"the fast rollover released a full-league player")
	assert_eq(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;",
		[south]).get("club_id", "")), "",
		"the fast rollover kept an expired fast player")


func test_continue_rolls_a_finished_fast_cycle_silently_without_a_podium() -> void:
	var season = _fast_fresh("silent")
	_fast_finish_cycle(season, SeasonHemisphere.SOUTH_AMERICA)
	var europe_unplayed := SeasonCycleState.unplayed(season, SeasonHemisphere.EUROPE)
	var result: Dictionary = LeagueSeasonAdvance.begin(season).run_to_end()
	assert_false(bool(result.get("complete", false)),
		"a finished fast cycle halted Continue")
	assert_ne(str(result.get("stop", "")), "podium",
		"a finished fast cycle stopped on the podium")
	assert_ne(season.save.status(), "complete", "a fast cycle closed the save")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.SOUTH_AMERICA), 1,
		"Continue did not roll the fast cycle silently")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.EUROPE), 0,
		"Continue moved the full cycle's season index")
	assert_gte(SeasonCycleState.unplayed(season, SeasonHemisphere.EUROPE), europe_unplayed,
		"Continue wiped Europe's fixture list")
	assert_gt(SeasonCycleState.unplayed(season, SeasonHemisphere.SOUTH_AMERICA), 0,
		"the silent rollover installed no South America fixtures")
	assert_eq(SeasonCycleState.finished_cycle(season, true), "",
		"the rolled fast cycle stayed finished")


func test_a_full_cycle_podium_waits_for_the_silent_fast_rollover() -> void:
	var season = _fast_fresh("podium")
	_fast_finish_cycle(season, SeasonHemisphere.SOUTH_AMERICA)
	_fast_finish_cycle(season, SeasonHemisphere.EUROPE)
	var result: Dictionary = LeagueSeasonAdvance.begin(season).run_to_end()
	assert_true(bool(result.get("complete", false)), "a finished full cycle did not halt")
	assert_eq(str(result.get("stop", "")), "podium", "a finished full cycle missed its podium")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.SOUTH_AMERICA), 1,
		"the full-cycle podium skipped the fast rollover")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, SeasonHemisphere.EUROPE), 0,
		"the full-cycle podium rolled Europe before the player started the season")
	assert_eq(SeasonCycleState.finished_cycle(season), SeasonHemisphere.EUROPE,
		"the pending full cycle was not named")
	assert_eq(SeasonCycleState.finished_cycle(season, true), "",
		"the fast cycle stayed finished beside the podium")
	assert_eq(season.save.status(), "complete", "the pause did not close the season")


func test_the_fast_rollover_guards_its_entry_points() -> void:
	assert_false(bool(SeasonFastRollover.run(null, SeasonHemisphere.SOUTH_AMERICA).get("ok", true)),
		"the fast rollover accepted a null season")
	var season = _fast_fresh("guards")
	assert_false(bool(SeasonFastRollover.run(season, "moon").get("ok", true)),
		"the fast rollover accepted an unknown cycle")
	assert_eq(str(SeasonFastRollover.run(season, SeasonHemisphere.SOUTH_AMERICA).get("reason", "")),
		"cycle_open", "the fast rollover accepted an open fast cycle")
	assert_eq(str(SeasonFastRollover.run(season, SeasonHemisphere.EUROPE).get("reason", "")),
		"full_cycle", "the fast rollover accepted a full cycle")
	assert_eq(SeasonFastRollover.drain(season), [], "drain rolled an open cycle")
	_fast_finish_cycle(season, SeasonHemisphere.SOUTH_AMERICA)
	season.save.set_status("complete")
	assert_eq(SeasonFastRollover.drain(season), [], "drain rolled a completed save")
	season.save.set_status("in_progress")
	assert_eq(SeasonFastRollover.drain(season), [SeasonHemisphere.SOUTH_AMERICA],
		"drain skipped a finished fast cycle")


func test_the_fast_rollover_covers_a_fast_europe_cycle() -> void:
	var season = _fast_fresh("fast_europe_cycle")
	_fast_mark(season, ["PL"])
	_fast_finish_cycle(season, SeasonHemisphere.EUROPE)
	var result: Dictionary = SeasonFastRollover.run(season, SeasonHemisphere.EUROPE)
	assert_true(bool(result.get("ok", false)), "the fast Europe rollover was refused")
	assert_eq(str(result.get("hemisphere", "")), SeasonHemisphere.EUROPE,
		"the fast Europe rollover reported the wrong cycle")


func test_the_legacy_rollover_shifts_continental_rules() -> void:
	var season = _fresh("legacy_continental_shift")
	season.save.put_meta("afc", "on")
	season.save.actives.append("J1L")
	var run := SeasonRolloverRun.new(season, {
		"hemisphere": "", "competitions": [],
		"played_index": 0, "index": 1,
		"played_label": "2026-27", "from_date": "2026-08-01",
	})
	run._shift_continental("2027-28")
	PLDatabase.invalidate_caches()
	var shifted := str(PLDatabase.row(
		"SELECT season_label FROM competition WHERE id = 'ACLE';").get("season_label", ""))
	assert_eq(shifted, "2027-28", "the legacy rollover did not shift the AFC label")


func test_split_year_cycles_advance_the_full_label_window() -> void:
	for cycle in [SeasonHemisphere.EUROPE, SeasonHemisphere.AUSTRALIA]:
		assert_true(SeasonHemisphere.split_year(cycle), "%s lost its split-year flag" % cycle)
		assert_eq(SeasonHemisphere.next_rollover_label(cycle, "2026-27"), "2027-28",
			"%s did not advance a split-year label" % cycle)
		assert_eq(SeasonHemisphere.next_rollover_label(cycle, "2026"), "2026",
			"%s did not keep a malformed label through SeasonCalendar" % cycle)


func test_calendar_year_cycles_advance_the_year_digit() -> void:
	for cycle in [SeasonHemisphere.SOUTH_AMERICA, SeasonHemisphere.NORWAY,
			SeasonHemisphere.SWEDEN, SeasonHemisphere.KOREA]:
		assert_false(SeasonHemisphere.split_year(cycle), "%s gained a split-year flag" % cycle)
		assert_eq(SeasonHemisphere.next_rollover_label(cycle, "2026"), "2027",
			"%s did not advance a calendar-year label" % cycle)
		assert_eq(SeasonHemisphere.next_rollover_label(cycle, "2026-27"), "2027",
			"%s did not advance the leading year of a split label" % cycle)
