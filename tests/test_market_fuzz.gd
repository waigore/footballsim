extends GdToolsTest


const Fuzz = preload("res://tools/market_sim/fuzz.gd")
var SAVE_DIR := TestScratch.dir("saves_market_fuzz_591")
var CACHE_DIR := TestScratch.dir("cache_market_fuzz_591")


func before_all() -> void:
	MarketConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func after_all() -> void:
	MarketConstraints.assert_on_breach = true
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _run(extra: Dictionary = {}) -> Dictionary:
	var options := {"seed": "7", "clubs": "6", "days": "3", "deals": "9"}
	for key in extra:
		options[key] = extra[key]
	return Fuzz.run(options)


func _setup() -> void:
	TestScratch.clear(SAVE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func test_same_seed_produces_the_same_transcript() -> void:
	_setup()
	var first := _run({"lite": "1"})
	_setup()
	var second := _run({"lite": "1"})
	assert_eq(str(first["hash"]), str(second["hash"]), "the transcript hash drifted")
	assert_eq(first["transcript"], second["transcript"], "the transcript drifted")


func test_both_tick_modes_agree() -> void:
	_setup()
	var every := _run({"mode": "every_day", "lite": "1"})
	_setup()
	var fixtures := _run({"mode": "fixture_days", "lite": "1"})
	assert_eq(bool(every["ok"]), bool(fixtures["ok"]), "the modes disagree on the verdict")
	assert_eq(_sorted(every["breaches"]), _sorted(fixtures["breaches"]),
		"the modes disagree on the predicate set")


func _sorted(ids: Array) -> Array:
	var out := ids.duplicate()
	out.sort()
	return out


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


func test_default_corpus_and_deferred() -> void:
	_setup()
	var result := _run({"days": "30", "deals": "12"})
	assert_true(bool(result["ok"]), "the default corpus reported %s" % str(result["breaches"]))
	assert_eq(int(result["deferred"]), int(MarketConstraints.registry_counts()["deferred"]),
		"the fuzz summary reports the wrong deferred count")
	for key in ["window_edge", "clearance_pass", "clearance_fail", "force", "block",
			"obligation", "month_tick", "wage_budget", "wage_override", "arrears_refuse",
			"arrears_completeness"]:
		assert_true((result["covered"] as Dictionary).has(key), "the corpus missed %s" % key)
	assert_eq((result["breaches"] as Array).filter(func(item): return MarketConstraints.DEFERRED.has(
		str(item))).size(), 0, "a deferred predicate was reported as a breach")
