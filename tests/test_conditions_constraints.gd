extends GdToolsTest


const HOME := "ENG-MCI1"
const AWAY := "ENG-IPS1"
const CALLERS := [
	"res://scripts/sim/league/league_season_sim.gd",
	"res://scripts/sim/league/league_cup_tie.gd",
	"res://scripts/sim/league/league_tie.gd",
	"res://scripts/sim/league/league_relegation.gd",
	"res://scripts/sim/league/league_serie_b.gd",
]


func before_all() -> void:
	ConditionsConstraints.assert_on_breach = false
	ConditionsConstraints.clear()


func test_the_registry_holds_six_live_predicates() -> void:
	var counts := ConditionsConstraints.registry_counts()
	assert_eq(int(counts["total"]), 6, "the conditions registry should hold six predicates")
	assert_eq(int(counts["deferred"]), 0, "no conditions predicate should be deferred")


func test_the_ladder_and_climate_stay_inside_the_envelope() -> void:
	var ladder := FixtureConditions.ladder()
	var climate := FixtureConditions.climate()
	var total := 0.0
	var weighted := 0.0
	for name in FixtureConditions.ORDER:
		total += float(climate.get(name, 0.0))
		weighted += float(climate.get(name, 0.0)) * float(ladder.get(name, 1.0))
	assert_gt(total, 0.0, "the climate mix is empty")
	assert_almost_eq(weighted / total, 0.986, 0.005, "the climate mean left the documented band")
	assert_almost_eq(FixtureConditions.multiplier("snow"), 0.84, 0.0001, "the snow rung drifted")


func test_the_resolver_is_pure_and_never_snows_in_summer() -> void:
	var a := FixtureConditions.of(4242, "PL-1", "2027-01-10")
	var b := FixtureConditions.of(4242, "PL-1", "2027-01-10")
	assert_eq(a, b, "the same seed, fixture and date settled two conditions")
	var winter := false
	for i in range(500):
		if FixtureConditions.pick(9000 + i, "fx-%d" % i, "2027-01-15") == "snow":
			winter = true
			break
	assert_true(winter, "snow never appeared across five hundred winter fixtures")
	for i in range(200):
		assert_true(FixtureConditions.pick(9000 + i, "fx-%d" % i, "2027-07-15") != "snow",
			"snow rolled outside December to February")


func test_the_season_never_moves_total() -> void:
	for conditions in [
		FixtureConditions.of(1, "a", "2026-09-01"),
		FixtureConditions.of(2, "b", "2027-01-02"),
	]:
		assert_almost_eq(float(conditions["total"]), 1.0, 0.0001, "the season set total")
		assert_gt(float(conditions["home"]), 0.0, "home modifier vanished")
		assert_gt(float(conditions["away"]), 0.0, "away modifier vanished")


func test_auto_and_watch_share_the_same_condition_factor() -> void:
	var conditions := FixtureConditions.of(777, "PL-gw01-" + HOME + "-" + AWAY, "2026-12-05")
	var clear := {"weather": "clear", "home": 1.0, "away": 1.0, "total": 1.0}
	ConditionsConstraints.enabled = true
	ConditionsConstraints.assert_on_breach = false
	ConditionsConstraints.clear()
	var dry := MatchPricingSheet.xg_form(HOME, AWAY, clear)
	var wet := MatchPricingSheet.xg_form(HOME, AWAY, conditions)
	ConditionsConstraints.enabled = false
	assert_true(ConditionsConstraints.breaches().is_empty(),
		"the conditions price tripped the oracle")
	var factor := FixtureConditions.multiplier(str(conditions["weather"]))
	assert_eq(str(MatchPricingSheet.conditions_of(conditions)["weather"]),
		str(conditions["weather"]), "the sheet lost the weather")
	assert_almost_eq(float(wet[0]), float(dry[0]) * factor, 0.002,
		"the home xG form did not carry the weather factor")
	assert_almost_eq(float(wet[1]), float(dry[1]) * factor, 0.002,
		"the away xG form did not carry the weather factor")


func test_the_physical_carriers_read_the_ladder() -> void:
	assert_almost_eq(FixtureConditions.pass_sigma_factor("rain"), 1.06, 0.0001,
		"rain did not widen the pass spread")
	assert_almost_eq(FixtureConditions.shot_sigma_factor("wind"), 1.10, 0.0001,
		"wind did not widen the shot spread")
	assert_almost_eq(FixtureConditions.speed_factor("snow"), 0.96, 0.0001,
		"snow did not slow the players")
	assert_almost_eq(FixtureConditions.parry_factor("rain"), 0.06, 0.0001,
		"rain did not lift the parry chance")


func test_every_shipped_caller_prices_one_conditions_value() -> void:
	for path in CALLERS:
		var f := FileAccess.open(path, FileAccess.READ)
		assert_not_null(f, "caller %s is missing" % path)
		if f == null:
			continue
		var text := f.get_as_text()
		f.close()
		assert_true(text.contains("FixtureConditions.of") or text.contains("conditions_for")
				or text.contains("LeagueTie.conditions"),
			"%s does not read the resolver" % path)
		for call in ["PoissonModel.new(", "PoissonModel.extra_time_goals("]:
			var at := text.find(call)
			while at >= 0:
				var window := text.substr(at, 220)
				assert_true(window.contains("conditions"),
					"%s %s without a conditions value" % [path, call])
				at = text.find(call, at + 1)


func test_the_runtime_oracle_catches_a_planted_literal() -> void:
	ConditionsConstraints.assert_on_breach = false
	ConditionsConstraints.clear()
	ConditionsConstraints.enabled = true
	var weather := FixtureConditions.pick(1, "fx", "2027-01-10")
	var clean := ConditionsConstraints.audit("resolver", {
		"seed": 1, "key": "fx", "kickoff": "2027-01-10",
		"conditions": {"weather": weather, "home": 1.0, "away": 1.0, "total": 1.0},
	})
	assert_true(bool(clean["ok"]), "a valid conditions value was flagged")
	var moved := ConditionsConstraints.audit("resolver", {
		"seed": 1, "key": "fx", "kickoff": "2027-01-10",
		"conditions": {"weather": weather, "home": 1.0, "away": 1.0, "total": 1.2},
	})
	assert_false(bool(moved["ok"]), "a moved total was not flagged")
	var priced := ConditionsConstraints.audit("price", {
		"conditions": {"weather": "rain", "home": 1.0, "away": 1.0, "total": 1.0},
		"base_home": 1.0, "base_away": 1.0, "xg_form_home": 0.94,
		"xg_form_away": 0.94,
	})
	assert_true(bool(priced["ok"]), "a correct weather factor was flagged")
	var leak := ConditionsConstraints.audit("price", {
		"conditions": {"weather": "rain", "home": 1.0, "away": 1.0, "total": 1.0},
		"base_home": 1.0, "base_away": 1.0, "xg_form_home": 1.0,
		"xg_form_away": 0.94,
	})
	assert_false(bool(leak["ok"]), "a missing home factor was not flagged")
	ConditionsConstraints.enabled = false
	ConditionsConstraints.clear()


func test_month_of_reads_only_a_dated_kickoff() -> void:
	assert_eq(FixtureConditions.month_of(""), 0, "an empty date found a month")
	assert_eq(FixtureConditions.month_of("2027"), 0, "a short date found a month")
	assert_eq(FixtureConditions.month_of("2027-xx-01"), 0, "a text month was read as a number")
	assert_eq(FixtureConditions.month_of("2027-01-01"), 1, "a January date lost its month")
	assert_eq(FixtureConditions.month_of("2027-12-01"), 12, "a December date lost its month")


func test_the_oracle_flags_each_bad_shape() -> void:
	ConditionsConstraints.enabled = true
	ConditionsConstraints.assert_on_breach = false
	ConditionsConstraints.clear()
	assert_false(bool(ConditionsConstraints.audit("moon", {})["ok"]),
		"an unknown scope was accepted")
	assert_false(bool(ConditionsConstraints.audit("resolver", {"conditions": "clear"})["ok"]),
		"a string conditions value was accepted")
	assert_false(bool(ConditionsConstraints.audit("resolver", {
		"conditions": {"weather": "fog", "home": 1.0, "away": 1.0, "total": 1.0}})["ok"]),
		"an unknown weather was accepted")
	assert_false(bool(ConditionsConstraints.audit("resolver", {
		"conditions": {"weather": "rain", "home": 0.0, "away": 1.0, "total": 1.0}})["ok"]),
		"a zero home modifier was accepted")
	assert_false(bool(ConditionsConstraints.audit("resolver", {
		"conditions": {"weather": "rain", "home": 1.0, "away": 0.0, "total": 1.0}})["ok"]),
		"a zero away modifier was accepted")
	assert_false(bool(ConditionsConstraints.audit("resolver", {
		"seed": 1, "key": "fx", "kickoff": "2027-07-15",
		"conditions": {"weather": "snow", "home": 1.0, "away": 1.0, "total": 1.0}})["ok"]),
		"a summer snow value was accepted")
	assert_false(bool(ConditionsConstraints.audit("price", {"conditions": "clear"})["ok"]),
		"the engine price accepted a string conditions value")
	assert_false(bool(ConditionsConstraints.audit("price", {
		"conditions": {"weather": "rain", "home": 1.0, "away": 1.0, "total": 1.0},
		"auto": {"a": 1}, "watch": {"a": 2}})["ok"]),
		"a watched and auto mismatch was accepted")
	ConditionsConstraints.enabled = false
	ConditionsConstraints.clear()

func test_the_family_counts_a_clean_registry() -> void:
	var counts := ConstraintRegistry.counts("knockout")
	assert_eq(int(counts["total"]), 7, "the knockout registry should hold seven predicates")
	assert_eq(int(counts["checked"]), 7, "every tiered predicate counts as checked")
	assert_eq(int(counts["deferred"]), 0, "no knockout predicate is deferred")


func test_every_family_shares_one_count() -> void:
	var dir := DirAccess.open("res://data")
	assert_not_null(dir, "res://data directory missing")
	var slugs: Array[String] = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.ends_with("_constraints.json"):
			slugs.append(entry.trim_suffix("_constraints.json"))
		entry = dir.get_next()
	dir.list_dir_end()
	slugs.sort()
	assert_gt(slugs.size(), 0, "no constraint registry JSON files found")
	for slug in slugs:
		var raw := FileAccess.get_file_as_string("res://data/%s_constraints.json" % slug)
		var parsed: Variant = JSON.parse_string(raw)
		assert_true(parsed is Dictionary, "%s registry did not parse as Dictionary" % slug)
		var predicates: Array = (parsed as Dictionary).get("predicates", [])
		var counts := ConstraintRegistry.counts(slug)
		assert_gt(int(counts["total"]), 0, "%s registry is empty" % slug)
		assert_eq(int(counts["total"]), predicates.size(),
			"%s counted %d predicates, JSON holds %d" % [slug, int(counts["total"]), predicates.size()])
		assert_eq(int(counts["checked"]) + int(counts["deferred"]), int(counts["total"]),
			"%s checked (%d) + deferred (%d) != total (%d)" % [slug, int(counts["checked"]),
				int(counts["deferred"]), int(counts["total"])])
		assert_gt(int(counts["checked"]), 0,
			"%s has no checked predicates" % slug)


func test_an_unknown_slug_reads_zero() -> void:
	var counts := ConstraintRegistry.counts("moon")
	assert_eq(int(counts["total"]), 0, "a missing registry counted predicates")
	assert_eq(int(counts["checked"]), 0, "a missing registry counted checks")
	assert_eq(int(counts["deferred"]), 0, "a missing registry counted deferrals")


func test_a_broken_registry_reads_zero() -> void:
	var counts := ConstraintRegistry.counts_of("not a registry")
	assert_eq(int(counts["total"]), 0, "an unparsed registry counted predicates")


func test_an_untiered_or_model_ahead_predicate_defers() -> void:
	var parsed := {"predicates": [
		{"id": "C-T-01", "tiers": ["A", "B"]},
		{"id": "C-T-02", "tiers": []},
		{"id": "C-T-03", "tiers": ["C"], "deferred": {"reason": "later"}},
		{"id": "C-T-04", "tiers": ["C"]},
		"not an entry",
	]}
	var counts := ConstraintRegistry.counts_of(parsed)
	assert_eq(int(counts["total"]), 4, "the count skipped a predicate")
	assert_eq(int(counts["checked"]), 2, "two predicates carry a live check")
	assert_eq(int(counts["deferred"]), 2, "two predicates wait on their check")


func test_a_report_dedupes_and_names_its_scope() -> void:
	var found := [
		{"id": "C-REG-01", "detail": "twice"},
		{"id": "C-REG-01", "detail": "twice"},
		{"id": "C-REG-02", "detail": "once"},
	]
	var counts := {"checked": 4, "deferred": 1, "total": 5}
	var report := ConstraintRegistry.report("xi", found, counts)
	assert_false(bool(report["ok"]), "a breached report read green")
	assert_eq(str(report["scope"]), "xi", "the report named another scope")
	assert_eq(int(report["count"]), 2, "the report counted a repeated breach twice")
	assert_eq(int(report["checked"]), 4, "the report dropped the checked count")
	assert_eq(int(report["deferred"]), 1, "the report dropped the deferred count")
	assert_eq(int(report["total"]), 5, "the report dropped the total")


func test_a_clean_report_reads_green() -> void:
	var report := ConstraintRegistry.report("xi", [], {"checked": 0, "deferred": 0, "total": 0})
	assert_true(bool(report["ok"]), "an empty report read red")
	assert_eq(int(report["count"]), 0, "an empty report counted a breach")


func test_one_domain_base_builds_and_defers() -> void:
	assert_eq(ConstraintDomain.breach("C-REG-01", "x"), {"id": "C-REG-01", "detail": "x"},
		"the shared breach builder moved")
	assert_eq(ConstraintDomain.deferred(), [], "a shared domain deferred a predicate")
	assert_eq(int(ConstraintDomain.CAP), int(ConstraintBreaches.CAP), "the shared cap moved")


func test_one_domain_base_reports_under_its_slug() -> void:
	var report := ConstraintDomain.finish("season-geometry", "league", [], false)
	assert_true(bool(report["ok"]), "a clean domain read red")
	assert_eq(int(report["total"]), 31, "the hyphenated domain read another registry")
	assert_eq(str(report["scope"]), "league", "the shared finish dropped its scope")


func test_finish_unique_reports_raw_findings() -> void:
	var found := [{"id": "C-REG-01", "detail": "x"}]
	var report := ConstraintDomain.finish_unique("conditions-test", "open", found, false,
		{"checked": 1, "deferred": 0, "total": 1}, false)
	assert_false(bool(report["ok"]), "a custom finish read green on a breach")
	assert_eq(int(report["count"]), 1, "a custom finish dropped its finding")
	assert_eq(int(report["total"]), 1, "a custom finish dropped its counts")


func test_the_log_merge_dedupes_and_caps() -> void:
	var log: Array = ConstraintRegistry.merge([], [{"id": "C-REG-01", "detail": "x"}])
	log = ConstraintRegistry.merge(log, [{"id": "C-REG-01", "detail": "x"}])
	assert_eq(log.size(), 1, "a repeated breach entered the log twice")
	for index in range(ConstraintBreaches.CAP + 4):
		log = ConstraintRegistry.merge(log, [{"id": "C-REG-%02d" % index, "detail": "x"}])
	assert_lte(log.size(), ConstraintBreaches.CAP, "the log outgrew its cap")
	assert_eq(str((log[log.size() - 1] as Dictionary).get("id", "")),
		"C-REG-%02d" % (ConstraintBreaches.CAP + 3), "the log dropped its newest entry")
