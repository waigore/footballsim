extends GdToolsTest


const HOME := "ENG-MCI1"
const AWAY := "ENG-IPS1"
const CALLERS := [
	"res://scripts/sim/league/league_season_sim.gd",
	"res://scripts/sim/league/league_cup_tie.gd",
	"res://scripts/sim/league/league_playoffs.gd",
	"res://scripts/sim/league/league_relegation.gd",
	"res://scripts/sim/league/league_segunda.gd",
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
	var dry := MatchEngine.new(1, HOME, AWAY, Callable(), {"conditions": clear})
	var wet := MatchEngine.new(1, HOME, AWAY, Callable(), {"conditions": conditions})
	ConditionsConstraints.enabled = false
	assert_true(ConditionsConstraints.breaches().is_empty(),
		"the engine's condition price tripped the oracle")
	var factor := FixtureConditions.multiplier(str(conditions["weather"]))
	assert_eq(wet.condition_weather, str(conditions["weather"]), "the engine lost the weather")
	assert_almost_eq(float(wet.xg_form[0]), float(dry.xg_form[0]) * factor, 0.002,
		"the home xG form did not carry the weather factor")
	assert_almost_eq(float(wet.xg_form[1]), float(dry.xg_form[1]) * factor, 0.002,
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
		assert_true(text.contains("FixtureConditions.of") or text.contains("conditions_for"),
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
