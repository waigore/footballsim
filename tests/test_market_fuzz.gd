extends GdToolsTest


const Fuzz = preload("res://tools/market_sim/fuzz.gd")
var SAVE_DIR := TestScratch.dir("saves_market_fuzz_591")
var CACHE_DIR := TestScratch.dir("cache_market_fuzz_591")


func before_all() -> void:
	MarketConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	MarketConstraints.assert_on_breach = true
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _run(extra: Dictionary = {}) -> Dictionary:
	var options := {"seed": "7", "clubs": "6", "days": "3", "deals": "9"}
	for key in extra:
		options[key] = extra[key]
	return Fuzz.run(options)


func _setup() -> void:
	TestScratch.clear(SAVE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func test_same_seed_produces_the_same_transcript() -> void:
	_setup()
	var first := _run({"lite": "1"})
	_setup()
	var second := _run({"lite": "1"})
	assert_eq(str(first["hash"]), str(second["hash"]), "the transcript hash drifted")
	assert_eq(first["transcript"], second["transcript"], "the transcript drifted")


func test_plant_is_caught_and_replays() -> void:
	_setup()
	var planted := _run({"plant": "signed_after_commit", "lite": "1"})
	assert_false(bool(planted["ok"]), "the plant was not caught")
	assert_eq(str((planted["breach"] as Dictionary).get("predicate", "")), "C-MONEY-02",
		"the plant did not name C-MONEY-02")
	var step := int((planted["breach"] as Dictionary).get("step", 0))
	assert_true(step > 0, "the plant reported no step")
	_setup()
	var replay := _run({"plant": "signed_after_commit", "lite": "1", "stop-at": str(step)})
	assert_eq(str((replay["breach"] as Dictionary).get("predicate", "")), "C-MONEY-02",
		"the replay did not reproduce the breach")
	assert_eq(int((replay["breach"] as Dictionary).get("step", 0)), step,
		"the replay landed on a different step")
	_setup()
	var before := _run({"plant": "signed_after_commit", "lite": "1", "stop-at": str(step - 1)})
	assert_true(bool(before["ok"]), "stopping one step early still reported a breach")


func test_news_fuzz_plants_are_named() -> void:
	var cases := {
		"news_saga_key_split": "C-NEWS-01",
		"news_unregistered_without_saga_stage": "C-NEWS-02",
		"news_saga_foreign_move": "C-NEWS-03",
	}
	for plant in cases:
		_setup()
		var result := _run({"plant": str(plant), "lite": "1"})
		assert_false(bool(result["ok"]), "%s was not caught by the fuzz" % str(plant))
		assert_eq(str((result["breach"] as Dictionary).get("predicate", "")),
			str(cases[plant]), "%s named another predicate" % str(plant))


func test_clause_fuzz_plant_is_named() -> void:
	_setup()
	var result := _run({"plant": "clause_met_stale", "lite": "1"})
	assert_false(bool(result["ok"]), "clause_met_stale was not caught by the fuzz")
	assert_eq(str((result["breach"] as Dictionary).get("predicate", "")), "C-CLAUSE-02",
		"clause_met_stale named another predicate")


func test_default_corpus_and_deferred() -> void:
	_setup()
	var result := _run({"days": "30", "deals": "12"})
	assert_true(bool(result["ok"]), "the default corpus reported %s" % str(result["breaches"]))
	assert_eq(int(result["deferred"]), int(MarketConstraints.registry_counts()["deferred"]),
		"the fuzz summary reports the wrong deferred count")
	for key in ["window_edge", "clearance_pass", "clearance_fail", "force", "block",
			"obligation", "month_tick", "wage_budget", "wage_override", "arrears_refuse",
			"arrears_completeness", "clause"]:
		assert_true((result["covered"] as Dictionary).has(key), "the corpus missed %s" % key)
	assert_eq((result["breaches"] as Array).filter(func(item): return MarketConstraints.DEFERRED.has(
		str(item))).size(), 0, "a deferred predicate was reported as a breach")
