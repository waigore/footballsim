extends GdToolsTest


const VERBS := ["ai", "amort", "clauses", "clearance", "constraints", "contracts", "deal", "ffp",
	"fuzz", "ledger", "loan", "move", "news", "prize", "register", "season", "ui-fixture", "war",
	"windows", "youth"]
const SINGLE_BUDGET_MS := 2000
const WORLD_BUDGET_MS := 10000
const AI_BUDGET_MS := 20000
const SHARED_SEED := "7043"
const UI_FORBIDDEN := ["res://scenes", "res://scripts/view", "res://scripts/ui",
	"res://ui", "MatchEngine", "PitchView", "MatchView"]

var opened: Array = []


func before_all() -> void:
	MarketSandbox.set_quiet(true)
	TestMarketFixture.open("market_sandbox")


func after_all() -> void:
	TestMarketFixture.close_all(opened)
	MarketSandbox.set_quiet(false)


func test_every_verb_is_registered_and_has_its_own_file() -> void:
	for verb in VERBS:
		assert_true(MarketSandbox.has_verb(verb), "the sandbox dropped the %s verb" % verb)
		var path := MarketSandbox.path_of(verb)
		assert_true(FileAccess.file_exists(path), "the %s verb has no file at %s" % [verb, path])
	var registered: Array = MarketSandbox.verbs()
	assert_eq(registered.size(), VERBS.size(), "the sandbox registers a stray verb")


func test_every_verb_loads_only_its_allowlist() -> void:
	for verb in VERBS:
		var loaded := MarketSandbox.loaded_modules(verb)
		var allowed := MarketSandbox.allowlist(verb)
		assert_true(MarketSandbox.isolated(verb),
			"%s loads %s but allows %s" % [verb, JSON.stringify(loaded), JSON.stringify(allowed)])
		assert_false(allowed.is_empty(), "the %s verb declares no allowlist" % verb)


func test_the_contract_verb_cannot_load_the_deal_engine_and_the_deal_verb_cannot_load_ai() -> void:
	var contracts := MarketSandbox.loaded_modules("contracts")
	for forbidden in ["MarketDeals", "MarketDealCommit", "MarketAi"]:
		assert_false(contracts.has(forbidden), "contracts quietly loaded %s" % forbidden)
	var deal := MarketSandbox.loaded_modules("deal")
	for forbidden in ["MarketAi", "MarketNews", "MarketCompleteness"]:
		assert_false(deal.has(forbidden), "deal quietly loaded %s" % forbidden)
	var windows := MarketSandbox.loaded_modules("windows")
	assert_eq(windows, ["FixtureCalendar", "MarketWindows"],
		"windows loads more than the calendar it reads")


func test_no_verb_loads_a_scene_a_view_or_the_match_engine() -> void:
	for verb in VERBS:
		var source := FileAccess.get_file_as_string(MarketSandbox.path_of(verb))
		for forbidden in UI_FORBIDDEN:
			assert_false(source.contains(forbidden),
				"the %s verb reaches for %s" % [verb, forbidden])


func test_no_verb_can_select_the_retired_advance_mode() -> void:
	var retired := ["fixture_days", "every_day", "ADVANCE_MODES"]
	for verb in VERBS:
		var source := FileAccess.get_file_as_string(MarketSandbox.path_of(verb))
		for token in retired:
			assert_false(source.contains(token),
				"the %s verb still selects the retired advance mode via %s" % [verb, token])
	var sandbox := FileAccess.get_file_as_string("res://tools/market_sim/sandbox.gd")
	for token in retired:
		assert_false(sandbox.contains(token),
			"the sandbox still carries the retired advance mode via %s" % token)


func test_the_deal_verb_is_deterministic() -> void:
	_repeats("deal", {"seed": SHARED_SEED})


func test_the_deal_verb_proves_the_wage_budget_and_the_override() -> void:
	var first := MarketSandbox.transcript("deal", {"wage": "1", "seed": SHARED_SEED})
	var second := MarketSandbox.transcript("deal", {"wage": "1", "seed": SHARED_SEED})
	assert_eq(first, second, "the wage probe changed its transcript between runs")
	var out := MarketSandbox.run("deal", {"wage": "1", "seed": SHARED_SEED})
	assert_true(bool(out.get("ok", false)), "the wage probe failed: %s" % JSON.stringify(out))
	assert_eq(str(out.get("refused", "")), MarketDealRules.WAGE_BUDGET,
		"the probe refused with the wrong code")
	assert_eq(str(out.get("forced", "")), MarketDealRecords.SIGNED,
		"force did not sign over the budget")
	assert_true(bool(out.get("override", false)), "the override was not stamped")


func test_every_light_verb_is_byte_identical_on_a_repeat() -> void:
	for verb in ["clauses", "clearance", "ffp", "ledger", "loan", "windows"]:
		_repeats(verb, _fast_options(verb))


func test_every_mid_weight_verb_is_byte_identical_on_a_repeat() -> void:
	for verb in ["move", "news", "register", "contracts", "war"]:
		_repeats(verb, _fast_options(verb))


func test_the_season_verb_is_byte_identical_on_a_repeat() -> void:
	_repeats("season", _fast_options("season"))


func test_the_youth_verb_is_byte_identical_on_a_repeat() -> void:
	_repeats("youth", _fast_options("youth"))


func test_the_ui_fixture_and_ai_verbs_are_byte_identical_on_a_repeat() -> void:
	for verb in ["ui-fixture", "ai"]:
		_repeats(verb, _fast_options(verb))


func test_the_windows_verb_is_deterministic_and_isolated() -> void:
	var options := {"date": "2026-08-01"}
	var first: Dictionary = MarketSandbox.run("windows", options)
	var second: Dictionary = MarketSandbox.run("windows", options)
	assert_eq(JSON.stringify(first), JSON.stringify(second), "the windows verb drifted")
	assert_eq(int(first.get("open", -1)), (first.get("associations", []) as Array).size() - 1,
		"August does not open every association but Korea")
	assert_true(MarketSandbox.isolated("windows"), "the windows verb is not isolated")


func test_the_register_verb_forces_every_list_failure() -> void:
	for inject in ["permit", "list_full", "homegrown_min", "non_eu_cap"]:
		var out: Dictionary = MarketSandbox.run("register",
			{"competition": "PL", "inject": inject, "seed": SHARED_SEED})
		assert_true(bool(out.get("ok", false)),
			"the register injection %s did not land: %s" % [inject, JSON.stringify(out)])
		assert_true(MarketSandbox.is_failure_inject(inject), "%s is not a failure inject" % inject)
	var u21: Dictionary = MarketSandbox.run("register",
		{"competition": "PL", "inject": "u21", "seed": SHARED_SEED})
	assert_true(bool(u21.get("ok", false)), "the U21 exemption check did not hold")


func test_the_ffp_verb_forces_an_embargo_and_a_deduction() -> void:
	for inject in ["embargo", "deduction"]:
		var out: Dictionary = MarketSandbox.run("ffp", {"inject": inject, "seed": SHARED_SEED})
		assert_true(bool(out.get("ok", false)),
			"the ffp injection %s did not land: %s" % [inject, JSON.stringify(out)])
		assert_eq(str(out.get("injected", "")), inject, "the ffp verb lost its injection name")


func test_the_clearance_verb_forces_a_failed_clearance() -> void:
	var out: Dictionary = MarketSandbox.run("clearance",
		{"inject": "clearance", "seed": SHARED_SEED})
	assert_true(MarketSandbox.is_failure_inject("clearance"), "clearance is not a failure inject")
	assert_eq(str(out.get("injected", "")), "clearance", "clearance lost its injection name")


func test_the_move_verb_keeps_both_clubs_lines_with_no_ai_or_news_loaded() -> void:
	var out: Dictionary = MarketSandbox.run("move", {"seed": SHARED_SEED})
	assert_true(bool(out.get("ok", false)), "the move verb did not settle: %s" % JSON.stringify(out))
	var clubs: Array = out.get("clubs", [])
	assert_true(clubs.has(str(out.get("from", ""))), "the move dropped the old club's line")
	assert_true(clubs.has(str(out.get("to", ""))), "the move wrote no line for the buying club")
	assert_false((out.get("history", []) as Array).is_empty(), "the move wrote no history spell")
	var loaded := MarketSandbox.loaded_modules("move")
	for forbidden in ["MarketAi", "MarketNews"]:
		assert_false(loaded.has(forbidden), "the move verb loaded %s" % forbidden)


func test_the_shared_fixture_restores_a_pristine_market_save() -> void:
	assert_true(TestMarketFixture.ready(), "the market fixture never minted a save")
	var first := TestMarketFixture.fresh("Fixture A")
	assert_not_null(first, "the fixture restored no save")
	assert_true(bool(MarketWindows.state(TestMarketFixture.DATE, "ENG").get("open", false)),
		"the fixture save is outside the summer window")
	var deals := int(PLDatabase.row("SELECT COUNT(*) AS n FROM deal;").get("n", 0))
	assert_eq(deals, 0, "the pristine save already holds a deal")
	opened.append(first)
	first.close()
	var second := TestMarketFixture.fresh("Fixture B")
	assert_not_null(second, "the fixture did not restore a second save")
	assert_eq(int(PLDatabase.row("SELECT COUNT(*) AS n FROM deal;").get("n", 0)), 0,
		"the second restore inherited a deal")
	opened.append(second)


func test_the_cli_and_the_fixture_agree_on_the_same_args() -> void:
	var options := {"date": "2026-08-01"}
	MarketSandbox.begin({})
	var via_sandbox := MarketSandbox.transcript("windows", options)
	MarketSandbox.clean({})
	MarketSandbox.begin({})
	var via_direct: Dictionary = (load(MarketSandbox.path_of("windows")) as Script).run(options)
	MarketSandbox.clean({})
	assert_eq(JSON.stringify(via_direct), via_sandbox,
		"the CLI path and the in-process path disagree on the windows transcript")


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


func test_every_single_subsystem_verb_runs_under_two_seconds() -> void:
	var budget := _budget(SINGLE_BUDGET_MS)
	if budget <= 0:
		return
	for verb in ["clauses", "clearance", "deal", "ffp", "ledger", "loan", "move", "news",
			"register", "windows"]:
		var started := Time.get_ticks_msec()
		MarketSandbox.run(verb, {})
		var elapsed := Time.get_ticks_msec() - started
		assert_lt(elapsed, budget, "the %s verb took %d ms" % [verb, elapsed])


func test_the_world_scale_verbs_fit_their_own_budget() -> void:
	var budget := _budget(WORLD_BUDGET_MS)
	if budget <= 0:
		return
	for verb in ["season", "youth"]:
		var options := {"seasons": "1"} if verb == "season" else {"seasons": "1", "clubs": "20"}
		var started := Time.get_ticks_msec()
		MarketSandbox.run(verb, options)
		var elapsed := Time.get_ticks_msec() - started
		assert_lt(elapsed, budget, "the %s verb took %d ms" % [verb, elapsed])


func test_the_contracts_and_ui_fixture_verbs_fit_their_own_budget() -> void:
	var budget := _budget(WORLD_BUDGET_MS)
	if budget <= 0:
		return
	for verb in ["contracts", "ui-fixture"]:
		var options := {"clubs": "20", "days": "30"} if verb == "contracts" \
			else {"deals": "2", "out": "user://market_sandbox_budget.sqlite"}
		var started := Time.get_ticks_msec()
		MarketSandbox.run(verb, options)
		var elapsed := Time.get_ticks_msec() - started
		assert_lt(elapsed, budget, "the %s verb took %d ms" % [verb, elapsed])


func test_the_ai_verb_lands_a_season_under_twenty_seconds() -> void:
	var budget := _budget(AI_BUDGET_MS)
	if budget <= 0:
		return
	var started := Time.get_ticks_msec()
	var out: Dictionary = MarketSandbox.run("ai", {"clubs": "20", "days": "30"})
	var elapsed := Time.get_ticks_msec() - started
	assert_lt(elapsed, budget, "the ai verb took %d ms" % elapsed)
	assert_gt(int(out.get("signed", 0)), 0, "the ai verb signed nobody")


func _budget(raw_ms: int) -> int:
	return 0 if GdToolsNativeCoverage._active else raw_ms


func _repeats(verb: String, options: Dictionary) -> void:
	var first := MarketSandbox.transcript(verb, options)
	var second := MarketSandbox.transcript(verb, options)
	assert_eq(first, second, "the %s verb changed its transcript between runs" % verb)


func _fast_options(verb: String) -> Dictionary:
	match verb:
		"ai":
			return {"clubs": "6", "days": "5", "seed": SHARED_SEED}
		"season":
			return {"seasons": "1", "seed": SHARED_SEED}
		"youth":
			return {"seasons": "1", "clubs": "6", "seed": SHARED_SEED}
		"contracts":
			return {"clubs": "6", "days": "5", "seed": SHARED_SEED}
		"news":
			return {"deals": "6", "seed": SHARED_SEED}
		"move":
			return {"clubs": "6", "seed": SHARED_SEED}
		"ui-fixture":
			return {"deals": "2", "out": "user://market_sandbox_budget.sqlite",
				"seed": SHARED_SEED}
		"fuzz":
			return _plan_options("fuzz")
	return {"seed": SHARED_SEED}


func _plan_options(verb: String) -> Dictionary:
	return {"clubs": "4", "days": "3", "deals": "8", "stop_at": "3", "seed": "%s" % verb}
