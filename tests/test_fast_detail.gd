extends GdToolsTest


var fx = null


func before_all() -> void:
	fx = FastDetailFixture.new()
	fx.setup()
	assert_true(bool(fx.ok), "the fast-detail fixture base was not created")


func after_all() -> void:
	if fx != null:
		fx.teardown()
		fx = null


func test_the_schema_version_is_31_and_new_saves_default_full() -> void:
	var season = fx.restore("schema_defaults")
	assert_not_null(season, "the schema save did not restore")
	var info: Dictionary = fx.schema_info(season)
	assert_eq(str(info["db_version"]), "31", "the save did not stamp schema 31")
	assert_eq(str(info["detail_pl"]), "full", "a selected league is not full")
	assert_eq(str(info["detail_ch"]), "fast", "the marked league is not fast")
	assert_eq(str(info["pending_pl"]), "", "a new save queued a switch")
	assert_eq(str(info["detail_default"]), "'full'", "detail does not default full")
	assert_eq(str(info["pending_default"]), "''", "pending_detail does not default empty")


func test_the_save_api_splits_full_and_fast_leagues() -> void:
	var season = fx.restore("api_split")
	assert_not_null(season, "the split save did not restore")
	var info: Dictionary = fx.schema_info(season)
	assert_eq(info["full_ids"], ["PL"], "full_competition_ids kept the fast tier")
	assert_eq(info["fast_ids"], ["CH"], "fast_competition_ids missed the fast tier")
	assert_true(bool(info["is_full_pl"]) and bool(info["is_fast_ch"]),
		"is_full / is_fast disagreed with detail_of")
	assert_true((info["all_ids"] as Array).has("CH"),
		"competition_ids dropped a simulated fast league")
	assert_eq(fx.set_pending(season, "PL", "fast"), "fast",
		"the pending switch was not read")
	assert_eq(fx.set_pending(season, "PL", "bogus"), "",
		"an invalid pending value was not cleared")


func test_a_v28_save_migrates_to_v31_with_full_defaults() -> void:
	var season = fx.restore("migrate_v28")
	assert_not_null(season, "the migration save did not restore")
	var reopened = fx.migrate_v28(season)
	assert_not_null(reopened, "a v28 save did not migrate")
	var info: Dictionary = fx.schema_info(reopened)
	assert_eq(str(info["db_version"]), "31", "the migration did not stamp schema 31")
	assert_true((info["columns"] as Dictionary).has("detail"),
		"the migration did not add detail")
	assert_true((info["columns"] as Dictionary).has("pending_detail"),
		"the migration did not add pending_detail")
	assert_eq(str(info["detail_pl"]), "full", "migrated rows did not default to full")
	assert_eq(str(info["detail_ch"]), "full", "a migrated fast row did not default to full")
	assert_eq(str(info["pending_pl"]), "", "migrated rows did not default pending empty")
	assert_false(reopened.save.is_world(), "a migrated v28 save was read as a world save")
	assert_eq(str(reopened.save.meta.get(CompetitionDetail.DETAIL_MODEL, "")), "legacy",
		"the migration did not mark the save as legacy detail")


func test_a_fast_matchday_settles_summary_only_without_events_or_form() -> void:
	var season = fx.restore("fast_day")
	assert_not_null(season, "the fast day save did not restore")
	fx.mark_fast(season, ["PL"])
	var date: String = fx.next_date(season, "CH", str(season.save.current_date()))
	assert_ne(date, "", "the save carries no pending Championship fixture")
	var result: Dictionary = fx.play_day(season, date)
	assert_false(bool(result.get("complete", true)), "a fast matchday completed the season")
	var rows: Array = fx.fixtures_on(season, "CH", date)
	assert_true(not rows.is_empty(), "no Championship fixture fell on %s" % date)
	for raw in rows:
		var row: Dictionary = raw
		var fid := str(row["id"])
		assert_eq(str(row["status"]), "played", "%s was not settled" % fid)
		assert_eq(int(row["summary_only"]), 1, "%s was not marked summary-only" % fid)
		var eff: Dictionary = fx.effects(fid)
		assert_eq(int(eff["events"]), 0, "%s wrote match events" % fid)
		assert_eq(int(eff["highlights"]), 0, "%s wrote goal highlights" % fid)
		assert_eq(int(eff["forms"]), 0, "%s wrote player form" % fid)
	assert_eq(fx.condition_count(), 0, "the fast batch wrote player condition")


func test_a_fast_summary_report_carries_the_fast_sim_caption() -> void:
	var season = fx.restore("fast_report")
	assert_not_null(season, "the fast report save did not restore")
	var date: String = fx.next_date(season, "CH", str(season.save.current_date()))
	assert_ne(date, "", "the save carries no pending Championship fixture")
	var rows: Array = fx.fixtures_on(season, "CH", date)
	assert_false(rows.is_empty(), "the Championship day holds no fixture")
	fx.play_day(season, date)
	var fid := str((rows[0] as Dictionary)["id"])
	var report: Dictionary = season.report(fid)
	assert_true(bool(report.get("summary_only", false)),
		"a fast report lost its summary-only flag")
	assert_eq(str(report.get("summary_caption", "")), "CHAMPIONSHIP · FAST SIM",
		"a fast report lost its FAST SIM caption")


func test_fast_league_tables_and_stats_accumulate_additively() -> void:
	var season = fx.restore("fast_accumulate")
	assert_not_null(season, "the accumulate save did not restore")
	fx.mark_fast(season, ["PL"])
	var first: String = fx.next_date(season, "CH", str(season.save.current_date()))
	assert_ne(first, "", "the save carries no pending Championship fixture")
	fx.play_day(season, first)
	var second: String = fx.next_date(season, "CH", fx.add_days(first, 1))
	assert_ne(second, "", "the save carries no second Championship matchday")
	fx.play_day(season, second)
	for cid in ["PL", "CH"]:
		assert_eq(fx.table_mismatches(str(cid)), [],
			"%s tables drifted from the played fixtures" % cid)
		assert_eq(fx.stat_mismatches(str(cid)), [],
			"%s stats drifted from the played fixtures" % cid)


func test_fast_results_are_deterministic_across_slice_budgets() -> void:
	var a = fx.restore("det_a")
	var b = fx.restore("det_b")
	assert_not_null(a, "the first deterministic save did not restore")
	assert_not_null(b, "the second deterministic save did not restore")
	fx.mark_fast(a, ["PL"])
	fx.mark_fast(b, ["PL"])
	var date: String = fx.next_date(a, "CH", str(a.save.current_date()))
	fx.play_day(a, date, -1)
	var dump_a: Dictionary = fx.dump(a)
	fx.play_day(b, date, 1)
	var dump_b: Dictionary = fx.dump(b)
	assert_eq(dump_a["fixtures"], dump_b["fixtures"],
		"fixture results changed across slice budgets")
	assert_eq(dump_a["tables"], dump_b["tables"], "tables changed across slice budgets")
	assert_eq(dump_a["stats"], dump_b["stats"], "player stats changed across slice budgets")


func test_a_watched_fast_fixture_runs_full_and_keeps_the_watch_flag() -> void:
	var season = fx.restore("override_watch")
	assert_not_null(season, "the watched override save did not restore")
	fx.mark_fast(season, ["PL"])
	var date: String = fx.next_date(season, "CH", str(season.save.current_date()))
	var rows: Array = fx.fixtures_on(season, "CH", date)
	assert_true(rows.size() >= 2, "the Championship day holds fewer than two fixtures")
	var held: Dictionary = rows[0]
	var fid := str(held["id"])
	assert_true(fx.set_watch(season, fid, true), "the save refused to watch the fixture")
	fx.set_date(season, date)
	fx.advance_to(season, fx.add_days(date, 1))
	var after: Dictionary = fx.fixture_row(season, fid)
	assert_eq(str(after.get("status", "")), "played", "the watched fast fixture stayed unplayed")
	assert_eq(int(after.get("summary_only", -1)), 0,
		"the watched fast fixture did not run full detail")
	assert_eq(int(after.get("watched", 0)), 1, "the run cleared the Watch flag")
	assert_gt(int((fx.effects(fid) as Dictionary)["forms"]), 0,
		"the full fast fixture wrote no player form")
	for raw in rows.slice(1):
		var other: Dictionary = fx.fixture_row(season, str((raw as Dictionary)["id"]))
		assert_eq(int(other.get("summary_only", -1)), 1,
			"a plain fast fixture ran full detail on a watched day")


func test_a_followed_fast_club_runs_full_even_without_watch() -> void:
	var season = fx.restore("override_follow")
	assert_not_null(season, "the followed override save did not restore")
	fx.mark_fast(season, ["PL"])
	var date: String = fx.next_date(season, "CH", str(season.save.current_date()))
	var rows: Array = fx.fixtures_on(season, "CH", date)
	assert_true(rows.size() >= 2, "the Championship day holds fewer than two fixtures")
	var held: Dictionary = rows[0]
	var fid := str(held["id"])
	var club := str(held["home_club_id"])
	assert_true(fx.set_interest(season, club, true), "the save refused to follow the club")
	assert_true(fx.clear_club_watch(season, club),
		"the save refused to turn off the club watch preference")
	assert_eq(fx.watch_flag(season, fid), 0, "the followed fixture kept a Watch flag")
	fx.play_day(season, date)
	var after: Dictionary = fx.fixture_row(season, fid)
	assert_eq(str(after.get("status", "")), "played",
		"the followed fast fixture was not played on %s" % date)
	assert_eq(int(after.get("summary_only", -1)), 0,
		"the followed fast fixture did not run full detail")
	assert_gt(int((fx.effects(fid) as Dictionary)["forms"]), 0,
		"the followed full fixture wrote no player form")
	for raw in rows.slice(1):
		var other: Dictionary = fx.fixture_row(season, str((raw as Dictionary)["id"]))
		assert_eq(int(other.get("summary_only", -1)), 1,
			"a plain fast fixture ran full detail beside a followed tie")


func test_the_fast_cache_reuses_reloads_invalidates_and_handles_guards() -> void:
	var season = fx.restore("cache_lifecycle")
	assert_not_null(season, "the cache save did not restore")
	var cache: Dictionary = fx.cache_lifecycle(season)
	assert_true(bool(cache["first"]), "a valid save did not acquire a Fast cache")
	assert_true(bool(cache["same"]), "the warm cache was rebuilt on the same signature")
	assert_false(bool(cache["before_loaded"]), "a fresh cache started loaded")
	assert_true(bool(cache["loaded"]), "the cache did not finish loading")
	assert_true(bool(cache["ready_again"]), "a loaded cache was rebuilt")
	assert_true(bool(cache["changed"]), "a roster generation change kept the stale cache")
	assert_true(bool(cache["fresh"]), "the cache could not reacquire after invalidation")
	assert_true(bool(cache["null"]), "acquire accepted a null save")
	var guards: Dictionary = fx.fast_guards(season)
	assert_true(bool(guards["null_begin"]), "begin accepted a null season")
	assert_true(bool(guards["empty_begin"]), "begin accepted an empty fixture list")
	assert_true(bool(guards["step_empty"]), "step refused an empty state")
	assert_true(bool(guards["settle_empty"]), "settle_all accepted no fixtures")
	assert_true(bool(guards["needs_finals"]), "a finals league was not flagged for splits")
	assert_false(bool(guards["needs_split"]), "a plain league was flagged for splits")


func test_a_fast_stage_tie_settles_through_the_fast_batch() -> void:
	var season = fx.restore("stage_tie")
	assert_not_null(season, "the stage save did not restore")
	var out: Dictionary = fx.stage_tie(season)
	assert_eq(int(out["reports"]), 1, "the stage tie produced no report")
	assert_ne(str(out["winner"]), "", "the stage tie stayed unsettled")
	assert_eq(str(out["status"]), "played", "the stage fixture stayed pending")
	assert_eq(int(out["summary"]), 1, "the stage fixture lost its summary-only marker")


func test_full_only_bootstrap_and_tick_readers_skip_fast_leagues() -> void:
	var season = fx.restore("scoping")
	assert_not_null(season, "the scoping save did not restore")
	var report: Dictionary = fx.scoping(season)
	for comp in report["job"]:
		assert_ne(str(comp), "CH", "JobBootstrap seeded fast-league clubs")
	for comp in report["lists"]:
		assert_ne(str(comp), "CH", "MarketLists submit walked fast-league clubs")
	for comp in report["lineup"]:
		assert_ne(str(comp), "CH", "LineupSelection picked a fast-league club")
	for comp in report["dev"]:
		assert_ne(str(comp), "CH", "DevelopmentTick ticked fast-league players")
	assert_true((report["openings"] as Array).has("PL"), "opening friendlies dropped the full league")
	assert_false((report["openings"] as Array).has("CH"), "opening friendlies kept the fast league")


func test_full_only_market_and_job_loops_skip_fast_leagues() -> void:
	var season = fx.restore("full_only_loops")
	assert_not_null(season, "the full-only loop save did not restore")
	var save = season.save
	assert_true(save.is_fast("CH"), "CH did not start Fast")
	var pl_clubs: Array = fx.club_ids_of("PL")
	var ch_clubs: Array = fx.club_ids_of("CH")
	var pl_club := str(pl_clubs[0])
	var ch_club := str(ch_clubs[0])
	MarketTick.invalidate()
	var tick_clubs: Array = MarketTick.clubs()
	assert_true(tick_clubs.has(pl_club), "MarketTick.clubs dropped a Full club")
	for raw in ch_clubs:
		assert_false(tick_clubs.has(str(raw)), "MarketTick.clubs kept a Fast club")
	var date := str(save.current_date())
	var ch_finance := JSON.stringify(fx.finance_row(ch_club))
	var ch_ledger: int = fx.count(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE club_id = ?;", [ch_club])
	var pl_ledger: int = fx.count(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE club_id = ?;", [pl_club])
	MarketFinanceFlows.month(date)
	assert_eq(JSON.stringify(fx.finance_row(ch_club)), ch_finance,
		"the month tick touched a Fast club's finance")
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM club_ledger WHERE club_id = ?;", [ch_club]),
		ch_ledger, "the month tick posted a ledger line for a Fast club")
	assert_gt(fx.count("SELECT COUNT(*) AS n FROM club_ledger WHERE club_id = ?;", [pl_club]),
		pl_ledger, "the month tick skipped a Full club")
	fx.finish_competition(season, "PL")
	fx.finish_competition(season, "CH")
	var tick_day := str(PLDatabase.row(
		"SELECT MAX(kickoff) AS d FROM league_fixture WHERE status = 'played';").get("d", ""))
	assert_ne(tick_day, "", "the finished fixtures carry no kickoff")
	MarketFinanceFlows.tick_gates(save, tick_day)
	assert_gt(fx.count("SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'gate' "
		+ "AND club_id IN (SELECT id FROM club WHERE competition_id = 'PL');"), 0,
		"the gate tick skipped a Full league")
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'gate' "
		+ "AND club_id IN (SELECT id FROM club WHERE competition_id = 'CH');"), 0,
		"the gate tick posted for a Fast league")
	MarketFinanceFlows.season_end(save, save.season_index())
	assert_gt(fx.count("SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'prize' "
		+ "AND club_id IN (SELECT id FROM club WHERE competition_id = 'PL');"), 0,
		"the prize tick skipped a Full league")
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'prize' "
		+ "AND club_id IN (SELECT id FROM club WHERE competition_id = 'CH');"), 0,
		"the prize tick paid a Fast league")
	var roll_day: String = fx.add_days(date, 1)
	var ch_before_roll := JSON.stringify(fx.finance_row(ch_club))
	MarketFinanceFlows.roll(save, roll_day)
	assert_eq(JSON.stringify(fx.finance_row(ch_club)), ch_before_roll,
		"the finance roll touched a Fast club")
	assert_eq(str(fx.finance_row(pl_club).get("updated_on", "")), roll_day,
		"the finance roll skipped a Full club")
	for club_id in [pl_club, ch_club]:
		PLDatabase.execute(
			"UPDATE club_seat SET state = 'vacant', manager_id = '', caretaker_id = '', "
			+ "vacant_since = ?, appointed_on = ?, desperation = 0 WHERE club_id = ?;",
			[date, date, club_id])
	var vacant: Array = JobSeat.all_vacant()
	var vacant_ids: Array = []
	for raw in vacant:
		vacant_ids.append(str((raw as Dictionary).get("club_id", "")))
	assert_true(vacant_ids.has(pl_club), "JobSeat.all_vacant dropped a Full club")
	assert_false(vacant_ids.has(ch_club), "JobSeat.all_vacant kept a Fast club")
	JobTick.advance(save, date, roll_day)
	assert_eq(JobSeat.desperation(ch_club), 0,
		"the daily job tick searched a Fast club")
	assert_true(fx.rows("SELECT club_id FROM job_search WHERE club_id = ?;", [ch_club])
		.is_empty(), "the daily job tick opened a search for a Fast club")


func test_fast_leagues_do_not_activate_cups_or_continental_competitions() -> void:
	var season = fx.restore("activation")
	assert_not_null(season, "the activation save did not restore")
	var full: Dictionary = fx.activation(season)
	assert_true((full["cups"] as Array).has("FAC"),
		"England's cup was inactive while a full English league existed")
	assert_eq(full["uefa"], ["UCL", "UEL", "UECL"],
		"UEFA did not activate for a full European league")
	assert_eq(full["conmebol"], [], "CONMEBOL activated without a full South American league")
	assert_eq(full["afc"], [], "AFC activated without a full Asia-Oceania league")
	fx.mark_fast(season, ["PL", "CH"])
	var fast: Dictionary = fx.activation(season)
	assert_eq(fast["cups"], [], "England's cups stayed active with no full English league")
	assert_eq(fast["league_cups"], [], "LeagueCup kept fast-only cups active")
	assert_eq(fast["uefa"], [], "UEFA stayed active with no full European league")
	var south: Dictionary = fx.synthetic_activation(["BSA"])
	assert_true((south["conmebol"] as Array).has("LIB"),
		"CONMEBOL missed a full Brazilian league")
	assert_eq(south["uefa"], [], "UEFA activated for a South American-only save")
	var asia: Dictionary = fx.synthetic_activation(["J1L"])
	assert_true((asia["afc"] as Array).has("ACLE"), "AFC missed a full Japanese league")
	assert_eq(asia["conmebol"], [], "CONMEBOL activated for an Asia-only save")


func test_a_full_cycle_rollover_scopes_full_only_steps_to_full_leagues() -> void:
	var season = fx.world("scoped_full")
	assert_not_null(season, "the world rollover save did not restore")
	TestSeasonMint.mark_finished(season)
	var save = season.save
	var ch_order: Array = fx.standings_ids(season, "CH")
	var pl_order: Array = fx.standings_ids(season, "PL")
	var ch_probe := str(ch_order[ch_order.size() - 1])
	var pl_probe := str(pl_order[0])
	var ch_player: String = fx.first_player_of(ch_probe)
	var pl_player: String = fx.first_player_of(pl_probe)
	var ch_players: int = fx.count(
		"SELECT COUNT(*) AS n FROM player WHERE club_id = ?;", [ch_probe])
	var index := int(save.season_index())
	PLDatabase.execute(
		"INSERT OR REPLACE INTO club_finance (club_id, cash, reputation, revenue_base, "
		+ "wage_budget, in_arrears, ffp_state, updated_on, season_index) "
		+ "VALUES (?, 123456, 40, 7777, 5555, 0, '', '2027-01-01', 5);", [ch_probe])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO amort_schedule (deal_id, club_id, player_id, season_index, "
		+ "amount, posted, voided) VALUES ('probe-ch', ?, ?, ?, 100, 0, 0);",
		[ch_probe, ch_player, index + 1])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO amort_schedule (deal_id, club_id, player_id, season_index, "
		+ "amount, posted, voided) VALUES ('probe-pl', ?, ?, ?, 100, 0, 0);",
		[pl_probe, pl_player, index + 1])
	var result: Dictionary = fx.rollover(season)
	assert_true(bool(result.get("ok", false)), "the full cycle rollover refused")
	var probe: Dictionary = fx.finance_row(ch_probe)
	assert_eq(int(probe.get("cash", 0)), 123456, "the rollover touched a fast club's cash")
	assert_eq(str(probe.get("updated_on", "")), "2027-01-01",
		"the rollover rolled a fast club's finance")
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'prize' "
		+ "AND club_id = ?;", [ch_probe]), 0, "the rollover paid prizes to a fast league")
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM amort_schedule WHERE deal_id = 'probe-ch' "
		+ "AND posted = 1;"), 0, "the rollover posted a fast club's amortisation")
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM amort_schedule WHERE deal_id = 'probe-pl' "
		+ "AND posted = 1;"), 1, "the rollover skipped a full club's amortisation")
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM player WHERE club_id = ?;", [ch_probe]),
		ch_players, "the rollover gave youth intake to a fast league club")
	assert_eq(fx.club_formation(ch_probe), "",
		"the rollover picked a lineup for a fast league club")
	assert_eq(fx.academy_rows(ch_probe), 0,
		"the rollover seeded an academy for a fast league club")


func test_ffp_penalties_apply_only_to_the_given_competitions() -> void:
	var season = fx.world("penalty_filter")
	assert_not_null(season, "the penalty filter save did not restore")
	TestSeasonMint.mark_finished(season)
	var ch_order: Array = fx.standings_ids(season, "CH")
	var pl_order: Array = fx.standings_ids(season, "PL")
	var ch_club := str(ch_order[ch_order.size() - 1])
	var pl_club := str(pl_order[0])
	var index := int(season.save.season_index())
	var points := MarketFFPMeasure.deduction_points()
	for probe in [[ch_club, "CH"], [pl_club, "PL"]]:
		PLDatabase.execute(
			"INSERT OR REPLACE INTO season_penalty (club_id, competition_id, season_index, "
			+ "points, reason, booked_on, applied, voided, voided_on, god) "
			+ "VALUES (?, ?, ?, ?, 'probe', '2026-12-01', 0, 0, '', '');",
			[probe[0], probe[1], index, points])
	var scoped := MarketFFPSanctions.apply_all(season.save, ["PL"])
	assert_eq(scoped, 1, "the scoped FFP apply did not apply the single full penalty")
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM season_penalty WHERE club_id = ? "
		+ "AND applied = 1;", [pl_club]), 1, "the full club's penalty stayed pending")
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM season_penalty WHERE club_id = ? "
		+ "AND applied = 1;", [ch_club]), 0, "the scoped FFP apply touched a fast league")
	var every := MarketFFPSanctions.apply_all(season.save)
	assert_eq(every, 1, "an unfiltered FFP apply skipped the remaining penalty")
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM season_penalty WHERE club_id = ? "
		+ "AND applied = 1;", [ch_club]), 1, "an unfiltered FFP apply missed the penalty")


func test_the_synchronous_clock_settles_fast_fixtures_summary_only() -> void:
	var season = fx.restore("sync_fast")
	assert_not_null(season, "the synchronous save did not restore")
	fx.mark_fast(season, ["PL"])
	var date: String = fx.next_date(season, "CH", str(season.save.current_date()))
	assert_ne(date, "", "the save carries no pending Championship fixture")
	var rows: Array = fx.fixtures_on(season, "", date)
	assert_false(rows.is_empty(), "the fast matchday holds no fixtures")
	var result: Dictionary = fx.sync_advance(season, date)
	assert_false(bool(result.get("complete", true)), "a fast matchday completed the season")
	var reported: Array = []
	for raw in (result.get("played", []) as Array):
		reported.append(str((raw as Dictionary).get("fixture", {}).get("id", "")))
	for raw in rows:
		var row: Dictionary = raw
		var fid := str(row["id"])
		assert_true(reported.has(fid), "%s was not reported by the clock" % fid)
		var after: Dictionary = fx.fixture_row(season, fid)
		assert_eq(str(after.get("status", "")), "played", "%s was not settled" % fid)
		assert_eq(int(after.get("summary_only", -1)), 1, "%s was not summary-only" % fid)
		var eff: Dictionary = fx.effects(fid)
		assert_eq(int(eff["events"]), 0, "%s wrote match events" % fid)
		assert_eq(int(eff["highlights"]), 0, "%s wrote goal highlights" % fid)
		assert_eq(int(eff["forms"]), 0, "%s wrote player form" % fid)
	assert_eq(fx.condition_count(), 0, "the fast batch wrote player condition")
	for cid in ["PL", "CH"]:
		assert_eq(fx.table_mismatches(str(cid)), [],
			"%s tables drifted from the played fixtures" % cid)
		assert_eq(fx.stat_mismatches(str(cid)), [],
			"%s stats drifted from the played fixtures" % cid)


func test_the_synchronous_clock_matches_the_stepped_path() -> void:
	var a = fx.restore("sync_parity_a")
	var b = fx.restore("sync_parity_b")
	assert_not_null(a, "the first parity save did not restore")
	assert_not_null(b, "the second parity save did not restore")
	fx.mark_fast(a, ["PL"])
	fx.mark_fast(b, ["PL"])
	var date: String = fx.next_date(a, "CH", str(a.save.current_date()))
	assert_ne(date, "", "the parity save carries no pending Championship fixture")
	fx.sync_advance(a, date)
	fx.play_day(b, date)
	var dump_a: Dictionary = fx.dump(a)
	var dump_b: Dictionary = fx.dump(b)
	assert_eq(dump_a["fixtures"], dump_b["fixtures"],
		"the synchronous clock changed fixture results")
	assert_eq(dump_a["tables"], dump_b["tables"], "the synchronous clock changed tables")
	assert_eq(dump_a["stats"], dump_b["stats"], "the synchronous clock changed player stats")


func test_the_synchronous_clock_pauses_a_watched_fast_fixture() -> void:
	var season = fx.restore("sync_watch")
	assert_not_null(season, "the watched sync save did not restore")
	fx.mark_fast(season, ["PL"])
	var date: String = fx.next_date(season, "CH", str(season.save.current_date()))
	var rows: Array = fx.fixtures_on(season, "CH", date)
	assert_true(rows.size() >= 2, "the Championship day holds fewer than two fixtures")
	var held: Dictionary = rows[0]
	var fid := str(held["id"])
	assert_true(fx.set_watch(season, fid, true), "the save refused to watch the fixture")
	var result: Dictionary = fx.sync_advance(season, date)
	var after: Dictionary = fx.fixture_row(season, fid)
	assert_eq(str(after.get("status", "")), "pending", "the watched fast fixture played on")
	assert_eq(int(after.get("watched", 0)), 1, "the sync run cleared the Watch flag")
	var pending_ids: Array = []
	for raw in (result.get("pending", []) as Array):
		pending_ids.append(str((raw as Dictionary).get("id", "")))
	assert_true(pending_ids.has(fid), "the watched fast fixture was not paused")
	for raw in rows.slice(1):
		var other: Dictionary = fx.fixture_row(season, str((raw as Dictionary)["id"]))
		assert_eq(str(other.get("status", "")), "played", "a plain fast fixture stayed pending")
		assert_eq(int(other.get("summary_only", -1)), 1,
			"a plain fast fixture ran full detail on a watched day")


func test_the_synchronous_clock_runs_a_followed_fast_fixture_full() -> void:
	var season = fx.restore("sync_follow")
	assert_not_null(season, "the followed sync save did not restore")
	fx.mark_fast(season, ["PL"])
	var date: String = fx.next_date(season, "CH", str(season.save.current_date()))
	var rows: Array = fx.fixtures_on(season, "CH", date)
	assert_true(rows.size() >= 2, "the Championship day holds fewer than two fixtures")
	var held: Dictionary = rows[0]
	var fid := str(held["id"])
	var club := str(held["home_club_id"])
	assert_true(fx.set_interest(season, club, true), "the save refused to follow the club")
	assert_true(fx.clear_club_watch(season, club),
		"the save refused to turn off the club watch preference")
	fx.sync_advance(season, date)
	var after: Dictionary = fx.fixture_row(season, fid)
	assert_eq(str(after.get("status", "")), "played",
		"the followed fast fixture was not played on %s" % date)
	assert_eq(int(after.get("summary_only", -1)), 0,
		"the followed fast fixture did not run full detail")
	assert_gt(int((fx.effects(fid) as Dictionary)["forms"]), 0,
		"the followed full fixture wrote no player form")
	for raw in rows.slice(1):
		var other: Dictionary = fx.fixture_row(season, str((raw as Dictionary)["id"]))
		assert_eq(int(other.get("summary_only", -1)), 1,
			"a plain fast fixture ran full detail beside a followed tie")


func test_a_fast_club_promoted_into_a_full_league_is_bootstrapped() -> void:
	var season = fx.world("promote")
	assert_not_null(season, "the promotion rollover save did not restore")
	TestSeasonMint.mark_finished(season)
	var ch_order: Array = fx.standings_ids(season, "CH")
	var promoted: Array = ch_order.slice(0, 2)
	var other := str(ch_order[ch_order.size() - 1])
	var result: Dictionary = fx.rollover(season)
	assert_true(bool(result.get("ok", false)), "the promotion rollover refused")
	for raw in promoted:
		var club_id := str(raw)
		assert_eq(fx.club_competition(club_id), "PL",
			"%s did not climb into the Full league" % club_id)
		assert_false(fx.finance_row(club_id).is_empty(),
			"%s has no full club finance row" % club_id)
		assert_gt(fx.academy_rows(club_id), 0, "%s has no academy row" % club_id)
		assert_gt(fx.job_seats(club_id), 0, "%s has no manager seat" % club_id)
		assert_gt(fx.development_rows(club_id), 0,
			"%s has no player development rows" % club_id)
		assert_gt(fx.registration_rows(club_id, "PL"), 0,
			"%s has no full-league registrations" % club_id)
		assert_ne(fx.club_formation(club_id), "",
			"%s has no chosen lineup" % club_id)
		assert_gt(fx.starters(club_id), 0, "%s seeded no starters" % club_id)
	assert_eq(fx.club_competition(other), "CH", "a fast club left its league")
	assert_true(fx.finance_row(other).is_empty(),
		"the rollover seeded finance for a fast club")
	assert_eq(fx.academy_rows(other), 0,
		"the rollover seeded academy rows for a fast club")
	assert_eq(fx.job_seats(other), 0, "the rollover seeded a manager seat for a fast club")
	assert_eq(fx.club_formation(other), "",
		"the rollover picked a lineup for a fast club")


func test_a_mixed_cycle_rollover_replenishes_a_thin_fast_club() -> void:
	var season = fx.world("replenish_full")
	assert_not_null(season, "the replenish world save did not restore")
	TestSeasonMint.mark_finished(season)
	var ch_order: Array = fx.standings_ids(season, "CH")
	var club_id := str(ch_order[ch_order.size() - 1])
	fx.thin_club(club_id, 14, 0)
	var before: Dictionary = fx.senior_counts(club_id)
	assert_eq(int(before["total"]), 14, "the thinned fast club kept too many seniors")
	assert_eq(int(before["gk"]), 0, "the thinned fast club kept a goalkeeper")
	var result: Dictionary = fx.rollover(season)
	assert_true(bool(result.get("ok", false)), "the mixed rollover refused")
	var after: Dictionary = fx.senior_counts(club_id)
	assert_gte(int(after["total"]), 18, "the fast club stayed below 18 seniors (%s)" % club_id)
	assert_gte(int(after["gk"]), 2, "the fast club stayed below 2 goalkeepers")
	var rows: Array = fx.new_players(club_id, 1)
	assert_eq(rows.size(), 4, "the replenish added the wrong number of players")
	for raw in rows:
		var row: Dictionary = raw
		assert_true(str(row["id"]).begins_with("R1-"), "a new player id lost its season prefix")
		assert_eq(str(row["roster"]), "senior", "a replacement joined the academy")
		assert_eq(str(row["squad"]), "sub", "a replacement started in the XI")
		assert_eq(str(row["homegrown_club_id"]), club_id, "a replacement lost homegrown status")
		assert_between(int(row["age"]), 18, 25, "a replacement age left 18..25")
		var subs: Dictionary = JSON.parse_string(str(row["subs"]))
		assert_gt(subs.size(), 20, "a replacement carried too few sub-stats")
		for key in subs.keys():
			var value := int(subs[key])
			assert_true(value >= 1 and value <= 99, "a sub-stat left 1..99: %s" % str(key))
		var ovr: int = fx.card_ovr(subs, str(row["role"]))
		assert_eq(int(row["ovr"]), ovr, "a replacement overall drifted from its card")
		var number := int(row["number"])
		assert_true(number >= 1 and number <= 99, "a replacement shirt number left 1..99")
		assert_eq(fx.count("SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND number = ?;",
			[club_id, number]), 1, "a replacement shirt number was not unique")
		var contract: Dictionary = fx.active_contract(str(row["id"]))
		assert_eq(str(contract.get("status", "")), "active", "a replacement has no contract")
		assert_eq(str(contract.get("club_id", "")), club_id,
			"a replacement contract sits elsewhere")
		assert_eq(int(contract.get("season_index", -1)), 1,
			"a replacement contract named another season")
		assert_gt(int(contract.get("wage", 0)), 0, "a replacement contract paid no wage")


func test_a_fast_only_cycle_rollover_replenishes_its_clubs() -> void:
	var season = fx.world("replenish_fast")
	assert_not_null(season, "the fast replenish world save did not restore")
	fx.finish_competition(season, "BSA")
	var bsa_order: Array = fx.standings_ids(season, "BSA")
	var club_id := str(bsa_order[bsa_order.size() - 1])
	fx.thin_club(club_id, 15, 1)
	var cycle: String = fx.south_america_cycle()
	var result: Dictionary = fx.rollover_fast(season, cycle)
	assert_true(bool(result.get("ok", false)), "the fast rollover refused")
	assert_true(bool(result.get("fast", false)), "the fast rollover did not mark itself fast")
	var after: Dictionary = fx.senior_counts(club_id)
	assert_gte(int(after["total"]), 18, "the fast club stayed below 18 seniors")
	assert_gte(int(after["gk"]), 2, "the fast club stayed below 2 goalkeepers")
	assert_eq(fx.new_players(club_id, 1).size(), 3,
		"the fast rollover added the wrong number of players")
	var parsed: Variant = JSON.parse_string(str(season.save.meta.get(
		fx.cycle_trace_key(season, cycle), "[]")))
	var trace: Array = parsed if parsed is Array else []
	var step_at := trace.find("fast_replenish")
	assert_eq(trace.find("fast_dev"), trace.find("contracts") + 1,
		"fast_dev is not declared right after contracts")
	assert_eq(step_at, trace.find("fast_dev") + 1,
		"fast_replenish is not declared right after fast_dev")
	assert_lt(step_at, trace.find("clear_live"), "fast_replenish ran after clear_live")


func test_fast_replenishment_is_deterministic_and_idempotent() -> void:
	var first = fx.world("replenish_det_a")
	assert_not_null(first, "the first deterministic save did not restore")
	var rows_a: Array = _replenish_probe(first)
	var again: Dictionary = fx.apply_replenish(first, 2,
		str(first.save.current_date()), ["CH"])
	assert_eq(int(again.get("players", -1)), 0,
		"a repeated replenishment minted more players")
	assert_true(bool(again.get("ok", false)), "a repeated replenishment refused")
	fx.close_world(first)
	var second = fx.world("replenish_det_b")
	assert_not_null(second, "the second deterministic save did not restore")
	var rows_b: Array = _replenish_probe(second)
	assert_eq(JSON.stringify(rows_a), JSON.stringify(rows_b),
		"replenishment changed for the same seed and club")


func test_replenish_owners_split_roster_and_mint() -> void:
	var season = fx.world("replenish_owners")
	assert_not_null(season, "the replenish owners world save did not restore")
	TestSeasonMint.mark_finished(season)
	var ch_order: Array = fx.standings_ids(season, "CH")
	var club_id := str(ch_order[ch_order.size() - 1])
	fx.thin_club(club_id, 13, 1)
	var snapshot: Dictionary = FastSquadRoster.read(["CH"], "R1-")
	var clubs: Array = snapshot["clubs"]
	assert_gt(clubs.size(), 0, "the roster snapshot found no fast clubs")
	var club: Dictionary = {}
	for raw in clubs:
		if str((raw as Dictionary).get("id", "")) == club_id:
			club = raw
	assert_false(club.is_empty(), "the roster snapshot dropped %s" % club_id)
	var state: Dictionary = snapshot["state"]
	var senior: Array = (state["senior"] as Dictionary).get(club_id, [])
	var gk: int = int((state["gk"] as Dictionary).get(club_id, 0))
	assert_eq(senior.size(), 13, "the roster snapshot counted the wrong seniors")
	assert_eq(gk, 1, "the roster snapshot counted the wrong keepers")
	var medians: Dictionary = snapshot["medians"]
	assert_true(medians.has("CH"), "the roster snapshot missed the CH median")
	var need := maxi(maxi(0, 2 - gk), 18 - senior.size())
	var player_rows: Array = []
	var contract_rows: Array = []
	var seed := int(str(season.save.meta.get("seed", "0")))
	var made := FastSquadMint.plan_club(club, state, medians, seed, 1,
		str(season.save.current_date()), "R1-", player_rows, contract_rows)
	assert_eq(made, need, "the mint planner added the wrong number of players")
	assert_eq(player_rows.size(), need, "the mint planner filled the wrong player rows")
	assert_eq(contract_rows.size(), need, "the mint planner filled the wrong contract rows")
	var name_at := YouthIntake.PLAYER_COLUMNS.find("name")
	var full_at := YouthIntake.PLAYER_COLUMNS.find("full_name")
	assert_gt(name_at, 0, "the player columns lost their name slot")
	assert_eq(full_at, name_at + 1, "the full name does not follow the display name")
	var nationality := YouthIntake._nationality(club)
	var minted := {}
	for raw in player_rows:
		var row: Array = raw
		assert_eq(row.size(), YouthIntake.PLAYER_COLUMNS.size(),
			"a minted row does not match the player columns")
		var pair_name := str(row[name_at])
		var pair_full := str(row[full_at])
		assert_true(PlayerNameGen.pair_valid_for_pool(pair_name, pair_full, nationality),
			"a minted pair left the club's nationality pool")
		for key in [pair_name, pair_full]:
			var normal := JobPeople.normalise_name(str(key))
			assert_false(minted.has(normal), "the mint planner reused %s" % str(key))
			assert_false((state["names"] as Dictionary).get(club_id, []).has(str(key)),
				"a minted pair reused an existing club name")
			minted[normal] = true
		assert_false(JobPeople.clashes(pair_name, [str(club.get("manager_name", ""))]),
			"a minted display name clashed with the manager")
		assert_false(JobPeople.clashes(pair_full, [str(club.get("caretaker_name", ""))]),
			"a minted full name clashed with the caretaker")
	assert_eq(fx.new_players(club_id, 1).size(), 0,
		"planning wrote replacement players to the save")


func test_fast_replenishment_writes_valid_full_names() -> void:
	if not LeagueSaveSchema.columns("player").has("full_name"):
		return
	var season = fx.world("replenish_names")
	assert_not_null(season, "the replenish names world save did not restore")
	TestSeasonMint.mark_finished(season)
	var ch_order: Array = fx.standings_ids(season, "CH")
	var club_id := str(ch_order[ch_order.size() - 1])
	fx.thin_club(club_id, 13, 1)
	var result: Dictionary = fx.rollover(season)
	assert_true(bool(result.get("ok", false)), "the replenish names rollover refused")
	var rows: Array = PLDatabase.rows(
		"SELECT name, full_name, nationality FROM player WHERE club_id = ? "
		+ "AND id LIKE 'R1-%' ORDER BY id;", [club_id])
	assert_gt(rows.size(), 0, "the replenish names rollover minted nobody")
	var managers: Array = JobPeople.club_names(club_id)
	var seen := {}
	for raw in rows:
		var row: Dictionary = raw
		var player_name := str(row.get("name", ""))
		var full_name := str(row.get("full_name", ""))
		var nationality := str(row.get("nationality", ""))
		assert_true(PlayerNameGen.pair_valid_for_pool(player_name, full_name, nationality),
			"a replenished pair left the club's nationality pool")
		for key in [player_name, full_name]:
			var normal := JobPeople.normalise_name(str(key))
			assert_false(seen.has(normal), "a replenished pair reused %s" % str(key))
			seen[normal] = true
		assert_false(JobPeople.clashes(player_name, managers),
			"a replenished display name clashed with the club manager")
		assert_false(JobPeople.clashes(full_name, managers),
			"a replenished full name clashed with the club manager")


func _replenish_probe(season) -> Array:
	TestSeasonMint.mark_finished(season)
	var ch_order: Array = fx.standings_ids(season, "CH")
	var club_id := str(ch_order[ch_order.size() - 1])
	fx.thin_club(club_id, 13, 1)
	var result: Dictionary = fx.rollover(season)
	assert_true(bool(result.get("ok", false)), "the deterministic rollover refused")
	var out: Array = []
	for raw in fx.new_players(club_id, 1):
		var row: Dictionary = raw
		var contract: Dictionary = fx.active_contract(str(row["id"]))
		out.append({
			"player": row, "wage": int(contract.get("wage", 0)),
			"end": str(contract.get("end_date", "")),
		})
	return out


func test_a_fast_only_cycle_rollover_develops_fast_players_only() -> void:
	var season = fx.world("dev_fast")
	assert_not_null(season, "the fast development save did not restore")
	fx.finish_competition(season, "BSA")
	var seed := int(str(season.save.meta.get("seed", "0")))
	var bsa_club := ""
	var young_id := ""
	var vet_id := ""
	for raw in PLDatabase.rows(
			"SELECT DISTINCT c.id FROM club c JOIN player p ON p.club_id = c.id "
			+ "WHERE c.competition_id = 'BSA' AND c.stub = 0 ORDER BY c.id;"):
		var cid := str((raw as Dictionary)["id"])
		var young: String = fx.pick_player(cid, 16, 18)
		if young == "":
			continue
		var vet: String = fx.pick_veteran(cid, seed)
		if vet == "":
			continue
		bsa_club = cid
		young_id = young
		vet_id = vet
		break
	assert_ne(young_id, "", "the fast world has no young Brazilian outfield player")
	assert_ne(vet_id, "", "the fast world has no declining Brazilian veteran")
	var young_before: Dictionary = fx.player_row(young_id)
	var vet_before: Dictionary = fx.player_row(vet_id)
	var ch_club := str(fx.standings_ids(season, "CH")[0])
	var ch_player: String = fx.pick_player(ch_club, 16, 33)
	var ch_before: Dictionary = fx.player_row(ch_player)
	var pl_club := str(fx.standings_ids(season, "PL")[0])
	var pl_player: String = fx.pick_player(pl_club, 16, 33)
	var pl_before: Dictionary = fx.player_row(pl_player)
	var cycle: String = fx.south_america_cycle()
	var result: Dictionary = fx.rollover_fast(season, cycle)
	assert_true(bool(result.get("ok", false)), "the fast development rollover refused")
	var young_after: Dictionary = fx.player_row(young_id)
	var vet_after: Dictionary = fx.player_row(vet_id)
	assert_ne(str(young_after.get("subs", "")), str(young_before.get("subs", "")),
		"the young fast player did not develop")
	assert_true(fx.card_matches(young_after), "the young fast player card drifted")
	assert_true(fx.card_matches(vet_after), "the veteran fast player card drifted")
	assert_lt(int(vet_after.get("ovr", 0)), int(vet_before.get("ovr", 0)),
		"the veteran fast player did not decline")
	var after_subs: Dictionary = fx.subs_of(young_after)
	var before_subs: Dictionary = fx.subs_of(young_before)
	assert_eq(after_subs.size(), 34, "the young fast player lost sub-stats")
	for key in after_subs.keys():
		assert_between(int(after_subs[key]), 1, 99, "a fast sub-stat left 1..99")
	var extras: Dictionary = JSON.parse_string(str(young_after.get("extras", "{}")))
	assert_true(extras.has("potential"), "the fast player lost its anchored potential")
	for key in DevelopmentFamilies.MEMBERS[DevelopmentFamilies.GLOVES]:
		assert_eq(int(after_subs.get(key, -1)), int(before_subs.get(key, -2)),
			"the fast development moved an outfield glove")
	assert_eq(fx.development_count(bsa_club), 0,
		"fast development created player_development rows for a fast-only club")
	var ch_after: Dictionary = fx.player_row(ch_player)
	assert_eq(str(ch_after.get("subs", "")), str(ch_before.get("subs", "")),
		"the fast development moved another cycle's fast league")
	assert_eq(int(ch_after.get("ovr", 0)), int(ch_before.get("ovr", 0)),
		"the fast development moved another cycle's fast overall")
	var pl_after: Dictionary = fx.player_row(pl_player)
	assert_eq(str(pl_after.get("subs", "")), str(pl_before.get("subs", "")),
		"the fast development moved a full league")
	assert_eq(fx.dev_guard(season, cycle), "0", "the fast development guard was not recorded")
	var young_subs := str(young_after.get("subs", ""))
	var again: Dictionary = fx.apply_develop(season, 0, str(season.save.current_date()),
		["BSA"], cycle, true)
	assert_true(bool(again.get("ok", false)), "a repeat fast development refused")
	assert_true(bool(again.get("skipped", false)), "a repeat fast development was not a no-op")
	assert_eq(str(fx.player_row(young_id).get("subs", "")), young_subs,
		"a repeat fast development moved the young player")


func test_a_mixed_cycle_rollover_develops_only_its_fast_leagues() -> void:
	var season = fx.world("dev_mixed")
	assert_not_null(season, "the mixed development save did not restore")
	TestSeasonMint.mark_finished(season)
	var date := str(season.save.current_date())
	var ch_order: Array = fx.standings_ids(season, "CH")
	var ch_club := ""
	var ch_young := ""
	for raw in ch_order.slice(5, ch_order.size() - 5):
		var cid := str(raw)
		var young: String = fx.pick_player(cid, 16, 18)
		if young != "":
			ch_club = cid
			ch_young = young
			break
	assert_ne(ch_young, "", "the world has no mid-table young Championship player")
	var ch_before: Dictionary = fx.player_row(ch_young)
	var pl_club := str(fx.standings_ids(season, "PL")[0])
	var pl_player: String = fx.pick_player(pl_club, 16, 33)
	var pl_before: Dictionary = fx.player_row(pl_player)
	var bsa_club := str(fx.standings_ids(season, "BSA")[0])
	var bsa_player: String = fx.pick_player(bsa_club, 16, 33)
	var bsa_before: Dictionary = fx.player_row(bsa_player)
	fx.insert_free_agent("FREE-YOUNG", 20, date)
	fx.insert_free_agent("FREE-OLD", 40, date)
	var free_young_before: Dictionary = fx.player_row("FREE-YOUNG")
	var free_old_before: Dictionary = fx.player_row("FREE-OLD")
	var result: Dictionary = fx.rollover(season)
	assert_true(bool(result.get("ok", false)), "the mixed development rollover refused")
	var ch_after: Dictionary = fx.player_row(ch_young)
	assert_ne(str(ch_after.get("subs", "")), str(ch_before.get("subs", "")),
		"the mixed rollover did not develop its fast league")
	assert_true(fx.card_matches(ch_after), "the mixed rollover card drifted")
	var pl_after: Dictionary = fx.player_row(pl_player)
	assert_eq(str(pl_after.get("subs", "")), str(pl_before.get("subs", "")),
		"the mixed rollover moved a full league's player")
	assert_eq(int(pl_after.get("ovr", 0)), int(pl_before.get("ovr", 0)),
		"the mixed rollover moved a full league's overall")
	var bsa_after: Dictionary = fx.player_row(bsa_player)
	assert_eq(str(bsa_after.get("subs", "")), str(bsa_before.get("subs", "")),
		"the mixed rollover moved a fast league outside its cycle")
	assert_eq(fx.development_count(ch_club), 0,
		"the mixed rollover gave a fast club player_development rows")
	var free_young_after: Dictionary = fx.player_row("FREE-YOUNG")
	var free_old_after: Dictionary = fx.player_row("FREE-OLD")
	assert_eq(JSON.stringify(fx.subs_of(free_young_after)),
		JSON.stringify(fx.subs_of(free_young_before)),
		"a young free agent grew before its peak")
	assert_true(fx.card_matches(free_young_after), "the young free agent card drifted")
	assert_true(fx.card_matches(free_old_after), "the old free agent card drifted")
	assert_lt(int(free_old_after.get("ovr", 0)), int(free_old_before.get("ovr", 0)),
		"an old free agent did not decline")
	assert_eq(fx.dev_guard(season, "europe"), "0",
		"the europe development guard was not recorded")


func test_fast_development_is_deterministic_and_idempotent() -> void:
	var first = fx.world("dev_det_a")
	assert_not_null(first, "the first deterministic development save did not restore")
	var out_a: Dictionary = _develop_probe(first)
	var probe_club := str(fx.standings_ids(first, "CH")[0])
	var snapshot_a: String = fx.squad_snapshot(probe_club)
	var repeat: Dictionary = fx.apply_develop(first, 1, str(first.save.current_date()),
		["CH"], "", true)
	assert_true(bool(repeat.get("ok", false)), "a repeated fast development refused")
	assert_true(bool(repeat.get("skipped", false)),
		"a repeated fast development was not a no-op")
	assert_eq(fx.squad_snapshot(probe_club), snapshot_a,
		"a repeated fast development moved the squad")
	fx.close_world(first)
	var second = fx.world("dev_det_b")
	assert_not_null(second, "the second deterministic development save did not restore")
	var out_b: Dictionary = _develop_probe(second)
	assert_eq(JSON.stringify(out_a), JSON.stringify(out_b),
		"fast development changed for the same seed and club")
	var probe_club_b := str(fx.standings_ids(second, "CH")[0])
	assert_eq(fx.squad_snapshot(probe_club_b), snapshot_a,
		"fast development moved players differently for the same seed and club")


func _develop_probe(season) -> Dictionary:
	var date := str(season.save.current_date())
	var result: Dictionary = fx.apply_develop(season, 1, date, ["CH"], "", true)
	assert_true(bool(result.get("ok", false)), "the development probe refused")
	return {"players": int(result.get("players", -1)),
		"evaluated": int(result.get("evaluated", -1))}


func test_fast_development_respects_an_existing_development_row() -> void:
	var season = fx.world("dev_existing")
	assert_not_null(season, "the downgrade development save did not restore")
	var ch_club := ""
	var player_id := ""
	for raw in fx.standings_ids(season, "CH"):
		var cid := str(raw)
		var candidate: String = fx.pick_player(cid, 16, 18)
		if candidate != "":
			ch_club = cid
			player_id = candidate
			break
	assert_ne(player_id, "", "the world has no young Championship player")
	var seed := int(str(season.save.meta.get("seed", "0")))
	var before: Dictionary = fx.player_row(player_id)
	var before_subs: Dictionary = fx.subs_of(before)
	fx.seed_development_row(player_id, seed, "acceleration")
	var exact_before := str(fx.dev_row(player_id).get("sub_exact", ""))
	var result: Dictionary = fx.apply_develop(season, 0, str(season.save.current_date()),
		["CH"], "", true)
	assert_true(bool(result.get("ok", false)), "the downgrade development refused")
	assert_gt(int(result.get("players", 0)), 0, "the downgrade development wrote no player")
	var after: Dictionary = fx.player_row(player_id)
	var after_subs: Dictionary = fx.subs_of(after)
	assert_true(fx.card_matches(after), "the downgrade development card drifted")
	assert_eq(fx.development_count(ch_club), 1, "the downgrade development added dev rows")
	var row: Dictionary = fx.dev_row(player_id)
	assert_ne(str(row.get("sub_exact", "")), exact_before,
		"the downgrade development did not sync sub_exact")
	assert_eq(str(row.get("last_tick_month", "")), "2026-05",
		"the downgrade development moved last_tick_month")
	var ceiling: Dictionary = JSON.parse_string(str(row.get("sub_ceiling", "{}")))
	assert_lte(int(after_subs["acceleration"]), int(ceiling["acceleration"]),
		"the downgrade development broke the stored ceiling")
	assert_lte(int(after_subs["acceleration"]), int(before_subs["acceleration"]),
		"the downgrade development grew a capped sub-stat")
	assert_gt(int(after_subs["finishing"]), int(before_subs["finishing"]),
		"the downgrade development skipped a growable sub-stat")
	var repeat: Dictionary = fx.apply_develop(season, 0, str(season.save.current_date()),
		["CH"], "", true)
	assert_true(bool(repeat.get("skipped", false)),
		"a repeat downgrade development was not a no-op")


func test_fast_development_guards_a_missing_save() -> void:
	var result := FastDevelopment.apply(null, 0, "2026-07-01", ["CH"], "europe", true)
	assert_false(bool(result.get("ok", true)), "a null save was accepted")
	assert_eq(str(result.get("reason", "")), "no_save", "a null save lost its reason")


func test_a_queued_fast_to_full_upgrade_applies_at_the_silent_rollover() -> void:
	var season = fx.world("detail_upgrade")
	assert_not_null(season, "the upgrade world save did not restore")
	fx.finish_competition(season, "BSA")
	var clubs: Array = fx.standings_ids(season, "BSA")
	var club_id := str(clubs[0])
	var queued: Dictionary = SimulationDetail.queue_competition(season.save, "BSA", "full")
	assert_true(bool(queued.get("ok", false)), "queueing BSA to Full failed")
	assert_eq(season.save.pending_detail_of("BSA"), "full", "BSA did not store its upgrade")
	var cycle: String = fx.south_america_cycle()
	var result: Dictionary = fx.rollover_fast(season, cycle)
	assert_true(bool(result.get("ok", false)), "the upgrade fast rollover refused")
	var switched: Dictionary = result.get("detail_switch", {})
	assert_true((switched.get("upgraded", []) as Array).has("BSA"),
		"the upgrade rollover did not apply BSA's transition")
	assert_true(season.save.is_full("BSA"), "BSA stayed in Fast detail after the rollover")
	assert_eq(season.save.pending_detail_of("BSA"), "", "BSA kept its pending transition")
	assert_eq(season.save.full_competition_ids(), ["PL", "BSA"], "full ids drifted")
	assert_eq(season.save.fast_competition_ids(), ["CH"], "fast ids drifted")
	var order: Array = []
	for raw in season.save.actives:
		order.append(str(raw))
	assert_lt(order.find("PL"), order.find("CH"), "a Full league followed a Fast league")
	assert_lt(order.find("BSA"), order.find("CH"), "the upgraded league followed a Fast league")
	assert_false(fx.finance_row(club_id).is_empty(),
		"the upgraded club has no club_finance row")
	assert_gt(fx.academy_rows(club_id), 0, "the upgraded club has no academy row")
	assert_gt(fx.job_seats(club_id), 0, "the upgraded club has no manager seat")
	assert_gt(fx.development_rows(club_id), 0, "the upgraded club has no development rows")
	assert_gt(fx.registration_rows(club_id, "BSA"), 0,
		"the upgraded club has no BSA registrations")
	assert_ne(fx.club_formation(club_id), "", "the upgraded club has no chosen lineup")
	assert_gt(fx.starters(club_id), 0, "the upgraded club seeded no starters")
	assert_true((switched.get("missing_bootstrap", []) as Array).is_empty(),
		"the upgrade rollover reported a missing bootstrap")


func test_a_queued_full_to_fast_downgrade_applies_and_preserves_history() -> void:
	var season = fx.restore("detail_downgrade")
	assert_not_null(season, "the downgrade save did not restore")
	PLDatabase.execute("UPDATE save_competition SET detail = 'full' WHERE competition_id = 'CH';")
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules
	assert_true(season.save.is_full("CH"), "CH did not start Full for the downgrade")
	var queued: Dictionary = SimulationDetail.queue_competition(season.save, "CH", "fast")
	assert_true(bool(queued.get("ok", false)), "queueing CH to Fast failed")
	assert_eq(season.save.pending_detail_of("CH"), "fast", "CH did not store its downgrade")
	var club_id := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'CH' AND stub = 0 ORDER BY id LIMIT 1;")
		.get("id", ""))
	assert_ne(club_id, "", "the downgrade save carries no Championship club")
	var player_id := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;", [club_id])
		.get("id", ""))
	assert_ne(player_id, "", "the downgrade club carries no player")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
		+ "club_name, position, played, won, drawn, lost, gf, ga, points, group_id) "
		+ "VALUES (0, 'CH', 'ARCHIVE-CH', 'Archive Club', 1, 1, 1, 0, 0, 1, 0, 3, '');")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_history (player_id, season_index, club_id, "
		+ "competition_id, kind, from_date, to_date) "
		+ "VALUES (?, 0, ?, 'CH', 'spell', '2026-08-15', '2027-05-01');",
		[player_id, club_id])
	var contracts: int = fx.count(
		"SELECT COUNT(*) AS n FROM player_contract WHERE club_id = ?;", [club_id])
	var members: int = fx.count(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = 'CH';")
	TestSeasonMint.mark_finished(season)
	var result: Dictionary = SimulationDetail.apply_rollover(season, "", [], 1,
		str(season.save.current_date()))
	assert_true(bool(result.get("ok", false)), "the downgrade rollover refused")
	var switched: Dictionary = result
	assert_true((switched.get("downgraded", []) as Array).has("CH"),
		"the rollover did not apply CH's downgrade")
	assert_true(season.save.is_fast("CH"), "CH stayed in Full detail after the downgrade")
	assert_eq(season.save.pending_detail_of("CH"), "", "CH kept its pending downgrade")
	assert_eq(season.save.full_competition_ids(), ["PL"], "full ids drifted")
	assert_eq(season.save.fast_competition_ids(), ["CH"], "fast ids drifted")
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM season_archive WHERE competition_id = 'CH' "
		+ "AND club_id = 'ARCHIVE-CH';"), 1, "the downgrade dropped a season archive row")
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM player_history WHERE player_id = ? "
		+ "AND competition_id = 'CH';", [player_id]), 1,
		"the downgrade dropped a player history row")
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM player_contract WHERE club_id = ?;", [club_id]),
		contracts, "the downgrade dropped contract rows")
	assert_eq(fx.count("SELECT COUNT(*) AS n FROM club WHERE competition_id = 'CH';"), members,
		"the downgrade moved clubs")


func test_a_fast_host_of_a_custom_club_auto_promotes_and_bootstraps() -> void:
	var season = fx.world("custom_relegate")
	assert_not_null(season, "the custom club world save did not restore")
	var ch_order: Array = fx.standings_ids(season, "CH")
	var host := str(ch_order[0])
	assert_true(season.save.is_fast("CH"), "CH did not start Fast")
	season.save.put_meta(CustomClubLoadCheck.META_KEY, JSON.stringify([
		{"slot_id": host, "custom_club_id": "club-1", "club_name": "Redbridge FC"}]))
	var result: Dictionary = SimulationDetail.apply_rollover(season, "europe",
		["PL", "CH"], 1, str(season.save.current_date()))
	assert_true(bool(result.get("ok", false)), "the custom host rollover refused")
	assert_true((result.get("custom_promoted", []) as Array).has("CH"),
		"the Fast host league of a custom club was not promoted")
	assert_true((result.get("upgraded", []) as Array).has("CH"), "CH was not upgraded")
	assert_true(season.save.is_full("CH"), "CH stayed Fast under a custom club")
	assert_true((result.get("missing_bootstrap", []) as Array).is_empty(),
		"the custom host upgrade reported a missing bootstrap")
	assert_false(fx.finance_row(host).is_empty(), "the custom host club lost finance")
	assert_gt(fx.academy_rows(host), 0, "the custom host club lost its academy")
	assert_gt(fx.job_seats(host), 0, "the custom host club lost its manager seat")
	assert_gt(fx.development_rows(host), 0, "the custom host club lost development rows")
	assert_gt(fx.registration_rows(host, "CH"), 0, "the custom host club lost registrations")
	assert_ne(fx.club_formation(host), "", "the custom host club lost its lineup")
	assert_gt(fx.starters(host), 0, "the custom host club seeded no starters")


func test_detail_rollover_rejects_the_last_full_league_and_null_seasons() -> void:
	var null_result := SimulationDetail.apply_rollover(null, "", [], 1, "")
	assert_false(bool(null_result.get("ok", true)), "a null season was accepted")
	assert_eq(str(null_result.get("code", "")), "no_season", "a null season used the wrong code")
	var season = fx.restore("last_full_guard")
	assert_not_null(season, "the last-full save did not restore")
	PLDatabase.execute(
		"UPDATE save_competition SET pending_detail = 'fast' WHERE competition_id = 'PL';")
	season.save.reload()
	var refused: Dictionary = SimulationDetail.apply_rollover(season, "", [], 1,
		str(season.save.current_date()))
	assert_false(bool(refused.get("ok", true)), "the last Full league was downgraded")
	assert_eq(str(refused.get("code", "")), "last_full_league", "the refusal used the wrong code")
	assert_eq(str(refused.get("reason", "")), SimulationDetail.LAST_FULL_REASON,
		"the refusal lost its reason")
	assert_true(season.save.is_full("PL"), "a refused rollover still flipped PL")
	assert_eq(season.save.pending_detail_of("PL"), "fast",
		"a refused rollover cleared the pending switch")


func test_the_detail_bootstrap_guards_null_and_empty_inputs() -> void:
	var season = fx.restore("bootstrap_guards")
	assert_not_null(season, "the bootstrap guard save did not restore")
	var save = season.save
	var null_leagues: Dictionary = SimulationDetailClubBootstrap.bootstrap_leagues(
		null, ["BSA"], "", 1)
	assert_eq(int(null_leagues.get("clubs", -1)), 0, "a null save bootstrapped clubs")
	assert_eq(int(null_leagues.get("competitions", -1)), 0, "a null save counted competitions")
	var no_leagues: Dictionary = SimulationDetailClubBootstrap.bootstrap_leagues(
		save, [], "", 1)
	assert_eq(int(no_leagues.get("clubs", -1)), 0, "empty leagues bootstrapped clubs")
	assert_eq(int(no_leagues.get("competitions", -1)), 0, "empty leagues counted competitions")
	var unknown: Dictionary = SimulationDetailClubBootstrap.bootstrap_leagues(
		save, ["NOL", "NOL"], "", 1)
	assert_eq(int(unknown.get("clubs", -1)), 0, "an unknown league bootstrapped clubs")
	assert_eq(int(unknown.get("competitions", -1)), 2, "unknown league ids lost their count")
	var null_clubs: Dictionary = SimulationDetailClubBootstrap.bootstrap_clubs(
		null, [], [], "", 1)
	assert_eq(int(null_clubs.get("clubs", -1)), 0, "a null save bootstrapped empty clubs")
	assert_eq(int(null_clubs.get("competitions", -1)), 0, "a null save counted empty clubs")
	var blank_club: Dictionary = SimulationDetailClubBootstrap.bootstrap_clubs(
		save, [{"id": "", "competition_id": ""}], [], "", 1)
	assert_eq(int(blank_club.get("clubs", -1)), 1, "the blank club lost its count")
	var repeated: Dictionary = SimulationDetailClubBootstrap.bootstrap_clubs(
		save, [{"id": "", "competition_id": ""}], ["CH", "CH", ""], "", 1)
	assert_eq(int(repeated.get("competitions", -1)), 1,
		"a duplicate competition id was counted twice")
	var bridged: Dictionary = SimulationDetailBootstrap.bootstrap_clubs(save, [], ["CH"], "", 1)
	assert_eq(int(bridged.get("clubs", -1)), 0, "the bridge bootstrapped an empty club list")


func test_the_detail_bootstrap_guards_promoted_maps() -> void:
	var season = fx.world("promoted_guards")
	assert_not_null(season, "the promoted guard world did not restore")
	var save = season.save
	assert_true(SimulationDetailBootstrap.bootstrap_promoted(null, {"x": "CH"}, "", 1).is_empty(),
		"the bridge promoted from a null save")
	var empty_before: Array = SimulationDetailBootstrap.bootstrap_promoted(save, {}, "", 1)
	assert_true(empty_before.is_empty(), "an empty before map promoted a club")
	var club_id := str(fx.standings_ids(season, "CH")[0])
	var moved := {club_id: "CH"}
	assert_true(SimulationDetailClubBootstrap.bootstrap_promoted(
		save, moved, "2026-07-01", 1).is_empty(), "an unmoved club was reported as promoted")
	var from_full := {club_id: "PL"}
	assert_true(SimulationDetailClubBootstrap.bootstrap_promoted(
		save, from_full, "2026-07-01", 1).is_empty(),
		"a club leaving Full detail was reported as promoted")
	var still_fast := {club_id: "BSA"}
	assert_true(SimulationDetailClubBootstrap.bootstrap_promoted(
		save, still_fast, "2026-07-01", 1).is_empty(),
		"a Fast club staying Fast was reported as promoted")


func test_the_upgrade_bootstrap_fits_over_budget_fast_wages() -> void:
	var season = fx.restore("bootstrap_wage_fit")
	assert_not_null(season, "the wage fit save did not restore")
	var save = season.save
	var club_id := str(fx.standings_ids(season, "CH")[0])
	var club := PLDatabase.row("SELECT * FROM club WHERE id = ?;", [club_id])
	PLDatabase.execute(
		"INSERT OR IGNORE INTO club_finance (club_id, cash, reputation, revenue_base, "
		+ "wage_budget, updated_on, season_index) VALUES (?, 0, 50, 0, 1, ?, 1);",
		[club_id, str(save.current_date())])
	PLDatabase.execute(
		"UPDATE player_contract SET wage = 100000 WHERE club_id = ? AND status = 'active';",
		[club_id])
	PLDatabase.execute("UPDATE club_finance SET wage_budget = 1 WHERE club_id = ?;", [club_id])
	var before_wages := int(PLDatabase.row(
		"SELECT COALESCE(SUM(wage), 0) AS total FROM player_contract "
		+ "WHERE club_id = ? AND status = 'active';", [club_id]).get("total", 0))
	assert_gt(before_wages, 0, "the wage fit club has no active wages to shrink")
	var fitted: Dictionary = SimulationDetailClubBootstrap.bootstrap_clubs(
		save, [club], ["CH"], "2026-07-01", 1)
	assert_eq(int(fitted.get("clubs", -1)), 1, "the wage fit bootstrap lost the club")
	var after_wages := int(PLDatabase.row(
		"SELECT COALESCE(SUM(wage), 0) AS total FROM player_contract "
		+ "WHERE club_id = ? AND status = 'active';", [club_id]).get("total", 0))
	assert_lt(after_wages, before_wages, "the bootstrap did not fit the over-budget wages")


func test_the_upgrade_bootstrap_resyncs_development_sub_stats() -> void:
	var season = fx.restore("bootstrap_resync")
	assert_not_null(season, "the resync save did not restore")
	var save = season.save
	var club_id := str(fx.standings_ids(season, "CH")[0])
	var club := PLDatabase.row("SELECT * FROM club WHERE id = ?;", [club_id])
	var player_id: String = str(fx.first_player_of(club_id))
	assert_ne(player_id, "", "the resync club has no player")
	assert_eq(int(SimulationDetailClubBootstrap._json({"a": 1}).get("a", 0)), 1,
		"a dictionary sub-stat map was not passed through")
	assert_true(SimulationDetailClubBootstrap._json("").is_empty(),
		"an empty sub-stat map was parsed")
	assert_eq(int(SimulationDetailClubBootstrap._json('{"pace": 70}').get("pace", 0)), 70,
		"a JSON sub-stat map was not parsed")
	PLDatabase.execute("UPDATE player SET subs = '' WHERE id = ?;", [player_id])
	var skipped: Dictionary = SimulationDetailClubBootstrap.bootstrap_clubs(
		save, [club], ["CH"], "2026-07-01", 1)
	assert_eq(int(skipped.get("clubs", -1)), 1, "the skipped resync lost the club")
	PLDatabase.execute(
		"DELETE FROM player_development WHERE player_id IN "
		+ "(SELECT id FROM player WHERE club_id = ?);", [club_id])
	var empty: Dictionary = SimulationDetailClubBootstrap.bootstrap_clubs(
		save, [club], ["CH"], "2026-07-01", 1)
	assert_eq(int(empty.get("clubs", -1)), 1, "the empty resync lost the club")
	assert_eq(fx.development_rows(club_id), 0, "a Fast club was seeded development rows")


func test_the_detail_rollover_clears_matching_pending_and_syncs_meta() -> void:
	var season = fx.world("detail_rollover_clear")
	assert_not_null(season, "the clear-pending world did not restore")
	var save = season.save
	PLDatabase.execute(
		"UPDATE save_competition SET pending_detail = 'fast' WHERE competition_id = 'BSA';")
	save.reload()
	var cleared: Dictionary = SimulationDetail.apply_rollover(
		season, fx.south_america_cycle(), [], 1, str(save.current_date()))
	assert_true(bool(cleared.get("ok", false)), "clearing a matching pending switch refused")
	assert_eq(int(cleared.get("changed", -1)), 1, "clearing a pending switch was not counted")
	assert_eq(save.pending_detail_of("BSA"), "", "a matching pending switch stayed pending")
	assert_true(save.is_fast("BSA"), "clearing a matching pending switch flipped BSA")
	var unknown: Dictionary = SimulationDetail.apply_rollover(
		season, "", ["NOPE"], 1, str(save.current_date()))
	assert_true(bool(unknown.get("ok", false)), "an out-of-scope request refused")
	assert_eq(int(unknown.get("changed", -1)), 0, "an out-of-scope request changed a league")
	assert_eq(int(unknown.get("full_count", 0)), 1, "an out-of-scope request lost the Full count")
	var held: Array = save.actives.duplicate()
	save.actives.clear()
	var empty: Dictionary = SimulationDetail.apply_rollover(
		season, "", [], 1, str(save.current_date()))
	assert_true(bool(empty.get("ok", false)), "an empty active list refused")
	assert_true(bool(empty.get("full_first", false)), "an empty active list lost full_first")
	assert_eq(int(empty.get("changed", -1)), 0, "an empty active list changed a league")
	save.actives = held
	save.put_meta(CustomClubLoadCheck.META_KEY, "{}")
	var wrong_shape: Dictionary = SimulationDetail.apply_rollover(
		season, "", [], 1, str(save.current_date()))
	assert_true(bool(wrong_shape.get("ok", false)), "a non-list custom meta refused")
	assert_true((wrong_shape.get("custom_promoted", []) as Array).is_empty(),
		"a non-list custom meta promoted a league")
	save.put_meta(CustomClubLoadCheck.META_KEY, JSON.stringify(["junk", {"slot_id": ""}]))
	var empty_slots: Dictionary = SimulationDetail.apply_rollover(
		season, "", [], 1, str(save.current_date()))
	assert_true(bool(empty_slots.get("ok", false)), "junk custom entries refused")
	assert_true((empty_slots.get("custom_promoted", []) as Array).is_empty(),
		"empty custom slots promoted a league")
	save.put_meta("cups_off", "Brazil,Argentina")
	save.put_meta("conmebol", "off")
	SimulationDetail.queue_competition(save, "BSA", "full")
	var upgraded: Dictionary = SimulationDetail.apply_rollover(
		season, fx.south_america_cycle(), [], 1, str(save.current_date()))
	assert_true(bool(upgraded.get("ok", false)), "the BSA upgrade refused")
	assert_eq(str(save.meta.get("cups_off", "")), "Argentina",
		"the upgrade kept the newly Full nation's cups off")
	assert_eq(str(save.meta.get("conmebol", "")), "on",
		"the upgrade did not switch CONMEBOL on")


func test_the_detail_rollover_scopes_custom_entries_and_skips_unplaced_hosts() -> void:
	var season = fx.world("detail_rollover_customs")
	assert_not_null(season, "the custom rollover world did not restore")
	var save = season.save
	var ch_club := str(fx.standings_ids(season, "CH")[0])
	var pl_club := str(fx.standings_ids(season, "PL")[0])
	save.put_meta(CustomClubLoadCheck.META_KEY, JSON.stringify([
		{"slot_id": ch_club, "club_name": ""},
		{"slot_id": pl_club, "club_name": "Full Host"}]))
	var unscoped: Dictionary = SimulationDetail.apply_rollover(
		season, "", ["PL"], 1, str(save.current_date()))
	assert_true(bool(unscoped.get("ok", false)), "an out-of-scope custom host refused")
	assert_true((unscoped.get("custom_promoted", []) as Array).is_empty(),
		"an out-of-scope custom host was promoted")
	assert_true(save.is_fast("CH"), "an out-of-scope custom host flipped CH")
	var promoted: Dictionary = SimulationDetail.apply_rollover(
		season, "", ["PL", "CH"], 1, str(save.current_date()))
	assert_true(bool(promoted.get("ok", false)), "the custom host upgrade refused")
	assert_true((promoted.get("custom_promoted", []) as Array).has("CH"),
		"a custom host with a blank label was not promoted")
	assert_true(save.is_full("CH"), "the custom host CH stayed Fast")


func test_the_detail_rollover_skips_a_custom_club_with_no_competition() -> void:
	var season = fx.world("detail_rollover_orphan")
	assert_not_null(season, "the orphan custom world did not restore")
	var save = season.save
	var orphan := str(fx.standings_ids(season, "BSA")[0])
	PLDatabase.execute("UPDATE club SET competition_id = '' WHERE id = ?;", [orphan])
	save.put_meta(CustomClubLoadCheck.META_KEY, JSON.stringify([
		{"slot_id": orphan, "club_name": "Orphan"}]))
	var result: Dictionary = SimulationDetail.apply_rollover(
		season, "", [], 1, str(save.current_date()))
	assert_true(bool(result.get("ok", false)), "an orphan custom club refused the rollover")
	assert_true((result.get("custom_promoted", []) as Array).is_empty(),
		"an orphan custom club promoted a league")


func test_an_upgrade_reports_a_club_without_a_squad_bootstrap() -> void:
	var season = fx.world("detail_missing_bootstrap")
	assert_not_null(season, "the missing-bootstrap world did not restore")
	var save = season.save
	var clubs: Array = fx.standings_ids(season, "BSA")
	var thinned := str(clubs[0])
	var gone: Array = fx.thin_club(thinned, 0, 0)
	assert_false(gone.is_empty(), "the thinned club kept its squad")
	SimulationDetail.queue_competition(save, "BSA", "full")
	var result: Dictionary = SimulationDetail.apply_rollover(
		season, fx.south_america_cycle(), [], 1, str(save.current_date()))
	assert_true(bool(result.get("ok", false)), "the thin-club upgrade refused")
	assert_true((result.get("missing_bootstrap", []) as Array).has(thinned),
		"a club without registration bootstrap was not reported")
