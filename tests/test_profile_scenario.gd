extends GdToolsTest


func test_parse_reads_the_scenario_flag() -> void:
	var runner := ProfileScenario.new()
	runner.parse(["--profile-scenario=busy-continue", "--headless"])
	assert_true(runner.is_enabled(), "the scenario flag did not enable the runner")
	assert_eq(runner.scenario, "busy-continue", "the scenario name was not kept")

func test_parse_reads_the_seed_and_hud() -> void:
	var runner := ProfileScenario.new()
	runner.parse(["--profile-scenario=market-window", "--profile-seed=4242", "--perf-hud"])
	assert_eq(runner.seed_value, 4242, "the seed override was dropped")
	assert_true(runner.perf_hud, "the perf hud flag was dropped")

func test_an_unknown_scenario_stays_disabled() -> void:
	var runner := ProfileScenario.new()
	runner.parse(["--profile-scenario=not-a-scenario"])
	assert_false(runner.is_enabled(), "an unknown scenario turned the runner on")

func test_every_named_scenario_is_known() -> void:
	var runner := ProfileScenario.new()
	for name in ProfileScenario.SCENARIOS:
		runner.scenario = ""
		runner.enabled = false
		runner.parse(["--profile-scenario=%s" % name])
		assert_true(runner.is_enabled(), "the built-in scenario %s was rejected" % name)

func test_scratch_dirs_are_isolated_from_player_saves() -> void:
	var runner := ProfileScenario.new()
	runner.scenario = "live"
	runner.parse(["--profile-scenario=live"])
	assert_true(runner.scratch_save_dir().begins_with("user://profile_"),
		"the scratch save dir left the player's saves")
	assert_true(runner.scratch_cache_dir().begins_with("user://profile_"),
		"the scratch cache dir left the player's cache")
	assert_eq(runner.scratch_save_dir(), runner.scratch_save_dir(),
		"the scratch save dir was not stable across reads")

func test_the_busy_threshold_fits_the_current_schedule() -> void:
	assert_gte(ProfileScenario.BUSY_DUE, 40,
		"the busy-continue day threshold is under the current 52-fixture peak")

func test_hud_frame_seconds_sum_the_sample_ms() -> void:
	var seconds := ProfileScenarioHud.frames_seconds([1000.0, 500.0, 500.0])
	assert_almost_eq(seconds, 2.0, 0.001, "the hud helper did not sum frame ms into seconds")

func test_runs_bind_the_host_for_dispatch() -> void:
	var runner := ProfileScenario.new()
	var bound := ProfileScenarioRuns.new(runner)
	assert_eq(bound.host, runner, "the scenario runs helper lost its host")
