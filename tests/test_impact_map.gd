extends GdToolsTest


const SELECTOR := "res://tools/ci/select_impacted_tests.py"


func _selection(path: String) -> String:
	var out: Array = []
	var code := OS.execute("python3",
		[ProjectSettings.globalize_path(SELECTOR),
			"--map", ProjectSettings.globalize_path("res://tests/impact_map.toml"), path],
		out, false)
	assert_eq(code, 0, "the selector failed on %s: %s" % [path, "\n".join(out)])
	return "\n".join(out).strip_edges()


func _lines(text: String) -> Array:
	var out: Array = []
	for line in text.split("\n"):
		if not line.strip_edges().is_empty():
			out.append(line.strip_edges())
	return out


func test_check_complete_enforces_domain_width_and_unique_suites() -> void:
	var out: Array = []
	var code := OS.execute("python3",
		[ProjectSettings.globalize_path(SELECTOR), "--check-complete",
			"--map", ProjectSettings.globalize_path("res://tests/impact_map.toml")],
		out, false)
	assert_eq(code, 0,
		"the impact map failed --check-complete (unmapped path, more than 15 "
		+ "suites in a domain, or duplicate suite names): %s" % "\n".join(out))


func test_the_retired_league_catch_alls_stay_peeled() -> void:
	var expectations := {
		"scripts/sim/shared/fixture_calendar.gd": "tests/test_fixture_calendar.gd",
		"scripts/sim/league/league_promotion.gd": "tests/test_league_rules.gd",
		"scripts/sim/league/league_planner.gd": "tests/test_pre_match.gd",
		"scripts/sim/market/market_seed.gd": "tests/test_market_finance.gd",
		"scripts/data/market_currency.gd": "tests/test_market_finance.gd",
		"scripts/data/market_rules.gd": "tests/test_market_finance.gd",
		"scripts/ui/league_calendar.gd": "tests/test_ui_calendar_board.gd",
		"scripts/ui/league_month.gd": "tests/test_ui_calendar_board.gd",
		"scripts/ui/league_stats_actions.gd": "tests/test_ui_stats_board.gd",
		"scripts/ui/league_text_field.gd": "tests/test_ui_system_board.gd",
	}
	for path in expectations:
		var suites := _lines(_selection(path))
		assert_true(suites.has(expectations[path]),
			"%s lost its theme suite: %s" % [path, JSON.stringify(suites)])
		assert_true(suites.size() <= 15,
			"%s expanded to %d suites; a peeled league residual must stay <=15"
			% [path, suites.size()])


func test_entity_door_peels_keep_the_door_suite() -> void:
	var expectations := {
		"scripts/ui/cup_card.gd": "tests/test_entity_doors.gd",
		"scripts/ui/league_europe_stage.gd": "tests/test_entity_doors.gd",
		"ui/components/picker_card.gd": "tests/test_entity_doors.gd",
		"scripts/ui/market_board_chrome.gd": "tests/test_entity_doors.gd",
		"scripts/ui/table_row.gd": "tests/test_entity_doors.gd",
	}
	for path in expectations:
		var suites := _lines(_selection(path))
		assert_true(suites.has(expectations[path]),
			"%s lost the door suite: %s" % [path, JSON.stringify(suites)])
		assert_true(suites.size() <= 15,
			"%s expanded to %d suites; a peeled door path must stay <=15"
			% [path, suites.size()])


func test_pl_db_close_reset_rides_save_not_the_whole_tree() -> void:
	var suites := _lines(_selection("scripts/data/pl_db.gd"))
	assert_true(suites.has("tests/test_league_save.gd"),
		"a PLDatabase close/reset edit lost the save suite: %s" % JSON.stringify(suites))
	assert_true(suites.size() <= 4,
		"a PLDatabase edit expanded to %d suites; close/reset memo rides save "
		% suites.size() + "instead of search or the whole data tree")


func test_a_shared_fixture_change_still_runs_the_full_tree() -> void:
	assert_eq(_selection("tests/support/squad.gd"), "ALL",
		"a shared fixture edit no longer asks for the full suite")
	assert_eq(_selection("tests/support/scratch.gd"), "tests/test_scratch_hygiene.gd",
		"a scratch edit lost its own hygiene peel")
	assert_ne(_selection("tests/support/chrome_host.gd"), "ALL",
		"a chrome_host edit rode the support catch-all")
	var chrome_host := _lines(_selection("tests/support/chrome_host.gd"))
	assert_eq(chrome_host, ["tests/test_ui_state.gd"],
		"a chrome_host edit lost its narrow peel: %s" % JSON.stringify(chrome_host))


func test_a_suite_edit_runs_only_that_suite() -> void:
	var suites := _lines(_selection("tests/test_league_save.gd"))
	assert_eq(suites, ["tests/test_league_save.gd"],
		"editing one suite pulled in more: %s" % JSON.stringify(suites))


func test_a_family_shell_edit_stays_on_its_own_oracles() -> void:
	var availability := _lines(_selection("scripts/sim/league/availability_constraints.gd"))
	assert_true(availability.has("tests/test_availability_constraints.gd"),
		"a family shell edit lost its own oracle: %s" % JSON.stringify(availability))
	assert_true(availability.has("tests/test_conditions_constraints.gd"),
		"a family shell edit lost the shared family count: %s" % JSON.stringify(availability))
	assert_false(availability.has("tests/test_market_constraints.gd"),
		"a family shell edit dragged another family: %s" % JSON.stringify(availability))
	assert_true(availability.size() <= 4,
		"a family shell edit expanded to %d suites" % availability.size())
	var subs := _lines(_selection("scripts/sim/match_engine/substitutions_constraints.gd"))
	assert_true(subs.has("tests/test_substitutions_constraints.gd"),
		"a substitutions shell edit lost its own oracle: %s" % JSON.stringify(subs))
	assert_false(subs.has("tests/test_market_constraints.gd"),
		"a substitutions shell edit dragged another family: %s" % JSON.stringify(subs))
	assert_true(subs.size() <= 6,
		"a substitutions shell edit expanded to %d suites" % subs.size())


func test_the_amortisation_module_stays_on_its_own_suite() -> void:
	var suites := _lines(_selection("scripts/sim/market/market_amortisation.gd"))
	assert_eq(suites, ["tests/test_market_amortisation.gd"],
		"an amortisation edit expanded past its suite: %s" % JSON.stringify(suites))


func test_a_cup_settle_edit_stays_off_the_league_domain() -> void:
	var suites := _lines(_selection("scripts/sim/league/league_season_sim.gd"))
	assert_true(suites.has("tests/test_lineup_constraints.gd"),
		"a season-sim LineupSelection edit lost the lineup suite: %s" % JSON.stringify(suites))
	assert_true(suites.has("tests/test_match_floor.gd"),
		"a season-sim LineupSelection edit lost the floor harness: %s" % JSON.stringify(suites))
	assert_true(suites.size() <= 10,
		"a season-sim edit expanded to %d suites; the sim must stay on the lineup "
		% suites.size() + "peel so tier 1 fits five minutes")
	assert_false(suites.has("tests/test_league_season.gd"),
		"a season-sim edit rode the season engine: %s" % JSON.stringify(suites))
	assert_false(suites.has("tests/test_cup_season.gd"),
		"a season-sim edit rode the cup season harness: %s" % JSON.stringify(suites))


func test_goal_clip_edits_stay_off_the_league_domain() -> void:
	var pack := _lines(_selection("scripts/sim/goal/goal_highlight.gd"))
	assert_true(pack.has("tests/test_goal_highlights.gd"),
		"a goal-pack edit lost the highlights suite: %s" % JSON.stringify(pack))
	assert_true(pack.has("tests/test_match_report_constraints.gd"),
		"a goal-pack edit lost the report constraint suite: %s" % JSON.stringify(pack))
	assert_true(pack.size() <= 4,
		"a goal-pack edit expanded to %d suites; clip paths must stay on goal_clips "
		% pack.size() + "so tier 1 fits five minutes")
	assert_false(pack.has("tests/test_league_season.gd"),
		"a goal-pack edit rode the season engine: %s" % JSON.stringify(pack))
	var store := _lines(_selection("scripts/data/league_clips.gd"))
	assert_true(store.has("tests/test_goal_highlights.gd"),
		"a clip-store LineupSelection edit lost the highlights suite: %s" % JSON.stringify(store))
	assert_true(store.has("tests/test_lineup_constraints.gd"),
		"a clip-store LineupSelection edit lost the lineup suite: %s" % JSON.stringify(store))
	assert_true(store.size() <= 6,
		"a clip-store edit expanded to %d suites; the store must stay on the lineup "
		% store.size() + "peel so tier 1 fits five minutes")
	assert_false(store.has("tests/test_league_season.gd"),
		"a clip-store edit rode the season engine: %s" % JSON.stringify(store))
	assert_false(store.has("tests/test_clip_wait.gd"),
		"a clip-store edit rode the clip-wait harness: %s" % JSON.stringify(store))


func test_goal_clip_writer_stays_off_the_league_catch_all() -> void:
	var suites := _lines(_selection("scripts/sim/league/league_highlights.gd"))
	assert_true(suites.has("tests/test_goal_highlights.gd"),
		"a goal-clip writer edit lost the highlights suite: %s" % JSON.stringify(suites))
	assert_true(suites.has("tests/test_match_laws.gd"),
		"a goal-clip writer edit lost the engine's goal-card suite: %s"
		% JSON.stringify(suites))
	assert_true(suites.size() <= 6,
		"a goal-clip writer edit expanded to %d suites; the writer must stay on "
		% suites.size() + "highlights_write so tier 1 fits five minutes")
	assert_false(suites.has("tests/test_league_season.gd"),
		"a goal-clip writer edit rode the season engine: %s" % JSON.stringify(suites))


func test_the_roundup_formatter_stays_off_the_league_catch_all() -> void:
	var suites := _lines(_selection("scripts/ui/league_roundup.gd"))
	assert_true(suites.has("tests/test_ui_result_lines.gd"),
		"a roundup edit lost the result-line suite: %s" % JSON.stringify(suites))
	assert_true(suites.has("tests/test_league_sheets.gd"),
		"a roundup edit lost the sheet suite: %s" % JSON.stringify(suites))
	assert_true(suites.size() <= 6,
		"a roundup edit expanded to %d suites; the formatter must stay on "
		% suites.size() + "roundup_lines so tier 1 fits five minutes")
	assert_false(suites.has("tests/test_league_europe.gd"),
		"a roundup edit rode the league group: %s" % JSON.stringify(suites))


func test_the_player_log_stays_off_the_encyclopedia_group() -> void:
	var suites := _lines(_selection("scripts/ui/wiki_player_log.gd"))
	assert_true(suites.has("tests/test_wiki_season.gd"),
		"a player-log edit lost the page suite: %s" % JSON.stringify(suites))
	assert_true(suites.has("tests/test_wiki_model.gd"),
		"a player-log edit lost the page-data suite: %s" % JSON.stringify(suites))
	assert_true(suites.has("tests/test_attributes.gd"),
		"a player-log edit lost the attribute-sheet suite: %s" % JSON.stringify(suites))
	assert_true(suites.size() <= 6,
		"a player-log edit expanded to %d suites; the log must stay on the player "
		% suites.size() + "page suites so tier 1 fits five minutes")
	assert_false(suites.has("tests/test_wiki_screen.gd"),
		"a player-log edit rode the full encyclopedia group: %s" % JSON.stringify(suites))
	assert_false(suites.has("tests/test_hud_chrome.gd"),
		"a player-log edit rode the chrome group: %s" % JSON.stringify(suites))


func test_the_league_settle_edit_stays_on_the_settle_suites() -> void:
	var settle := _lines(_selection("scripts/sim/league/league_settle.gd"))
	assert_true(settle.has("tests/test_league_rules.gd"),
		"a settle edit lost the rules suite: %s" % JSON.stringify(settle))
	assert_true(settle.has("tests/test_league_season.gd"),
		"a settle edit lost the season suite: %s" % JSON.stringify(settle))
	assert_true(settle.has("tests/test_cup_season.gd"),
		"a settle edit lost the settle-harness suite: %s" % JSON.stringify(settle))
	assert_true(settle.has("tests/test_goal_highlights.gd"),
		"a settle edit lost the clip suite: %s" % JSON.stringify(settle))
	assert_true(settle.size() <= 5,
		"a settle edit expanded to %d suites; settle wiring must stay on the lean "
		% settle.size() + "settle group so tier 1 fits five minutes")
	assert_false(settle.has("tests/test_market_prize.gd"),
		"a settle edit rode the prize group: %s" % JSON.stringify(settle))
	assert_false(settle.has("tests/test_ui_result_lines.gd"),
		"a settle edit rode the floor reads: %s" % JSON.stringify(settle))
	var sim := _lines(_selection("scripts/sim/league/league_season_sim.gd"))
	assert_true(sim.has("tests/test_lineup_constraints.gd"),
		"a season-sim LineupSelection edit lost the lineup suite: %s" % JSON.stringify(sim))
	assert_true(sim.has("tests/test_match_floor.gd"),
		"a season-sim LineupSelection edit lost the floor harness: %s" % JSON.stringify(sim))
	assert_true(sim.size() <= 6,
		"a season-sim edit expanded to %d suites; the sim must stay on the lineup "
		% sim.size() + "peel so tier 1 fits five minutes")
	assert_false(sim.has("tests/test_cup_season.gd"),
		"a season-sim edit rode the cup season harness: %s" % JSON.stringify(sim))


func test_the_overwrite_question_stays_on_the_surface_suite() -> void:
	var suites := _lines(_selection("scripts/ui/league_overwrite.gd"))
	assert_eq(suites, ["tests/test_league_surface.gd"],
		"the save-name question rode the league catch-all: %s" % JSON.stringify(suites))


func test_a_save_column_edit_stays_on_the_save_suites() -> void:
	var suites := _lines(_selection("scripts/data/league_save_migrate.gd"))
	assert_true(suites.has("tests/test_league_save.gd"),
		"a migration edit lost the save suite: %s" % JSON.stringify(suites))
	assert_true(suites.size() <= 3,
		"a migration edit expanded to %d suites; a column bump must stay on the "
		% suites.size() + "save suites so tier 1 fits five minutes")
	assert_false(suites.has("tests/test_ui_result_lines.gd"),
		"a migration edit rode the floor reads: %s" % JSON.stringify(suites))


func test_a_report_row_edit_stays_on_the_report_readers() -> void:
	var suites := _lines(_selection("scripts/data/league_report.gd"))
	assert_true(suites.has("tests/test_league_europe.gd"),
		"a report-row edit lost the Europe suite: %s" % JSON.stringify(suites))
	assert_true(suites.size() <= 8,
		"a report-row edit expanded to %d suites; report rows must stay on the "
		% suites.size() + "reader suites so tier 1 fits five minutes")
	assert_false(suites.has("tests/test_ui_pre_match.gd"),
		"a report-row edit rode the floor reads: %s" % JSON.stringify(suites))


func test_the_season_ledger_stays_off_the_league_catch_all() -> void:
	var suites := _lines(_selection("scripts/data/league_ledger.gd"))
	assert_true(suites.has("tests/test_wiki_season.gd"),
		"a ledger edit lost the player log suite: %s" % JSON.stringify(suites))
	assert_true(suites.has("tests/test_position_race.gd"),
		"a ledger edit lost the position race suite: %s" % JSON.stringify(suites))
	assert_true(suites.has("tests/test_league_season.gd"),
		"a ledger edit lost the season suite: %s" % JSON.stringify(suites))
	assert_true(suites.size() <= 8,
		"a ledger edit expanded to %d suites; the ledger reads must stay on "
		% suites.size() + "season_ledger so tier 1 fits five minutes")
	assert_false(suites.has("tests/test_league_cups.gd"),
		"a ledger edit rode the cup group: %s" % JSON.stringify(suites))


func test_hub_plan_controls_stay_off_the_league_catch_all() -> void:
	var suites := _lines(_selection("scripts/ui/league_body.gd"))
	assert_true(suites.has("tests/test_ui_plan_rows.gd"),
		"a hub body edit lost the plan-row suite: %s" % JSON.stringify(suites))
	assert_true(suites.size() <= 15,
		"a hub body edit expanded to %d suites; plan Controls must stay on league_ui "
		% suites.size() + "so tier 1 fits the budget")


func test_the_body_parts_ride_the_body_domain() -> void:
	for path in ["scripts/ui/league_door_pool.gd", "scripts/ui/league_scroll_cue.gd"]:
		var suites := _lines(_selection(path))
		assert_true(suites.has("tests/test_ui_body_board.gd"),
			"%s lost the body-board suite: %s" % [path, JSON.stringify(suites)])
		assert_true(suites.has("tests/test_league_sheets.gd"),
			"%s lost the hub sheet suite: %s" % [path, JSON.stringify(suites)])
		assert_true(suites.size() <= 15,
			"%s expanded to %d suites; the body parts must stay on hub_filter "
			% [path, suites.size()] + "so tier 1 fits the budget")


func test_the_plan_strip_stays_on_its_own_thin_domain() -> void:
	var suites := _lines(_selection("scripts/ui/plan_row_strip.gd"))
	assert_true(suites.has("tests/test_ui_plan_rows.gd"),
		"a plan-strip edit lost the plan-row suite: %s" % JSON.stringify(suites))
	assert_true(suites.has("tests/test_ui_body_board.gd"),
		"a plan-strip edit lost the body-board suite: %s" % JSON.stringify(suites))
	assert_true(suites.has("tests/test_league_sheets.gd"),
		"a plan-strip edit lost the hub sheet suite: %s" % JSON.stringify(suites))
	assert_true(suites.size() <= 12,
		"a plan-strip edit expanded to %d suites; the strip must stay on plan_strip "
		% suites.size() + "so tier 1 fits five minutes")


func test_stats_controls_stay_off_the_league_catch_all() -> void:
	var suites := _lines(_selection("scripts/ui/stats_board.gd"))
	assert_true(suites.has("tests/test_ui_stats_board.gd"),
		"a stats board edit lost its own suite: %s" % JSON.stringify(suites))
	assert_true(suites.size() <= 6,
		"a stats board edit expanded to %d suites; the stats Controls must stay on stats_ui "
		% suites.size() + "so tier 1 fits five minutes")


func test_calendar_controls_stay_off_the_league_catch_all() -> void:
	var suites := _lines(_selection("scripts/ui/league_calendar_board.gd"))
	assert_true(suites.has("tests/test_ui_calendar_board.gd"),
		"a calendar board edit lost its own suite: %s" % JSON.stringify(suites))
	assert_true(suites.size() <= 7,
		"a calendar board edit expanded to %d suites; the calendar Controls must stay on "
		% suites.size() + "calendar_ui so tier 1 fits five minutes")


func test_system_controls_stay_off_the_league_catch_all() -> void:
	var board := _lines(_selection("scripts/ui/system_board.gd"))
	assert_true(board.has("tests/test_ui_system_board.gd"),
		"a system board edit lost its own suite: %s" % JSON.stringify(board))
	var sheet := _lines(_selection("scripts/ui/league_system.gd"))
	assert_true(sheet.has("tests/test_ui_system_board.gd"),
		"a system sheet edit lost the board suite: %s" % JSON.stringify(sheet))
	assert_true(sheet.has("tests/test_league_system.gd"),
		"a system sheet edit lost the system suite: %s" % JSON.stringify(sheet))
	assert_true(sheet.size() <= 8,
		"a system sheet edit expanded to %d suites; the system Controls must stay on "
		% sheet.size() + "system_ui so tier 1 fits five minutes")
	assert_false(sheet.has("tests/test_league_season.gd"),
		"a system sheet edit rode the season engine: %s" % JSON.stringify(sheet))


func test_interest_controls_stay_off_the_league_catch_all() -> void:
	var board := _lines(_selection("scripts/ui/interest_board.gd"))
	assert_true(board.has("tests/test_ui_interest_board.gd"),
		"an interest board edit lost its own suite: %s" % JSON.stringify(board))
	var sheet := _lines(_selection("scripts/ui/league_interest_sheet.gd"))
	assert_true(sheet.has("tests/test_ui_interest_board.gd"),
		"a shortlist sheet edit lost the board suite: %s" % JSON.stringify(sheet))
	assert_true(sheet.has("tests/test_league_surface.gd"),
		"a shortlist sheet edit lost the search suite: %s" % JSON.stringify(sheet))
	assert_true(sheet.size() <= 12,
		"a shortlist sheet edit expanded to %d suites; the interest Controls must stay on "
		% sheet.size() + "interest_ui so tier 1 fits five minutes")
	assert_false(sheet.has("tests/test_league_season.gd"),
		"a shortlist sheet edit rode the season engine: %s" % JSON.stringify(sheet))


func test_the_busy_door_stays_off_the_league_catch_all() -> void:
	var suites := _lines(_selection("scripts/ui/league_busy.gd"))
	assert_true(suites.has("tests/test_league_busy.gd"),
		"a busy-door edit lost its suite: %s" % JSON.stringify(suites))
	assert_true(suites.has("tests/test_league_surface.gd"),
		"a busy-door edit lost the door suite: %s" % JSON.stringify(suites))
	assert_true(suites.size() <= 4,
		"a busy-door edit expanded to %d suites; the gate must stay off the league "
		% suites.size() + "domain so tier 1 fits five minutes")
	assert_false(suites.has("tests/test_league_season.gd"),
		"a busy-door edit rode the season engine: %s" % JSON.stringify(suites))


func test_host_doors_stay_off_the_engine_and_season_groups() -> void:
	var banners := _lines(_selection("scripts/ui/hud_banners_band.gd"))
	assert_true(banners.has("tests/test_hud_chrome.gd"),
		"a banner edit lost the chrome suite: %s" % JSON.stringify(banners))
	assert_false(banners.has("tests/test_match_laws.gd"),
		"a banner edit rode the match engine: %s" % JSON.stringify(banners))
	assert_true(banners.size() <= 12,
		"a banner edit expanded to %d suites; the bands must stay on hud_chrome "
		% banners.size() + "so tier 1 fits five minutes")
	var top := _lines(_selection("scripts/ui/hud_top_band.gd"))
	assert_false(top.has("tests/test_match_laws.gd"),
		"a top-band edit rode the match engine: %s" % JSON.stringify(top))
	var wiki := _lines(_selection("scripts/ui/wiki_host.gd"))
	assert_true(wiki.has("tests/test_wiki_screen.gd"),
		"an encyclopedia door edit lost the screen suite: %s" % JSON.stringify(wiki))
	assert_true(wiki.has("tests/test_wiki_entry.gd"),
		"an encyclopedia door edit lost the entry suite: %s" % JSON.stringify(wiki))
	assert_true(wiki.size() <= 6,
		"an encyclopedia door edit expanded to %d suites; the host must stay off "
		% wiki.size() + "the full encyclopedia group so tier 1 fits five minutes")
	var pre := _lines(_selection("scripts/ui/pre_match_host.gd"))
	assert_true(pre.has("tests/test_pre_match.gd"),
		"a briefing door edit lost its suite: %s" % JSON.stringify(pre))
	assert_false(pre.has("tests/test_league_season.gd"),
		"a briefing door edit rode the season engine: %s" % JSON.stringify(pre))
	assert_true(pre.size() <= 2,
		"a briefing door edit expanded to %d suites; the host must stay off the "
		% pre.size() + "season engine so tier 1 fits five minutes")


func test_column_fit_stays_off_the_league_catch_all() -> void:
	var suites := _lines(_selection("scripts/ui/league_columns.gd"))
	assert_true(suites.has("tests/test_league_sheets.gd"),
		"a column edit lost the sheets suite: %s" % JSON.stringify(suites))
	assert_true(suites.has("tests/test_ui_table_board.gd"),
		"a column edit lost the table board suite: %s" % JSON.stringify(suites))
	assert_true(suites.size() <= 8,
		"a column edit expanded to %d suites; column geometry must stay on table_ui "
		% suites.size() + "so tier 1 fits five minutes")
	assert_false(suites.has("tests/test_league_season.gd"),
		"a column edit rode the season engine: %s" % JSON.stringify(suites))


func test_fixture_name_bands_stay_on_the_list_surfaces() -> void:
	var rows := _lines(_selection("scripts/ui/league_plan_rows.gd"))
	assert_true(rows.has("tests/test_ui_plan_rows.gd"),
		"a band-placement edit lost the plan-row suite: %s" % JSON.stringify(rows))
	assert_true(rows.has("tests/test_league_sheets.gd"),
		"a band-placement edit lost the sheet suite: %s" % JSON.stringify(rows))
	assert_true(rows.size() <= 15,
		"a band-placement edit expanded to %d suites; the Results name bands must stay on "
		% rows.size() + "the fixture-list surfaces so tier 1 fits the budget")
	assert_false(rows.has("tests/test_league_season.gd"),
		"a band-placement edit rode the season engine: %s" % JSON.stringify(rows))
	var events := _lines(_selection("scripts/ui/result_event_list.gd"))
	assert_true(events.has("tests/test_ui_result_lines.gd"),
		"a result-line edit lost its own suite: %s" % JSON.stringify(events))
	assert_true(events.has("tests/test_ui_calendar_board.gd"),
		"a result-line edit lost the calendar suite: %s" % JSON.stringify(events))
	assert_true(events.size() <= 15,
		"a result-line edit expanded to %d suites; the shared bands must stay on "
		% events.size() + "the fixture-list surfaces so tier 1 fits the budget")
	assert_false(events.has("tests/test_market_ui.gd"),
		"a result-line edit rode the market UI group: %s" % JSON.stringify(events))


const BRANCH_HEADER_PATHS: Array[String] = [
	"res://scripts/sim/match_engine/match_engine_play.gd",
	"res://scripts/sim/league/strongest_xi.gd",
	"res://scripts/sim/match_engine/match_engine_clock.gd",
	"res://scripts/sim/match_engine/match_engine_snapshot.gd",

	"res://scripts/sim/goal/goal_clip_build.gd",
	"res://scripts/sim/goal/goal_highlight.gd",
	"res://scripts/sim/goal/goal_intent.gd",
	"res://scripts/sim/match_engine/match_engine_duels.gd",
	"res://scripts/ui/sheet_pointer.gd",
	"res://scripts/ui/app_shell_input.gd",
	"res://scripts/ui/team_select.gd",
]


func test_branch_headers_are_not_followed_by_a_blank_line() -> void:
	for path in BRANCH_HEADER_PATHS:
		var text: String = FileAccess.get_file_as_string(path)
		assert_false(text.is_empty(), "%s did not load" % path)
		var lines: PackedStringArray = text.split("\n")
		for i in range(lines.size()):
			var line: String = lines[i]
			if not _is_branch_header(line):
				continue
			assert_true(
				i + 1 < lines.size() and not str(lines[i + 1]).strip_edges().is_empty(),
				"%s:%d leaves a blank line under a branch header (coverage inject breaks)" % [path, i + 1]
			)


func _is_branch_header(line: String) -> bool:
	var t: String = line.strip_edges()
	if not t.ends_with(":"):
		return false
	return (
		t.begins_with("if ")
		or t.begins_with("elif ")
		or t == "else:"
		or t.begins_with("match ")
		or t.begins_with("for ")
		or t.begins_with("while ")
	)


func test_a_chrome_density_edit_reaches_the_scale_and_paint_suite() -> void:
	var suites := _lines(_selection("scripts/ui/chrome_density.gd"))
	assert_true(suites.has("tests/test_ui_state.gd"),
		"a chrome-density edit lost the scale and paint suite: %s" % JSON.stringify(suites))


func test_an_encyclopedia_edit_reaches_the_scale_and_paint_suite() -> void:
	var suites := _lines(_selection("scripts/ui/wiki_host.gd"))
	assert_true(suites.has("tests/test_ui_state.gd"),
		"an encyclopedia edit lost the scale and paint suite: %s" % JSON.stringify(suites))
