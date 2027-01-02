extends GdToolsTest


var fx := FastDetailFixture.new()


func before_all() -> void:
	fx.setup_world()
	assert_true(fx.ok, "world cups fixture setup failed")


func after_all() -> void:
	fx.teardown()


func _world(name: String):
	var season = fx.true_world(name)
	assert_not_null(season, "world cups save could not be restored")
	return season


func _count(sql: String, args: Array = []) -> int:
	return int(PLDatabase.row(sql, args).get("n", 0))


func _fast_day(season, fixtures: Array) -> void:
	fx.settle_fast_day(season, fixtures)


func test_world_save_activates_every_cup_and_continental() -> void:
	var season = _world("world_activation")
	var save: Variant = season.save
	assert_true(save.is_world(), "world save not recognised")
	var cups := int(_count("SELECT COUNT(*) AS n FROM competition WHERE json_extract(rules, '$.kind') IN ('cup', 'supercup');"))
	assert_eq(cups, 46, "shipped cups count changed")
	var active: Dictionary = fx.activation_ids(save)
	assert_eq((active["cups"] as Array).size(), cups, "world save did not activate every cup")
	assert_eq((active["league_cups"] as Array).size(), cups, "world save did not activate every cup")
	assert_eq(active["uefa"], ["UCL", "UEL", "UECL"], "world save did not activate UEFA")
	assert_eq(active["conmebol"], ["LIB", "SUD", "REC"], "world save did not activate CONMEBOL")
	assert_eq(active["afc"], ["ACLE", "ACL2"], "world save did not activate AFC")
	assert_true(active["cups"].has("FAC"), "England cup inactive")
	assert_true(active["cups"].has("DFBP"), "fast Germany cup inactive")
	assert_true((active["cups"] as Array).has("CDB"), "South America cup inactive")
	assert_eq(save.actives.size(), 64, "world save actives should stay league-only")


func test_world_save_derives_cup_and_continental_detail() -> void:
	var season = _world("world_detail")
	var save: Variant = season.save
	for cid in ["FAC", "EFLC", "CS"]:
		assert_eq(save.detail_of(cid), "full", "%s should run Full" % cid)
		assert_eq(fx.cup_detail(save, cid), "full", "%s cup detail mismatch" % cid)
	for cid in ["DFBP", "DFLS", "CDR", "CI"]:
		assert_eq(save.detail_of(cid), "fast", "%s should run Fast" % cid)
		assert_eq(fx.cup_detail(save, cid), "fast", "%s cup detail mismatch" % cid)
		assert_false(save.is_full(cid), "%s should not look Full" % cid)
	for cid in ["UCL", "UEL", "UECL"]:
		assert_eq(save.detail_of(cid), "full", "%s should run Full" % cid)
		assert_eq(fx.continental_detail(save, cid), "full", "%s detail mismatch" % cid)
	for cid in ["LIB", "SUD", "REC", "ACLE", "ACL2"]:
		assert_eq(save.detail_of(cid), "fast", "%s should run Fast" % cid)
		assert_eq(fx.continental_detail(save, cid), "fast", "%s detail mismatch" % cid)
	assert_eq(save.detail_of("PL"), "full", "Full league detail changed")
	assert_eq(save.detail_of("BSA"), "fast", "Fast league detail changed")
	assert_eq(save.detail_of("UNKNOWN-COMPETITION"), "full", "unknown detail fallback changed")


func test_world_save_cup_toggles_move_detail_to_fast_without_switching_off() -> void:
	var season = _world("world_detail_toggles")
	var save: Variant = season.save
	save.put_meta("cups", "off")
	save.reload()
	for cid in ["FAC", "EFLC", "CS"]:
		assert_eq(save.detail_of(cid), "fast", "%s should drop to Fast with cups off" % cid)
	assert_eq(save.detail_of("UCL"), "full", "UEFA detail changed with cups off")
	var active: Dictionary = fx.activation_ids(save)
	assert_eq((active["cups"] as Array).size(), 46, "cups off must still activate cups")
	save.put_meta("cups", "on")
	save.put_meta("uefa", "off")
	save.reload()
	assert_eq(save.detail_of("FAC"), "full", "England cup should return Full")
	assert_eq(save.detail_of("UCL"), "fast", "UEFA should drop to Fast with uefa off")
	assert_eq((fx.activation_ids(save)["uefa"] as Array).size(), 3, "uefa off must still activate UEFA")


func test_migrated_legacy_save_keeps_the_old_scope() -> void:
	var season = _world("legacy_scope")
	var save: Variant = season.save
	save.put_meta(CompetitionDetail.DETAIL_MODEL, "legacy")
	save.reload()
	assert_false(save.is_world(), "legacy save was read as a world save")
	var active: Dictionary = fx.activation_ids(save)
	var cups: Array = active["cups"]
	cups.sort()
	assert_eq(cups, ["CS", "EFLC", "FAC"], "legacy save should keep England cups only")
	for cid in ["FAC", "DFBP", "UCL", "LIB", "ACLE"]:
		assert_eq(save.detail_of(cid), "full", "legacy %s should stay Full" % cid)
	assert_eq(active["uefa"], ["UCL", "UEL", "UECL"], "legacy UEFA scope changed")
	assert_eq(active["conmebol"], [], "legacy CONMEBOL scope changed")
	assert_eq(active["afc"], [], "legacy AFC scope changed")


func test_fast_cup_tie_settles_and_completes_through_fast_day() -> void:
	var season = _world("fast_cup")
	var save: Variant = season.save
	assert_eq(save.detail_of("DFLS"), "fast", "German supercup should run Fast")
	var fixtures: Array = PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = 'DFLS' AND status <> 'played' ORDER BY kickoff, id;")
	assert_gt(fixtures.size(), 0, "German supercup fixture missing")
	var fixture_id := str((fixtures[0] as Dictionary)["id"])
	var home := str((fixtures[0] as Dictionary)["home_club_id"])
	var away := str((fixtures[0] as Dictionary)["away_club_id"])
	var events_before := _count("SELECT COUNT(*) AS n FROM match_event;")
	var form_before := _count("SELECT COUNT(*) AS n FROM player_form;")
	var condition_before := _count("SELECT COUNT(*) AS n FROM player_condition;")
	var news_before := _count("SELECT COUNT(*) AS n FROM news_article;")
	var ledger_before := _count(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'prize' AND club_id IN (?, ?);", [home, away])
	_fast_day(season, fixtures)
	var row: Dictionary = PLDatabase.row(
		"SELECT status, summary_only, home_goals, away_goals FROM league_fixture WHERE id = ?;", [fixture_id])
	assert_eq(str(row.get("status", "")), "played", "fast cup tie did not settle")
	assert_eq(int(row.get("summary_only", 0)), 1, "fast cup tie was not summarized")
	var tie: Dictionary = PLDatabase.row(
		"SELECT winner_club_id FROM cup_tie WHERE competition_id = 'DFLS';")
	assert_true([home, away].has(str(tie.get("winner_club_id", ""))), "fast cup tie winner not recorded")
	var round_row: Dictionary = PLDatabase.row(
		"SELECT status FROM cup_round WHERE competition_id = 'DFLS';")
	assert_eq(str(round_row.get("status", "")), "complete", "fast cup round did not complete")
	assert_eq(_count("SELECT COUNT(*) AS n FROM match_event;"), events_before, "fast cup wrote match events")
	assert_eq(_count("SELECT COUNT(*) AS n FROM player_form;"), form_before, "fast cup wrote player form")
	assert_eq(_count("SELECT COUNT(*) AS n FROM player_condition;"), condition_before, "fast cup wrote condition")
	assert_eq(_count("SELECT COUNT(*) AS n FROM news_article;"), news_before, "fast cup wrote news")
	assert_eq(_count(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'prize' AND club_id IN (?, ?);", [home, away]),
		ledger_before, "fast-only clubs received prize ledger rows")


func test_fast_continental_stage_completes_and_pumps_next_round() -> void:
	var season = _world("fast_continental")
	var save: Variant = season.save
	assert_eq(save.detail_of("ACLE"), "fast", "AFC Champions League should run Fast")
	var first: Dictionary = PLDatabase.row(
		"SELECT stage FROM league_fixture WHERE competition_id = 'ACLE' AND status <> 'played' ORDER BY kickoff, id LIMIT 1;")
	var stage := str(first.get("stage", ""))
	assert_true(stage != "", "AFC Champions League has no pending fixture")
	var fixtures: Array = PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = 'ACLE' AND stage = ? AND status <> 'played' ORDER BY kickoff, id;",
		[stage])
	var next_before := _count("SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'ACLE' AND stage <> ?;", [stage])
	var fixture_ids: Array = []
	var events_before := _count("SELECT COUNT(*) AS n FROM match_event;")
	var form_before := _count("SELECT COUNT(*) AS n FROM player_form;")
	var condition_before := _count("SELECT COUNT(*) AS n FROM player_condition;")
	var news_before := _count("SELECT COUNT(*) AS n FROM news_article;")
	for raw in fixtures:
		fixture_ids.append(str((raw as Dictionary)["id"]))
	_fast_day(season, fixtures)
	for fid in fixture_ids:
		var row: Dictionary = PLDatabase.row("SELECT status, summary_only FROM league_fixture WHERE id = ?;", [fid])
		assert_eq(str(row.get("status", "")), "played", "fast AFC fixture did not settle")
		assert_eq(int(row.get("summary_only", 0)), 1, "fast AFC fixture was not summarized")
	assert_true(LeagueAfc.stage_complete("ACLE", stage), "fast AFC stage did not complete")
	assert_gt(_count("SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'ACLE' AND stage <> ?;", [stage]),
		next_before, "fast AFC completion did not pump the next stage")
	assert_eq(_count("SELECT COUNT(*) AS n FROM match_event;"), events_before, "fast AFC wrote match events")
	assert_eq(_count("SELECT COUNT(*) AS n FROM player_form;"), form_before, "fast AFC wrote player form")
	assert_eq(_count("SELECT COUNT(*) AS n FROM player_condition;"), condition_before, "fast AFC wrote condition")
	assert_eq(_count("SELECT COUNT(*) AS n FROM news_article;"), news_before, "fast AFC wrote news")


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		var raw_id := str((item as Dictionary).get("id", ""))
		if not out.has(raw_id):
			out.append(raw_id)
	return out


func _detail_ctx(save: Variant) -> Dictionary:
	return fx.setup_ctx(save, {"England": "CH"})


func test_world_save_satisfies_the_setup_detail_constraints() -> void:
	var season = _world("world_setup_constraints")
	var save: Variant = season.save
	var ctx := _detail_ctx(save)
	assert_eq(_ids(LeagueSetupConstraints.scan("league_setup", ctx)), [],
		"a world save raised the setup detail constraints")
	assert_eq(ctx["cup_details"].size(), 46, "world save did not carry every cup detail")
	assert_eq(ctx["continental_details"].size(), 8, "world save did not carry every continental detail")
	var fast_cup := ctx.duplicate(true)
	fast_cup["cup_details"]["FAC"] = CompetitionDetail.DETAIL_FAST
	assert_eq(_ids(LeagueSetupConstraints.scan("league_setup", fast_cup)), ["C-SETUP-03"],
		"cup detail drift was not caught")
	var fast_continental := ctx.duplicate(true)
	fast_continental["continental_details"]["UCL"] = CompetitionDetail.DETAIL_FAST
	assert_eq(_ids(LeagueSetupConstraints.scan("league_setup", fast_continental)),
		["C-SETUP-05"], "continental detail drift was not caught")
	var missing_cup := ctx.duplicate(true)
	(missing_cup["cup_details"] as Dictionary).erase("DFBP")
	assert_eq(_ids(LeagueSetupConstraints.scan("league_setup", missing_cup)), ["C-SETUP-03"],
		"a missing active cup was not caught")
	var missing_continental := ctx.duplicate(true)
	(missing_continental["continental_details"] as Dictionary).erase("LIB")
	assert_eq(_ids(LeagueSetupConstraints.scan("league_setup", missing_continental)),
		["C-SETUP-05"], "a missing active continental competition was not caught")


func test_legacy_save_satisfies_the_setup_detail_constraints() -> void:
	var season = _world("legacy_setup_constraints")
	var save: Variant = season.save
	save.put_meta(CompetitionDetail.DETAIL_MODEL, "legacy")
	save.reload()
	var ctx := _detail_ctx(save)
	ctx["legacy"] = true
	assert_eq(_ids(LeagueSetupConstraints.scan("league_setup", ctx)), [],
		"a legacy save raised the setup detail constraints")
	var broken := ctx.duplicate(true)
	broken["cup_details"]["FAC"] = CompetitionDetail.DETAIL_FAST
	assert_eq(_ids(LeagueSetupConstraints.scan("league_setup", broken)), ["C-SETUP-03"],
		"a legacy save cup outside Full detail was not caught")
	var broken_continental := ctx.duplicate(true)
	broken_continental["continental_details"]["UCL"] = CompetitionDetail.DETAIL_FAST
	assert_eq(_ids(LeagueSetupConstraints.scan("league_setup", broken_continental)),
		["C-SETUP-05"], "a legacy save continental outside Full detail was not caught")


func test_full_club_in_fast_cup_still_receives_prize() -> void:
	var season = _world("fast_cup_full_club")
	var save: Variant = season.save
	save.put_meta("cups", "off")
	save.reload()
	assert_eq(save.detail_of("CS"), "fast", "Community Shield should run Fast with cups off")
	var fixtures: Array = PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = 'CS' AND status <> 'played' ORDER BY kickoff, id;")
	assert_eq(fixtures.size(), 1, "Community Shield fixture missing")
	var home := str((fixtures[0] as Dictionary)["home_club_id"])
	var away := str((fixtures[0] as Dictionary)["away_club_id"])
	var finance := _count(
		"SELECT COUNT(*) AS n FROM club_finance WHERE club_id IN (?, ?);", [home, away])
	assert_eq(finance, 2, "Full clubs should keep club_finance rows")
	var ledger_before := _count(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'prize' AND club_id IN (?, ?);", [home, away])
	_fast_day(season, fixtures)
	assert_gt(_count(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'prize' AND club_id IN (?, ?);", [home, away]),
		ledger_before, "Full clubs did not receive prize in a Fast cup")
