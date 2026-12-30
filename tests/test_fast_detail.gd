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


func test_the_schema_version_is_29_and_new_saves_default_full() -> void:
	var season = fx.restore("schema_defaults")
	assert_not_null(season, "the schema save did not restore")
	var info: Dictionary = fx.schema_info(season)
	assert_eq(str(info["db_version"]), "29", "the save did not stamp schema 29")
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


func test_a_v28_save_migrates_to_v29_with_full_defaults() -> void:
	var season = fx.restore("migrate_v28")
	assert_not_null(season, "the migration save did not restore")
	var reopened = fx.migrate_v28(season)
	assert_not_null(reopened, "a v28 save did not migrate")
	var info: Dictionary = fx.schema_info(reopened)
	assert_eq(str(info["db_version"]), "29", "the migration did not stamp schema 29")
	assert_true((info["columns"] as Dictionary).has("detail"),
		"the migration did not add detail")
	assert_true((info["columns"] as Dictionary).has("pending_detail"),
		"the migration did not add pending_detail")
	assert_eq(str(info["detail_pl"]), "full", "migrated rows did not default to full")
	assert_eq(str(info["detail_ch"]), "full", "a migrated fast row did not default to full")
	assert_eq(str(info["pending_pl"]), "", "migrated rows did not default pending empty")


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
	assert_eq(step_at, trace.find("contracts") + 1,
		"fast_replenish is not declared right after contracts")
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
	assert_eq(fx.new_players(club_id, 1).size(), 0,
		"planning wrote replacement players to the save")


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
