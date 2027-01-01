extends GdToolsTest


func _sorted(values: Array) -> Array:
	return StatPercentiles.summarize(values)["sorted"]


func test_the_worked_examples_hold() -> void:
	var sorted := _sorted([10.0, 20.0, 30.0, 40.0])
	assert_eq(StatPercentiles.percentile_of(30.0, sorted, StatMetrics.HIGHER), 63, "63rd percentile")
	assert_eq(StatPercentiles.rank_of(30.0, sorted, StatMetrics.HIGHER), 2, "second rank")
	var ties := _sorted([10.0, 10.0, 20.0])
	assert_eq(StatPercentiles.percentile_of(10.0, ties, StatMetrics.HIGHER), 33, "tied low is 33")
	assert_eq(StatPercentiles.rank_of(10.0, ties, StatMetrics.HIGHER), 2, "ties share second")
	assert_eq(StatPercentiles.percentile_of(20.0, ties, StatMetrics.HIGHER), 83, "top is 83")
	assert_eq(StatPercentiles.rank_of(20.0, ties, StatMetrics.HIGHER), 1, "top ranks first")
	var lower := _sorted([1.0, 2.0, 3.0, 4.0])
	assert_eq(StatPercentiles.percentile_of(2.0, lower, StatMetrics.LOWER), 63, "lower is 63")
	assert_eq(StatPercentiles.rank_of(2.0, lower, StatMetrics.LOWER), 2, "lower ranks second")


func test_a_single_value_has_no_percentile() -> void:
	var summary := StatPercentiles.summarize([5.0])
	assert_eq(int(summary["count"]), 1, "size one")
	assert_eq(float(summary["median"]), 5.0, "median is its value")
	assert_eq(float(summary["mean"]), 5.0, "mean is its value")
	assert_eq(StatPercentiles.percentile_of(5.0, summary["sorted"], StatMetrics.HIGHER), -1, "no pct")
	assert_eq(StatPercentiles.rank_of(5.0, summary["sorted"], StatMetrics.HIGHER), 1, "rank one")


func test_an_empty_cohort_summarizes_to_zero() -> void:
	var summary := StatPercentiles.summarize([])
	assert_eq(int(summary["count"]), 0, "empty count")
	assert_eq(float(summary["median"]), 0.0, "empty median")
	assert_eq(float(summary["mean"]), 0.0, "empty mean")
	assert_true((summary["sorted"] as Array).is_empty(), "empty sorted")


func test_median_and_mean_handle_even_and_odd_cohorts() -> void:
	var odd := StatPercentiles.summarize([1.0, 2.0, 6.0])
	assert_eq(float(odd["median"]), 2.0, "odd median is the middle")
	assert_almost_eq(float(odd["mean"]), 3.0, 0.0001, "odd mean is the average")
	var even := StatPercentiles.summarize([1.0, 2.0, 4.0, 10.0])
	assert_eq(float(even["median"]), 3.0, "even median averages the pair")
	assert_almost_eq(float(even["mean"]), 4.25, 0.0001, "even mean is the average")


func test_equal_values_within_the_tolerance_share_rank_and_percentile() -> void:
	var sorted := _sorted([1.0, 1.0 + 5e-7])
	assert_eq(StatPercentiles.percentile_of(1.0, sorted, StatMetrics.HIGHER), 50, "tolerance tie")
	assert_eq(StatPercentiles.rank_of(1.0, sorted, StatMetrics.HIGHER), 1, "tie shares rank one")
	assert_eq(StatPercentiles.rank_of(2.0, sorted, StatMetrics.HIGHER), 1, "above both ranks one")


func test_reading_returns_nothing_for_an_absent_entity() -> void:
	var values := {"a": 10.0, "b": 20.0}
	assert_true(StatPercentiles.reading("missing", values, _sorted(values.values()),
		StatMetrics.HIGHER).is_empty(), "an absent entity gets no reading")


func test_reading_carries_the_full_math() -> void:
	var values := {"a": 10.0, "b": 20.0, "c": 30.0}
	var result := StatPercentiles.reading("b", values, _sorted(values.values()),
		StatMetrics.HIGHER)
	assert_eq(float(result.get("value", 0.0)), 20.0, "value kept")
	assert_eq(int(result.get("percentile", -1)), 50, "middle is 50")
	assert_eq(int(result.get("rank", 0)), 2, "middle ranks second")
	assert_eq(int(result.get("count", 0)), 3, "cohort size three")
	assert_eq(float(result.get("median", 0.0)), 20.0, "median kept")
	assert_almost_eq(float(result.get("mean", 0.0)), 20.0, 0.0001, "mean kept")


func test_percentiles_are_monotonic_and_deterministic() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 290801
	for iteration in range(40):
		var values: Array = []
		for i in range(rng.randi_range(2, 40)):
			values.append(float(rng.randi_range(-50, 50)))
		var sorted: Array = StatPercentiles.summarize(values)["sorted"]
		var previous := -2
		for raw in sorted:
			var value := float(raw)
			var pct := StatPercentiles.percentile_of(value, sorted, StatMetrics.HIGHER)
			assert_gte(pct, previous, "iteration %d lost monotonicity" % iteration)
			assert_eq(pct, StatPercentiles.percentile_of(value, sorted, StatMetrics.HIGHER),
				"iteration %d lost determinism" % iteration)
			previous = pct
		var last_rank := 999999
		for raw in sorted:
			var rank := StatPercentiles.rank_of(float(raw), sorted, StatMetrics.HIGHER)
			assert_lte(rank, last_rank, "iteration %d lost rank order" % iteration)
			last_rank = rank


func test_lower_is_better_flips_the_worse_side() -> void:
	var sorted := _sorted([1.0, 2.0, 3.0])
	assert_eq(StatPercentiles.percentile_of(1.0, sorted, StatMetrics.LOWER), 83, "low is best")
	assert_eq(StatPercentiles.rank_of(1.0, sorted, StatMetrics.LOWER), 1, "low ranks first")
	assert_eq(StatPercentiles.percentile_of(3.0, sorted, StatMetrics.LOWER), 17, "high is worst")
	assert_eq(StatPercentiles.rank_of(3.0, sorted, StatMetrics.LOWER), 3, "high ranks last")


func _linear_percentile(value: float, sorted: Array, direction: String) -> int:
	var count := sorted.size()
	if count <= 1:
		return -1
	var worse := 0
	var equal := 0
	for raw in sorted:
		var other := float(raw)
		if absf(other - value) <= StatPercentiles.EPSILON:
			equal += 1
		elif direction == StatMetrics.LOWER:
			if other > value + StatPercentiles.EPSILON:
				worse += 1
		elif other < value - StatPercentiles.EPSILON:
			worse += 1
	return clampi(roundi(100.0 * (float(worse) + 0.5 * float(equal)) / float(count)), 0, 100)


func _linear_rank(value: float, sorted: Array, direction: String) -> int:
	var better := 0
	for raw in sorted:
		var other := float(raw)
		if direction == StatMetrics.LOWER:
			if other < value - StatPercentiles.EPSILON:
				better += 1
		elif other > value + StatPercentiles.EPSILON:
			better += 1
	return better + 1


func test_binary_search_matches_the_linear_reference_exactly() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 308401
	var directions := [StatMetrics.HIGHER, StatMetrics.LOWER, StatMetrics.NEUTRAL]
	for iteration in range(120):
		var values: Array = []
		var count := rng.randi_range(0, 48)
		var base := float(rng.randi_range(-10, 10))
		for i in range(count):
			var picked := int(rng.randi_range(0, 5))
			if picked == 0:
				values.append(base)
			elif picked == 1:
				values.append(base + StatPercentiles.EPSILON * 0.5)
			elif picked == 2:
				values.append(base - StatPercentiles.EPSILON * 0.5)
			elif picked == 3:
				values.append(base + StatPercentiles.EPSILON * 1.5)
			else:
				values.append(base + float(rng.randi_range(-100, 100)) * 0.1)
		var sorted: Array = StatPercentiles.summarize(values)["sorted"]
		for direction in directions:
			for raw in sorted:
				var value := float(raw)
				assert_eq(StatPercentiles.percentile_of(value, sorted, str(direction)),
					_linear_percentile(value, sorted, str(direction)),
					"iteration %d percentile drifted for %s" % [iteration, str(direction)])
				assert_eq(StatPercentiles.rank_of(value, sorted, str(direction)),
					_linear_rank(value, sorted, str(direction)),
					"iteration %d rank drifted for %s" % [iteration, str(direction)])


func test_large_cohort_ranking_is_log_linear() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 308402
	var values: Array = []
	for i in range(53000):
		values.append(float(i) + float(rng.randi_range(0, 3)) * 0.25)
	var sorted: Array = StatPercentiles.summarize(values)["sorted"]
	var started := Time.get_ticks_msec()
	var checksum := 0
	for i in range(4000):
		var value := float(sorted[(i * 13) % sorted.size()])
		checksum += StatPercentiles.percentile_of(value, sorted, StatMetrics.HIGHER)
		checksum += StatPercentiles.rank_of(value, sorted, StatMetrics.LOWER)
	var elapsed := Time.get_ticks_msec() - started
	assert_gt(checksum, 0, "the large cohort produced no readings")
	if GdToolsNativeCoverage._active:
		return
	assert_lte(elapsed, 2500, "a 53k cohort took %d ms to rank" % elapsed)
