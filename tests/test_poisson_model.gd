extends GdToolsTest


const HOME := "ENG-MCI1"
const AWAY := "ENG-IPS1"

func _model(seed: int = 1, h: String = HOME, a: String = AWAY, weather: String = "clear",
		mods: Dictionary = {}) -> PoissonModel:
	return PoissonModel.new(seed, h, a, weather, mods)


func test_league_means_cover_every_club() -> void:
	var means := PoissonModel.league_means("PL")
	assert_eq(int(means["clubs"]), TeamData.team_ids("PL").size(), "league means did not cover every club")
	var ll := PoissonModel.league_means("LL")
	assert_eq(int(ll["clubs"]), TeamData.team_ids("LL").size(), "La Liga has no own rating mean")
	assert_between(float(means["attack"]), 60.0, 95.0, "attack mean outside the rating scale")
	assert_between(float(means["defence"]), 60.0, 95.0, "defence mean outside the rating scale")

func test_strength_reads_roles_not_just_overall() -> void:
	var mci := PoissonModel.team_strength(TeamData.get_team("ENG-MCI1"))
	var ips := PoissonModel.team_strength(TeamData.get_team("ENG-IPS1"))
	assert_gt(float(mci["attack"]), float(ips["attack"]), "the stronger attack was not read as such")
	assert_gt(float(mci["defence"]), float(ips["defence"]), "the stronger defence was not read as such")
	assert_gt(float(mci["midfield"]), float(ips["midfield"]), "the stronger midfield was not read as such")
	assert_between(float(mci["midfield"]), float(mci["attack"]) - 12.0, float(mci["attack"]) + 12.0,
		"midfield reading is out of family with the rest of the squad")

func test_equal_sides_get_home_advantage_only() -> void:
	var strong := _model(1, "ENG-MCI1", "ENG-MCI1")
	assert_gt(strong.lambda_home, strong.lambda_away, "equal sides had no home advantage")
	var even := _model(1, "ENG-BHA1", "ENG-BHA1")
	assert_almost_eq(even.lambda_home, PoissonModel.HOME_XG, 0.20, "home λ drifted from the league baseline")
	assert_almost_eq(even.lambda_away, PoissonModel.AWAY_XG, 0.20, "away λ drifted from the league baseline")
	assert_between(even.lambda_home + even.lambda_away, 2.30, 3.10, "an even fixture should sit near the league total")

func test_rating_gap_drives_expected_goals() -> void:
	var m := _model()
	assert_gte(m.lambda_home, 2.20, "an 11-point rating edge should clear 2.2 expected goals")
	assert_lte(m.lambda_away, 0.95, "the weaker side kept too much of its expected goals")
	assert_gt(m.lambda_home / m.lambda_away, 2.5, "the rating gap did not translate into a λ ratio")

	var vs_ars := _model(1, "ENG-MCI1", "ENG-ARS1")
	var vs_mun := _model(1, "ENG-MCI1", "ENG-MUN1")
	var vs_ips := _model(1, "ENG-MCI1", "ENG-IPS1")
	assert_gt(vs_ips.lambda_home, vs_mun.lambda_home, "λ is not monotone in opponent strength")
	assert_gt(vs_mun.lambda_home, vs_ars.lambda_home, "λ is not monotone in opponent strength")
	assert_lt(vs_ips.lambda_away, vs_mun.lambda_away, "the weaker side was given too many goals")
	assert_lt(vs_mun.lambda_away, vs_ars.lambda_away, "the opponent's λ is not monotone in their rating")


func test_exponent_terms_feed_both_consumers() -> void:


	var terms := PoissonModel.exponent_terms(HOME, AWAY)
	var attack: Vector2 = terms["attack"]
	var defence: Vector2 = terms["defence"]
	var ex := PoissonModel.side_exponents(HOME, AWAY)
	assert_almost_eq(ex.x, PoissonModel.ATTACK_ELASTICITY * attack.x + PoissonModel.DEFENCE_ELASTICITY * defence.x,
		0.0001, "home exponent is not the sum of its terms")
	assert_almost_eq(ex.y, PoissonModel.ATTACK_ELASTICITY * attack.y + PoissonModel.DEFENCE_ELASTICITY * defence.y,
		0.0001, "away exponent is not the sum of its terms")
	var def_ex := PoissonModel.defence_exponents(HOME, AWAY)
	assert_almost_eq(def_ex.x, defence.x, 0.0001, "defence_exponents disagrees with exponent_terms")
	assert_almost_eq(def_ex.y, defence.y, 0.0001, "defence_exponents disagrees with exponent_terms")

	assert_gt(def_ex.x, 0.0, "IPS's defence was not read as below the league")
	assert_lt(PoissonModel.defence_exponents(HOME, "ENG-ARS1").x, 0.0, "ARS's defence was not read as above the league")

func test_distribution_is_normalised() -> void:
	var m := _model()
	var total := 0.0
	for y in range(PoissonModel.MAX_GOALS + 1):
		for x in range(PoissonModel.MAX_GOALS + 1):
			var p := m.joint(x, y)
			assert_gte(p, 0.0, "negative probability at %d-%d" % [x, y])
			total += p
	assert_almost_eq(total, 1.0, 0.0001, "the score grid does not sum to one")
	assert_eq(m.joint(-1, 0), 0.0, "out-of-grid cells should be zero")

func test_dixon_coles_correction_shapes_low_scores() -> void:
	var m := _model()
	var plain_00 := exp(-m.lambda_home) * exp(-m.lambda_away)
	var plain_11 := exp(-m.lambda_home) * m.lambda_home * exp(-m.lambda_away) * m.lambda_away
	var plain_10 := exp(-m.lambda_home) * m.lambda_home * exp(-m.lambda_away)
	var plain_01 := exp(-m.lambda_away) * m.lambda_away * exp(-m.lambda_home)
	assert_gt(m.joint(0, 0), 0.0, "0-0 vanished")


	var ratio_00 := m.joint(0, 0) / plain_00
	var ratio_11 := m.joint(1, 1) / plain_11
	var ratio_10 := m.joint(1, 0) / plain_10
	var ratio_01 := m.joint(0, 1) / plain_01
	assert_lt(ratio_00, ratio_10, "0-0 was not trimmed relative to 1-0")
	assert_lt(ratio_11, ratio_10, "1-1 was not trimmed relative to 1-0")
	assert_lt(ratio_11, ratio_01, "1-1 was not trimmed relative to 0-1")

func test_outcome_markets_are_consistent() -> void:
	var m := _model()
	var o := m.outcomes()
	assert_almost_eq(float(o["home"]) + float(o["draw"]) + float(o["away"]), 1.0, 0.0005,
		"match-result probabilities do not sum to one")
	assert_almost_eq(float(o["home"]), _market(m, "home"), 0.0005, "home win market disagrees with the grid")
	assert_gte(float(o["over_2_5"]), 0.0, "negative over 2.5")
	assert_lte(float(o["over_2_5"]), 1.0, "over 2.5 above one")
	assert_gte(float(o["btts"]), 0.0, "negative both-teams-to-score")
	var strong: Dictionary = m.outcomes()
	var weak: Dictionary = _model(1, "ENG-IPS1", "ENG-MCI1").outcomes()
	assert_gt(float(strong["home"]), float(weak["home"]), "the stronger side was not favoured at home")
	assert_gt(float(weak["away"]), float(weak["home"]), "the stronger side was not favoured away")

func _market(m: PoissonModel, kind: String) -> float:
	var acc := 0.0
	for y in range(PoissonModel.MAX_GOALS + 1):
		for x in range(PoissonModel.MAX_GOALS + 1):
			if kind == "home" and x > y:
				acc += m.joint(x, y)
	return acc


func test_sampling_matches_the_distribution() -> void:
	var m := _model(4242)
	var n := 4000
	var counts := {}
	for i in range(n):
		var s := m.sample()
		var key := "%d-%d" % [s.x, s.y]
		counts[key] = int(counts.get(key, 0)) + 1
	var worst := 0.0
	var worst_key := ""
	for y in range(0, 5):
		for x in range(0, 5):
			var observed := float(counts.get("%d-%d" % [x, y], 0)) / float(n)
			var err := absf(observed - m.joint(x, y))
			if err > worst:
				worst = err
				worst_key = "%d-%d" % [x, y]
	assert_lt(worst, 0.025, "sampling drifted from the grid at %s (%.3f)" % [worst_key, worst])

func test_sampling_is_deterministic_per_seed() -> void:
	var a := _model(77)
	var b := _model(77)
	for i in range(20):
		var sa := a.sample()
		var sb := b.sample()
		assert_eq(sa, sb, "the same seed produced different scorelines")
	var c := _model(78)
	var differ := false
	for i in range(20):
		if c.sample() != a.sample():
			differ = true
			break
	assert_true(differ, "different seeds produced the same scoreline sequence")


func test_weather_reduces_goals() -> void:
	var dry := _model(1)
	var rain := _model(1, HOME, AWAY, "rain")
	var snow := _model(1, HOME, AWAY, "snow")
	assert_lt(rain.lambda_home + rain.lambda_away, dry.lambda_home + dry.lambda_away, "rain did not reduce goals")
	assert_lt(snow.lambda_home + snow.lambda_away, rain.lambda_home + rain.lambda_away, "snow was not worse than rain")

func test_modifiers_apply_per_side_and_in_total() -> void:
	var base := _model(1)
	var tired_home := _model(1, HOME, AWAY, "clear", {"home": 0.8})
	assert_almost_eq(tired_home.lambda_home, base.lambda_home * 0.8, 0.001, "home modifier ignored")
	assert_almost_eq(tired_home.lambda_away, base.lambda_away, 0.001, "home modifier leaked into the away side")
	var cagey := _model(1, HOME, AWAY, "clear", {"total": 0.5})
	assert_almost_eq(cagey.lambda_home, base.lambda_home * 0.5, 0.001, "total modifier ignored")
	assert_almost_eq(cagey.lambda_away, base.lambda_away * 0.5, 0.001, "total modifier ignored")

func test_expected_goals_are_capped() -> void:
	var m := _model(1, "ENG-MCI1", "ENG-IPS1", "clear", {"home": 9.0})
	assert_lte(m.lambda_home, 6.5, "λ was not clamped")
	assert_gte(m.lambda_home, 0.05, "λ was not clamped")


func test_short_side_handicap_scales_both_expected_goals() -> void:
	var base := _model(1)
	var full := _model(1, HOME, AWAY, "clear",
		PoissonModel.with_short_handicap({}, 11, 11))
	assert_almost_eq(full.lambda_home, base.lambda_home, 0.001, "an 11v11 side lost its home λ")
	assert_almost_eq(full.lambda_away, base.lambda_away, 0.001, "an 11v11 side lost its away λ")
	var short_home := _model(1, HOME, AWAY, "clear",
		PoissonModel.with_short_handicap({}, 9, 11))
	assert_almost_eq(short_home.lambda_home, base.lambda_home * pow(0.85, 2), 0.001,
		"a short home side's own λ did not scale by 0.85^m")
	assert_almost_eq(short_home.lambda_away, base.lambda_away * pow(1.20, 2), 0.001,
		"a short home side's opponent λ did not scale by 1.20^m")
	var short_away := _model(1, HOME, AWAY, "clear",
		PoissonModel.with_short_handicap({}, 11, 7))
	assert_almost_eq(short_away.lambda_home,
		minf(base.lambda_home * pow(1.20, 4), 6.5), 0.001,
		"a short away side did not lift its opponent's λ")
	assert_almost_eq(short_away.lambda_away, base.lambda_away * pow(0.85, 4), 0.001,
		"a short away side did not cut its own λ")
	var both := PoissonModel.short_handicap(7, 9)
	assert_almost_eq(float(both["home"]), pow(0.85, 4) * pow(1.20, 2), 0.0001,
		"the both-short home scaling drifted")
	assert_almost_eq(float(both["away"]), pow(0.85, 2) * pow(1.20, 4), 0.0001,
		"the both-short away scaling drifted")
	assert_eq(PoissonModel.short_missing(6), 0, "a below-floor side was given a handicap")
	assert_eq(PoissonModel.short_missing(11), 0, "a full side was given a handicap")
	var censored := _model(1, "ENG-MCI1", "ENG-IPS1", "clear",
		PoissonModel.with_short_handicap({}, 10, 11))
	assert_lte(censored.lambda_home, 6.5, "the short handicap bypassed the upper clamp")
	assert_gte(censored.lambda_away, 0.05, "the short handicap bypassed the lower clamp")


func test_the_extra_time_draw_is_one_capped_short_sample() -> void:
	assert_lte(PoissonModel.draw_goals(1, 100.0), 8, "the short draw ran past the cap")
	var a := PoissonModel.extra_time_goals(31, HOME, AWAY)
	var b := PoissonModel.extra_time_goals(31, HOME, AWAY)
	assert_eq(a, b, "extra-time goals are not deterministic per seed")
	assert_between(int(a.x), 0, 8, "a home extra-time haul ran past the cap")
	assert_between(int(a.y), 0, 8, "an away extra-time haul ran past the cap")
	var neutral := PoissonModel.extra_time_goals(31, HOME, AWAY,
		{"home": 0.9, "away": 0.9})
	assert_between(int(neutral.x), 0, 8, "a neutral modifier ran past the cap")
	assert_between(int(neutral.y), 0, 8, "a neutral modifier ran past the cap")


func test_calibration_sits_inside_the_pl_scoring_envelope() -> void:


	var envelope := PoissonCalibration.load_envelope()
	assert_false(envelope.is_empty(), "the PL scoring envelope is missing from data/")
	var gate: Dictionary = envelope["gate"]
	for weather in [false, true]:
		var metrics := PoissonCalibration.run(int(gate["seasons"]), int(gate["seed"]),
			PoissonModel.DEFAULT_CALIBRATION, [], weather)
		for row in PoissonCalibration.checks(metrics, envelope):
			var fmt := str(row["format"])
			assert_true(bool(row["pass"]), "%s%s: %s outside %s .. %s" % [
				"weather " if weather else "clear ",
				str(row["name"]), fmt % float(row["value"]), fmt % float(row["lo"]),
				fmt % float(row["hi"])])

func test_a_gate_reuses_one_model_per_pairing_without_changing_the_draw() -> void:


	var clubs := ["ENG-MCI1", "ENG-ARS1", "ENG-IPS1", "ENG-MUN1"]
	var fixtures := PoissonCalibration.season_fixtures(clubs)
	var models := PoissonCalibration.models_for(fixtures, PoissonModel.DEFAULT_CALIBRATION)


	assert_eq(models.size(), fixtures.size(), "a fixture lost its model")
	var reference := _season_built_per_fixture(3, 7000, fixtures)
	var shot := PoissonCalibration.shot_season(3, 7000, models, fixtures)
	var shared := PoissonCalibration.season_from(shot[0], shot[1], fixtures)
	for row in reference.keys():
		assert_eq(shared[row], reference[row], "the shared models changed %s" % row)
	assert_eq(shared["matches"], fixtures.size(), "the shared season skipped a fixture")


func _season_built_per_fixture(season: int, seed0: int, fixtures: Array) -> Dictionary:
	var goals: Array = []
	var lambdas: Array = []
	for i in range(fixtures.size()):
		var pair: Array = fixtures[i]
		var model := PoissonModel.new(seed0 + season * 100003 + i, str(pair[0]), str(pair[1]))
		lambdas.append([model.lambda_home, model.lambda_away])
		goals.append(model.sample())
	return PoissonCalibration.season_from(goals, lambdas, fixtures)

func test_calibration_overrides_move_lambda_without_touching_defaults() -> void:
	var base := _model()
	var damped := PoissonModel.new(1, HOME, AWAY, "clear", {}, {"home_xg": 1.0})
	assert_lt(damped.lambda_home, base.lambda_home, "a home_xg override did not lower λ")
	assert_almost_eq(damped.lambda_away, base.lambda_away, 0.0001, "the home override leaked into the away side")
	assert_almost_eq(base.lambda_home, PoissonModel.HOME_XG * exp(PoissonModel.side_exponents(HOME, AWAY).x), 0.0001,
		"the default model no longer matches its constants")
	assert_eq(float(PoissonModel.DEFAULT_CALIBRATION["home_xg"]), PoissonModel.HOME_XG,
		"the default calibration table drifted from the constants")


var RESULTS_DIR := TestScratch.dir("census_test_results")

func before_each() -> void:
	_clean_results()

func after_each() -> void:
	_clean_results()

func _clean_results() -> void:
	var base: String = ProjectSettings.globalize_path(RESULTS_DIR)
	if DirAccess.dir_exists_absolute(base):
		var folder := DirAccess.open(base)
		if folder != null:
			for name in folder.get_files():
				DirAccess.remove_absolute(base.path_join(name))
		DirAccess.remove_absolute(base)

func test_sample_variance_and_mean_are_unbiased() -> void:
	var xs: Array = [1, 2, 3, 4]
	assert_almost_eq(CensusLib.mean(xs), 2.5, 0.0001, "mean drifted")
	assert_almost_eq(CensusLib.sample_variance(xs), 5.0 / 3.0, 0.0001, "n−1 variance drifted")
	assert_eq(CensusLib.sample_variance([7]), 0.0, "a single sample has no variance")
	assert_eq(CensusLib.mean([]), 0.0, "empty mean should be zero")

func test_relative_gap_is_symmetric() -> void:
	assert_almost_eq(CensusLib.rel_gap(1.1, 1.0), 0.1, 0.0001, "over-shoot gap wrong")
	assert_almost_eq(CensusLib.rel_gap(0.9, 1.0), 0.1, 0.0001, "under-shoot gap wrong")

func test_sampling_sd_matches_the_poisson_moment() -> void:

	var lam := 1.58
	var n := 32
	var expected := sqrt((3.0 * lam * lam + lam - lam * lam * 29.0 / 31.0) / 32.0)
	assert_almost_eq(CensusLib.variance_sampling_sd(lam, n), expected, 0.0001,
		"the Poisson variance-of-variance moment is wrong")
	assert_eq(CensusLib.variance_sampling_sd(0.0, n), 0.0, "zero rate has no noise")
	assert_eq(CensusLib.variance_sampling_sd(lam, 1), 0.0, "one match has no variance estimate")

func test_tolerance_widens_by_the_sampling_allowance() -> void:

	assert_gt(CensusLib.variance_tolerance(1.58, 32), CensusLib.VAR_TARGET,
		"tolerance did not include the sampling allowance")


	var band := CensusLib.variance_tolerance(1.58, 32)
	assert_between(band, 0.64, 0.70, "n=32 band is not the 95% Poisson allowance")

	assert_lt(CensusLib.variance_tolerance(3.67, 32), band,
		"a higher rate should carry a tighter relative band")

func test_tolerance_shrinks_towards_the_target_with_n() -> void:
	var small := CensusLib.variance_tolerance(3.67, 32)
	var bigger := CensusLib.variance_tolerance(3.67, 400)
	assert_lt(bigger, small, "more matches must tighten the band")
	assert_lt(bigger, 0.30, "n=400 should already resolve a 25% band")
	assert_gt(bigger, CensusLib.VAR_TARGET, "the band must never fall below the target")

func test_shards_partition_the_fixed_grid() -> void:
	var n := CensusLib.GRID_N
	var shards := CensusLib.GRID_SHARDS
	var seen := {}
	for shard in range(shards):
		var idxs := CensusLib.shard_indices(n, shard, shards)
		assert_eq(idxs.size(), n / shards, "shard %d does not carry a full slice" % shard)
		for i in idxs:
			assert_between(int(i), 0, n - 1, "shard index outside the grid")
			assert_false(seen.has(i), "grid index %d is in two shards" % i)
			seen[i] = true
	assert_eq(seen.size(), n, "the shards do not cover the whole grid")

	assert_eq(CensusLib.shard_indices(n, 0, shards)[1], 4, "shard indices are not interleaved")

	assert_eq(CensusLib.shard_indices(n, 0, 1).size(), n, "one shard must hold the grid")

func test_seed_grid_is_fixed_and_strided() -> void:
	assert_eq(CensusLib.seed_for(0), CensusLib.SEED0, "the grid must start at SEED0")
	assert_eq(CensusLib.seed_for(1) - CensusLib.seed_for(0), CensusLib.STRIDE,
		"the grid must step by STRIDE")
	assert_eq(CensusLib.seed_for(31), 7000 + 31 * 13, "the grid moved")

func test_rows_round_trip_and_pool_dedupes() -> void:
	var rows: Array = [
		{"anchor": "mci_mci", "seed": 7000, "home_goals": 2, "away_goals": 1, "ms": 900,
			"xg_home": 1.7, "xg_away": 1.4, "shots_home": 12, "shots_away": 9},
		{"anchor": "mci_mci", "seed": 7013, "home_goals": 0, "away_goals": 3, "ms": 1100,
			"xg_home": 1.2, "xg_away": 2.1, "shots_home": 8, "shots_away": 14},
	]
	var path := CensusLib.write_rows(RESULTS_DIR, "mci_mci", 2, rows)
	assert_false(path.is_empty(), "rows were not written")
	var back := CensusLib.read_rows(RESULTS_DIR)
	assert_eq(back.size(), 2, "rows did not round-trip through JSONL")
	assert_eq(int(back[0]["seed"]), 7000, "the seed did not survive the round trip")

	CensusLib.write_rows(RESULTS_DIR, "mci_mci", 2, rows)
	var pooled := CensusLib.pool_by_anchor(CensusLib.read_rows(RESULTS_DIR))
	assert_eq(pooled["mci_mci"].size(), 2, "pooling double-counted a re-run shard")
	assert_false(pooled.has("mci_ips"), "pooling invented an anchor")

func test_summarise_reports_the_gate_numbers() -> void:
	var rows: Array = []
	for i in range(4):
		rows.append({"anchor": "mci_ips", "seed": 7000 + i * 13, "home_goals": 3 + i % 2,
			"away_goals": 1, "ms": 500 + i * 100, "xg_home": 2.4, "xg_away": 0.7,
			"shots_home": 15, "shots_away": 6})
	var s := CensusLib.summarise("mci_ips", rows)
	assert_eq(int(s["n"]), 4, "summarise lost matches")
	assert_almost_eq(s["mean_home"], 3.5, 0.0001, "home mean drifted")
	assert_almost_eq(s["var_home"], 1.0 / 3.0, 0.0001, "home variance drifted")
	assert_eq(int(s["slowest_ms"]), 800, "the timer gate read the wrong match")
	assert_almost_eq(s["tol_home"], CensusLib.variance_tolerance(s["lambda_home"], 4), 0.0001,
		"the band was not sized from the pooled n")
	assert_almost_eq(s["xg_gap_home"], 1.1 / 2.4, 0.0001, "the goals↔xG gap read the wrong side")
	assert_almost_eq(s["xg_gap_away"], 0.3 / 0.7, 0.0001, "the goals↔xG gap read the wrong side")
	assert_gt(s["xg_tol_home"], CensusLib.GOAL_TARGET, "the xG band dropped its sampling allowance")
	var line := CensusLib.summary_line(s)
	assert_true(line.begins_with("CENSUS mci_ips n=4"), "the summary line is not readable")
	assert_true(line.contains("xG 2.40-0.70"), "the summary line lost the xG column")

func test_goals_tolerance_carries_the_target_and_the_allowance() -> void:
	assert_almost_eq(CensusLib.goals_tolerance(2.75, 0.0, 32), CensusLib.GOAL_TARGET, 0.0001,
		"a noiseless cell must read the 10% target")
	var noisy := CensusLib.goals_tolerance(2.75, 1.6, 32)
	var tighter := CensusLib.goals_tolerance(2.75, 1.6, 128)
	assert_gt(noisy, CensusLib.GOAL_TARGET, "the band dropped the sampling allowance")
	assert_lt(tighter, noisy, "more matches must tighten the xG band")
	assert_eq(CensusLib.goals_tolerance(0.0, 1.0, 32), CensusLib.GOAL_TARGET, "a zero xG cell drifted")
	assert_eq(CensusLib.goals_tolerance(2.0, 1.0, 1), 1.0, "one match cannot size a band")

func test_pooled_xg_reads_every_side_and_the_blank_rate() -> void:
	var by_anchor := {
		"mci_ips": [
			{"home_goals": 3, "away_goals": 0, "xg_home": 2.8, "xg_away": 0.4},
			{"home_goals": 2, "away_goals": 1, "xg_home": 2.6, "xg_away": 0.5},
		],
		"mci_mci": [
			{"home_goals": 0, "away_goals": 2, "xg_home": 2.2, "xg_away": 1.2},
			{"home_goals": 1, "away_goals": 1, "xg_home": 1.4, "xg_away": 1.1},
		],
	}
	var xg := CensusLib.xg_pooled(by_anchor)
	assert_eq(int(xg["n"]), 8, "pooling missed a side")
	assert_almost_eq(xg["goals"], 1.25, 0.0001, "pooled goals drifted")
	assert_almost_eq(xg["xg"], 1.525, 0.0001, "pooled xG drifted")
	assert_almost_eq(xg["gap"], 0.275 / 1.525, 0.0001, "pooled gap drifted")
	assert_eq(int(xg["high_xg"]), 3, "the blank read counted the wrong sides")
	assert_almost_eq(xg["blank_rate"], 1.0 / 3.0, 0.0001, "one blank in three high-xG sides")
	assert_gt(xg["tol"], CensusLib.GOAL_TARGET, "the pooled band dropped its allowance")
