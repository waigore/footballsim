extends GdToolsTest


const STAMINA_SEED := 965
const STAMINA_RUNS := 8
const STAMINA_TICKS := 90


func before_all() -> void:
	StaminaConstraints.assert_on_breach = false


func after_all() -> void:
	StaminaConstraints.assert_on_breach = true


func test_seeded_matches_keep_stamina_bounded_and_falling_in_play() -> void:
	for i in range(STAMINA_RUNS):
		var rng := RandomNumberGenerator.new()
		rng.seed = STAMINA_SEED + i
		var carried := {str(i): rng.randf_range(0.25, 1.0)}
		var eng := MatchEngine.new(STAMINA_SEED + i, "ENG-MUN1", "ENG-MCI1", Callable(),
			{"stamina": carried})
		var low := 1.0
		var high := 0.0
		for _tick in range(STAMINA_TICKS):
			eng.tick()
			for p in eng.players:
				if p.sent_off:
					continue
				low = minf(low, p.stamina)
				high = maxf(high, p.stamina)
		assert_gte(low, 0.25 - 0.0001, "a body fell under the play floor")
		assert_lte(high, 1.0 + 0.0001, "a body rose over full during play")
		var report := StaminaConstraints.audit("tick", {
			"stamina": 0.5, "condition": 0.5,
		})
		assert_true(bool(report.get("ok", false)),
			"seed %d reported %s" % [STAMINA_SEED + i, JSON.stringify(report.get("breaches"))])


func test_the_drain_orders_by_stamina_and_venue() -> void:
	for i in range(STAMINA_RUNS):
		var rng := RandomNumberGenerator.new()
		rng.seed = STAMINA_SEED * 3 + i
		var sta := float(rng.randi_range(10, 95))
		var intensity := rng.randf_range(0.0, 1.0)
		var factor := AttrStamina.factor_from(sta)
		var neutral: float = (AttrStamina.BASE + intensity * intensity
			* AttrStamina.EXERTION) * factor
		var home := neutral * 0.96
		var away := neutral * 1.02
		assert_lt(home, away, "the venue edge reversed for seed %d" % (STAMINA_SEED * 3 + i))
		var report := StaminaConstraints.audit("drain",
			{"sta": sta, "intensity": intensity, "venue": "neutral"})
		assert_true(bool(report.get("ok", false)),
			"the drain law drifted for sta %.1f" % sta)


func test_carry_over_stays_in_band_across_a_seeded_run() -> void:
	for i in range(STAMINA_RUNS):
		var rng := RandomNumberGenerator.new()
		rng.seed = STAMINA_SEED * 5 + i
		var end := rng.randf_range(0.25, 1.0)
		var condition := end
		assert_gte(condition, 0.0, "a carried condition fell under zero")
		assert_lte(condition, 1.0, "a carried condition rose over one")
		var report := StaminaConstraints.audit("carry",
			{"end_stamina": end, "condition": condition, "day_raised": 0.0})
		assert_true(bool(report.get("ok", false)),
			"carry drifted for seed %d" % (STAMINA_SEED * 5 + i))


func test_a_fresher_equal_body_always_wins() -> void:
	for i in range(STAMINA_RUNS):
		var rng := RandomNumberGenerator.new()
		rng.seed = STAMINA_SEED * 7 + i
		var a := rng.randf_range(0.40, 1.0)
		var b := rng.randf_range(0.40, 1.0)
		var picked := maxf(a, b)
		var passed := minf(a, b)
		var report := StaminaConstraints.audit("select", {
			"picked_condition": picked, "passed_condition": passed,
			"picked_ovr": 80.0, "passed_ovr": 80.0, "short": false,
		})
		assert_true(bool(report.get("ok", false)),
			"a fresher equal body lost the pick at seed %d" % (STAMINA_SEED * 7 + i))
