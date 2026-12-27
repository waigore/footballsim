extends GdToolsTest


const SHARED_SEED := "7043"

var opened: Array = []


func before_all() -> void:
	MarketSandbox.set_quiet(true)
	TestMarketFixture.open("market_sandbox")


func after_all() -> void:
	TestMarketFixture.close_all(opened)
	MarketSandbox.set_quiet(false)


func test_the_deal_verb_is_deterministic() -> void:
	_repeats("deal", {"seed": SHARED_SEED})


func test_the_season_verb_is_byte_identical_on_a_repeat() -> void:
	_repeats("season", _fast_options("season"))


func test_the_fuzz_corpus_is_byte_identical_and_stops_where_it_was_told() -> void:
	var options := _plan_options("fuzz")
	var cut := int(options["stop_at"])
	var first := MarketSandbox.transcript("fuzz", options)
	assert_eq(first, MarketSandbox.transcript("fuzz", options),
		"the fuzz corpus changed its transcript between runs")
	var full: Dictionary = JSON.parse_string(first)
	assert_eq(int(full.get("executed", -1)), cut,
		"the fuzz corpus did not stop at step %d" % cut)
	var zero := options.duplicate()
	zero["stop_at"] = "0"
	var halted: Dictionary = JSON.parse_string(MarketSandbox.transcript("fuzz", zero))
	assert_eq(int(halted.get("executed", -1)), 0, "stop_at 0 still executed a step")
	assert_true((halted.get("transcript", []) as Array).is_empty(),
		"stop_at 0 still wrote a transcript row")


func _repeats(verb: String, options: Dictionary) -> void:
	var first := MarketSandbox.transcript(verb, options)
	var second := MarketSandbox.transcript(verb, options)
	assert_eq(first, second, "the %s verb changed its transcript between runs" % verb)


func _fast_options(verb: String) -> Dictionary:
	match verb:
		"season":
			return {"seasons": "1", "seed": SHARED_SEED}
		"fuzz":
			return _plan_options("fuzz")
	return {"seed": SHARED_SEED}


func _plan_options(verb: String) -> Dictionary:
	return {"clubs": "4", "days": "3", "deals": "8", "stop_at": "3", "seed": "%s" % verb}
