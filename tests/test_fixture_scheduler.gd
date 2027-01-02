extends GdToolsTest


var scratch := TestPristineSeasons.new()
const SEED := 9850
const SNAP_REAL := "fixture_scheduler_real"
const SNAP_GENERATED := "fixture_scheduler_generated"

var opened: Array = []


func before_all() -> void:
	FixturesConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	scratch.open(null, "fixture_scheduler_985")
	_mint(String(SNAP_REAL), "Real Calendar", "real", ["PL", "SA"])
	_mint(String(SNAP_GENERATED), "Generated Calendar", "generated", ["PL", "SA"])


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	scratch.release()
	FixturesConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true


func _mint(stem: String, name: String, mode: String, comps: Array) -> void:
	var built := TestPristineSeasons.create(name, mode, "fixture_days", SEED, comps, true, [], false)
	assert_not_null(built, "the %s season was not created" % name)
	scratch.mint(built, stem)
	if built.save != null:
		built.save.ensure_open()
	built.close()


func _season(snap: String):
	var season := scratch.restore(snap)
	assert_not_null(season, "%s was not restored" % snap)
	opened.append(season)
	return season


func _clashes() -> Array:
	return PLDatabase.rows(
		"SELECT kickoff, club_id, COUNT(*) AS n FROM ("
		+ "SELECT kickoff, home_club_id AS club_id FROM league_fixture "
		+ "WHERE status <> 'played' AND stage <> 'TIE' "
		+ "UNION ALL SELECT kickoff, away_club_id AS club_id FROM league_fixture "
		+ "WHERE status <> 'played' AND stage <> 'TIE') "
		+ "GROUP BY kickoff, club_id HAVING COUNT(*) > 1 ORDER BY kickoff, club_id;")


func _league_between(home: String, away: String) -> Dictionary:
	return PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'PL' AND stage = '' "
		+ "AND ((home_club_id = ? AND away_club_id = ?) OR (home_club_id = ? AND away_club_id = ?)) "
		+ "ORDER BY kickoff LIMIT 1;", [home, away, away, home])


func _row(fixture_id: String) -> Dictionary:
	return PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [fixture_id])


func test_playable_keeps_free_pending_league_fixtures() -> void:
	var season = _season(SNAP_REAL)
	var rows := PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE status <> 'played' AND stage = '' "
		+ "ORDER BY kickoff, id LIMIT 2;")
	assert_eq(rows.size(), 2, "the snapshot has no pending league fixtures to schedule")
	var kept := FixtureScheduler.playable(season.save, rows)
	assert_eq(kept.size(), 2, "playable dropped free pending league fixtures")


func test_the_real_calendar_boots_without_a_double_booking() -> void:
	var season = _season(SNAP_REAL)
	assert_eq(_clashes().size(), 0, "the real save booted with a club booked twice")
	var report := FixturesConstraints.scan("fixtures")
	assert_true(bool(report.get("ok", false)),
		"the real save failed C-FIX-02: %s" % JSON.stringify(report.get("breaches")))
	assert_true((FixtureScheduler.conflicts(season.save) as Array).is_empty(),
		"the scheduler still reports a conflict on a clean boot")
	assert_true((FixtureScheduler.errors(season.save) as Array).is_empty(),
		"the scheduler reports a fixed-vs-fixed calendar error on a clean boot")


func test_the_generated_calendar_boots_without_a_double_booking() -> void:
	var season = _season(SNAP_GENERATED)
	assert_eq(_clashes().size(), 0, "the generated save booted with a club booked twice")
	var report := FixturesConstraints.scan("fixtures")
	assert_true(bool(report.get("ok", false)),
		"the generated save failed C-FIX-02: %s" % JSON.stringify(report.get("breaches")))
	assert_true((FixtureScheduler.conflicts(season.save) as Array).is_empty(),
		"the scheduler still reports a conflict on a clean boot")


func test_a_supercup_date_is_reserved_and_the_league_game_yields() -> void:
	var season = _season(SNAP_REAL)
	var final := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'SCI' AND stage = 'F' LIMIT 1;")
	assert_false(final.is_empty(), "the Supercoppa did not install at boot")
	assert_eq(str(final["kickoff"]), "2027-01-06", "the fixed Supercoppa date moved")
	var field := [str(final["home_club_id"]), str(final["away_club_id"])]
	field.sort()
	assert_eq(field, ["ITA-INT1", "ITA-NAP1"], "the Supercoppa field drifted")
	for club in ["ITA-INT1", "ITA-NAP1"]:
		var booked := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE kickoff = '2027-01-06' "
			+ "AND competition_id = 'SA' AND stage = '' AND status <> 'played' "
			+ "AND (home_club_id = ? OR away_club_id = ?);", [club, club])
		assert_eq(int(booked["n"]), 0,
			"%s keeps a Serie A fixture on the Supercoppa date" % club)


func test_a_cup_draw_postpones_the_league_game_not_the_cup_tie() -> void:
	var season = _season(SNAP_REAL)
	var league := _league_between("ENG-FUL1", "ENG-CHE1")
	assert_false(league.is_empty(), "the seed lost Fulham v Chelsea")
	var original := str(league["kickoff"])
	var matchday := int(league["matchday"])
	var rule := LeagueCup.round_rule("EFLC", "R2")
	assert_eq(str(rule.get("date", "")), original,
		"the seed no longer dates the Carabao second round on the league game")
	LeagueTieStore.install_round("EFLC", "R2", 2, [{"home": "ENG-FUL1", "away": "ENG-CHE1"}],
		rule, "cup", season.save.season_index())
	var tie := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'EFLC' AND stage = 'R2' LIMIT 1;")
	assert_false(tie.is_empty(), "the cup tie did not install")
	assert_eq(str(tie["kickoff"]), original, "the fixed cup tie moved off its round date")
	var after := _league_between("ENG-FUL1", "ENG-CHE1")
	assert_true(str(after["kickoff"]) > original,
		"the league fixture did not yield to the cup tie")
	assert_eq(int(after["matchday"]), matchday, "the postponed league game lost its matchday")
	assert_true(CalendarArithmetic.weekday_of(CalendarArithmetic.days_from(str(after["kickoff"])))
		in FixtureScheduler.MIDWEEK, "the postponed game did not land on a midweek")
	assert_eq(_clashes().size(), 0, "the cup draw double-booked a club")
	assert_true(bool(FixturesConstraints.scan("fixtures").get("ok", false)),
		"the cup draw left C-FIX-02 red")


func test_a_uefa_league_phase_install_never_double_books() -> void:
	var season = _season(SNAP_GENERATED)
	assert_eq(_clashes().size(), 0, "the UEFA install double-booked a club")
	assert_true((FixtureScheduler.conflicts(season.save) as Array).is_empty(),
		"the UEFA install left a conflict")


func test_the_clock_never_plays_a_club_twice() -> void:
	var season = _season(SNAP_REAL)
	assert_eq(_clashes().size(), 0, "the calendar double-booked a club before the clock moved")
	var dates: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT substr(kickoff, 1, 10) AS day FROM league_fixture "
			+ "WHERE status <> 'played' AND stage <> '' AND kickoff < '2026-11-01' "
			+ "ORDER BY day;"):
		dates.append(str(row["day"]))
	assert_gte(dates.size(), 1, "the calendar installed no cup night before November")
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
		+ "WHERE status <> 'played' AND IFNULL(stage, '') = '' AND kickoff < '2026-11-01';")
	season.record.standings.recompute()
	PLDatabase.transaction("COMMIT;")
	for day in dates:
		season.save.set_date(str(day))
		season.save.reload()
		TestSeasonMint.fast_advance(season)
		assert_eq(_clashes().size(), 0,
			"a club was booked twice on %s" % season.save.current_date())


func test_the_clock_crosses_a_supercup_date_without_a_double_booking() -> void:
	var season = _season(SNAP_REAL)
	season.save.set_date("2027-01-05")
	season.save.reload()
	assert_eq(season.save.current_date(), "2027-01-05", "the date was not moved")
	TestSeasonMint.fast_advance(season)
	assert_eq(_clashes().size(), 0, "the Supercoppa date ran two fixtures for one club")
	var final := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'SCI' AND stage = 'F' LIMIT 1;")
	assert_eq(str(final.get("kickoff", "")), "2027-01-06", "the Supercoppa date moved")


func test_the_scheduler_is_deterministic_for_one_save() -> void:
	var first = _season(SNAP_REAL)
	var before := _league_dates()
	first.close()
	var second = _season(SNAP_REAL)
	assert_eq(before, _league_dates(), "the same save repaired to different dates")
	second.close()


func _league_dates() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id, kickoff FROM league_fixture WHERE competition_id IN ('PL', 'SA') "
			+ "AND stage = '' ORDER BY id;"):
		out.append("%s:%s" % [row["id"], row["kickoff"]])
	return out


func test_every_install_after_a_draw_leaves_no_collision() -> void:
	var season = _season(SNAP_GENERATED)
	var drawn := 0
	for row in PLDatabase.rows(
			"SELECT DISTINCT competition_id FROM league_fixture WHERE stage <> '';"):
		var competition_id := str(row["competition_id"])
		if not LeagueCup.is_cup(competition_id):
			continue
		var stage := LeagueCup.next_round(competition_id,
			str(PLDatabase.row(
				"SELECT stage FROM league_fixture WHERE competition_id = ? AND stage <> '' "
				+ "ORDER BY kickoff DESC LIMIT 1;", [competition_id]).get("stage", "")))
		if stage == "" or LeagueCup.has_round(competition_id, stage):
			continue
		var pool: Array = LeagueCup.entrants(competition_id, stage)
		if pool.size() < 2:
			continue
		if LeagueCupState.draw_round(season, competition_id, stage, pool):
			drawn += 1
		assert_eq(_clashes().size(), 0,
			"the %s %s draw double-booked a club" % [competition_id, stage])
	assert_gte(drawn, 1, "the install probe drew no cup round")


func test_played_results_are_left_alone_by_the_repair() -> void:
	var season = _season(SNAP_REAL)
	var played := PLDatabase.rows(
		"SELECT id, kickoff FROM league_fixture WHERE stage = '' ORDER BY id LIMIT 8;")
	assert_true(played.size() > 0, "the real save restored no fixtures")
	for row in played:
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played' WHERE id = ?;", [str(row["id"])])
	var before := {}
	for row in played:
		before[str(row["id"])] = str(row["kickoff"])
	var live := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE status <> 'played' AND stage = '' LIMIT 1;")
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, stage) SELECT 'plant-clash', 'PL', 999, "
		+ "kickoff, '', home_club_id, away_club_id, 'pending', '' "
		+ "FROM league_fixture WHERE id = ?;", [str(live["id"])])
	FixtureScheduler.apply(season.save)
	for row in PLDatabase.rows("SELECT id, kickoff FROM league_fixture WHERE status = 'played';"):
		var id := str(row["id"])
		if before.has(id):
			assert_eq(str(row["kickoff"]), str(before[id]), "the repair moved a played fixture")
	PLDatabase.execute("DELETE FROM league_fixture WHERE id = 'plant-clash';")


func test_a_conflict_shows_on_the_hub_caption() -> void:
	var season = _season(SNAP_GENERATED)
	var clean := season.state()
	assert_eq(str(clean.get("schedule_notice", "")), "",
		"a clean save painted a schedule notice")
	var live := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'PL' AND stage = '' "
		+ "AND status <> 'played' ORDER BY kickoff LIMIT 1;")
	var rules: Dictionary = season.save.rules_for("PL").duplicate(true)
	rules["season_end"] = str(live["kickoff"])
	LeagueRules.write("PL", rules)
	season.save.reload()
	season.save.set_date(str(live["kickoff"]))
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, stage, leg) VALUES ('notice-cup', 'FAC', 901, ?, "
		+ "'', ?, 'ITA-INT1', 'pending', 'R9', 1);",
		[str(live["kickoff"]), str(live["home_club_id"])])
	FixtureScheduler.apply(season.save)
	var state := season.state()
	assert_true(str(state.get("schedule_notice", "")).begins_with("SCHEDULE CONFLICT"),
		"the hub did not name the schedule conflict: %s" % state.get("schedule_notice"))
	assert_true(str(state.get("schedule_notice", "")).length() > len("SCHEDULE CONFLICT"),
		"the notice does not name the double-booked club or the date")
	assert_eq((state.get("schedule_conflicts", []) as Array).size() >= 1, true,
		"the state did not expose the conflict rows")
	assert_true(LeagueSheet.hub_caption(state).begins_with("SCHEDULE CONFLICT"),
		"the hub caption did not carry the notice")
	PLDatabase.execute("DELETE FROM league_fixture WHERE id = 'notice-cup';")
	season.save.put_meta(FixtureScheduler.CONFLICT_KEY, "[]")
	season.save.put_meta(FixtureScheduler.ERROR_KEY, "[]")


func test_an_exhausted_window_reports_a_conflict_and_moves_nothing() -> void:
	var season = _season(SNAP_GENERATED)
	var last := PLDatabase.row(
		"SELECT MAX(kickoff) AS d FROM league_fixture WHERE competition_id = 'PL' "
		+ "AND stage = '' AND status <> 'played';")
	var date := str(last.get("d", ""))
	assert_true(date != "", "the generated save holds no league fixture")
	var league := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'PL' AND kickoff = ? "
		+ "AND stage = '' AND status <> 'played' ORDER BY id LIMIT 1;", [date])
	assert_false(league.is_empty(), "the final matchday holds no league fixture")
	var rules: Dictionary = season.save.rules_for("PL").duplicate(true)
	rules["season_end"] = date
	LeagueRules.write("PL", rules)
	season.save.reload()
	season.save.set_date(date)
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, stage, leg) VALUES ('late-cup', 'FAC', 900, ?, "
		+ "'', ?, 'ITA-INT1', 'pending', 'R9', 1);", [date, str(league["home_club_id"])])
	var out := FixtureScheduler.apply(season.save)
	assert_false(bool(out.get("ok", true)),
		"a schedule with no free date still reported clean")
	assert_true((out.get("conflicts", []) as Array).size() >= 1,
		"the exhausted window named no conflict")
	assert_false(str(season.save.meta.get(FixtureScheduler.CONFLICT_KEY, "")) in ["", "[]"],
		"the conflict was not recorded on the save")
	assert_eq(str(_row("late-cup").get("kickoff", "")), date,
		"a fixed cup tie moved instead of the league game yielding")
	assert_eq(str(_row(str(league["id"])).get("kickoff", "")), date,
		"the league game moved past the end of its window")
	PLDatabase.execute("DELETE FROM league_fixture WHERE id = 'late-cup';")
	season.save.put_meta(FixtureScheduler.CONFLICT_KEY, "[]")
	season.save.put_meta(FixtureScheduler.ERROR_KEY, "[]")


func test_two_staged_ties_colliding_postpone_one_tie() -> void:
	var season = _season(SNAP_GENERATED)
	var club := "ENG-FUL1"
	var start := str(season.save.current_date())
	var date := ""
	for offset in range(1, 60):
		var candidate := FixtureCalendar.add_days(start, offset)
		if candidate >= "2027-02-01":
			break
		var booked := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE status <> 'played' "
			+ "AND stage <> 'TIE' AND kickoff = ? AND (home_club_id = ? OR away_club_id = ?);",
			[candidate, club, club])
		if int(booked.get("n", 0)) == 0:
			date = candidate
			break
	assert_ne(date, "", "the save has no free date for a staged collision")
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, stage, leg) VALUES ('stage-a', 'FAC', 900, ?, "
		+ "'', ?, 'ENG-CHE1', 'pending', 'R9', 1);", [date, club])
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, stage, leg) VALUES ('stage-b', 'EFLC', 900, ?, "
		+ "'', ?, 'ENG-TOT1', 'pending', 'R10', 1);", [date, club])
	var out := FixtureScheduler.apply(season.save)
	assert_true(bool(out.get("ok", false)),
		"two staged ties on one date did not resolve: %s" % JSON.stringify(out))
	assert_eq(_clashes().size(), 0, "two staged ties double-booked a club")
	assert_eq(str(_row("stage-a").get("kickoff", "")), date,
		"the first staged tie moved instead of the later one yielding")
	var moved := str(_row("stage-b").get("kickoff", ""))
	assert_ne(moved, date, "the later staged tie did not yield off the collision date")
	assert_true(moved > date, "the postponed staged tie moved backward to %s" % moved)
	assert_true((out.get("moved", []) as Array).size() >= 1,
		"the scheduler did not record the staged tie move")
	PLDatabase.execute("DELETE FROM league_fixture WHERE id IN ('stage-a', 'stage-b');")
	season.save.put_meta(FixtureScheduler.CONFLICT_KEY, "[]")
	season.save.put_meta(FixtureScheduler.ERROR_KEY, "[]")


func test_a_staged_tie_yields_backward_when_the_league_final_day_cannot_move() -> void:
	var season = _season(SNAP_GENERATED)
	var last := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'PL' AND stage = '' "
		+ "AND status <> 'played' ORDER BY kickoff DESC, id LIMIT 1;")
	assert_false(last.is_empty(), "the generated save holds no final Premier League day")
	var date := str(last["kickoff"])
	var club := str(last["home_club_id"])
	var other := "ENG-TOT1" if club != "ENG-TOT1" else "ENG-CHE1"
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, stage, leg) VALUES ('late-final', 'FAC', 999, ?, "
		+ "'', ?, ?, 'pending', 'R9', 1);", [date, club, other])
	var out := FixtureScheduler.apply(season.save)
	assert_true(bool(out.get("ok", false)),
		"the staged tie collision did not resolve: %s" % JSON.stringify(out))
	assert_eq(_clashes().size(), 0, "the final league day double-booked a club")
	assert_eq(str(_row(str(last["id"])).get("kickoff", "")), date,
		"the league final fixture moved instead of the staged tie yielding")
	var moved := str(_row("late-final").get("kickoff", ""))
	assert_ne(moved, date, "the staged tie did not yield off the league final day")
	assert_true(moved < date, "the staged tie moved forward to %s instead of backward" % moved)
	PLDatabase.execute("DELETE FROM league_fixture WHERE id = 'late-final';")
	season.save.put_meta(FixtureScheduler.CONFLICT_KEY, "[]")
	season.save.put_meta(FixtureScheduler.ERROR_KEY, "[]")


func test_a_collision_free_install_is_flagged_only_when_new_fixtures_double_book() -> void:
	var season = _season(SNAP_GENERATED)
	var one := {"id": "new-a", "competition_id": "FAC", "kickoff": "2026-09-15",
		"home_club_id": "TEST-A1", "away_club_id": "TEST-A2", "stage": "R9"}
	var two := {"id": "new-b", "competition_id": "EFLC", "kickoff": "2026-09-15",
		"home_club_id": "TEST-A1", "away_club_id": "TEST-B2", "stage": "R10"}
	assert_true(FixtureScheduler.installed_conflicts(season.save, [one, two]),
		"two installed ties double-booking a club were not flagged")
	var three := {"id": "new-c", "competition_id": "EFLC", "kickoff": "2026-09-15",
		"home_club_id": "TEST-B1", "away_club_id": "TEST-C2", "stage": "R10"}
	assert_false(FixtureScheduler.installed_conflicts(season.save, [one, three]),
		"a collision-free install was flagged as conflicting")


func test_deferred_settlement_batches_apply_until_the_batch_ends() -> void:
	var season = _season(SNAP_GENERATED)
	var before := FixtureScheduler.apply_calls
	FixtureScheduler.defer_begin()
	FixtureScheduler.settle(season.save)
	assert_eq(FixtureScheduler.apply_calls, before,
		"deferred settle ran apply inside the batch")
	FixtureScheduler.defer_end(season.save)
	assert_eq(FixtureScheduler.apply_calls, before + 1,
		"deferred settle did not run apply at the batch end")


func test_defer_holds_one_repair_until_the_outermost_end() -> void:
	var season = _season(SNAP_GENERATED)
	var previous_defer := PLDatabase.defer_schedule
	PLDatabase.defer_schedule = false
	FixtureScheduler.defer_depth = 0
	FixtureScheduler.defer_pending = false
	var before := FixtureScheduler.apply_calls
	FixtureScheduler.defer_begin()
	FixtureScheduler.defer_begin()
	FixtureScheduler.settle(season.save)
	assert_true(FixtureScheduler.defer_pending, "a nested settle did not defer the repair")
	assert_eq(FixtureScheduler.defer_depth, 2, "the nested defer depth drifted")
	FixtureScheduler.defer_end(season.save)
	assert_eq(FixtureScheduler.defer_depth, 1, "the first defer_end did not pop one level")
	assert_true(FixtureScheduler.defer_pending, "the inner defer_end ran the repair early")
	FixtureScheduler.defer_end(season.save)
	assert_eq(FixtureScheduler.defer_depth, 0, "the outer defer_end left the depth open")
	assert_false(FixtureScheduler.defer_pending, "the outer defer_end left the repair pending")
	assert_gt(FixtureScheduler.apply_calls, before, "the outer defer_end did not repair once")
	FixtureScheduler.defer_end(season.save)
	assert_eq(FixtureScheduler.defer_depth, 0, "an extra defer_end went negative")
	PLDatabase.defer_schedule = previous_defer


func test_reconcile_installed_guards_and_skips_blank_rows() -> void:
	var season = _season(SNAP_GENERATED)
	var previous_defer := PLDatabase.defer_schedule
	PLDatabase.defer_schedule = true
	FixtureScheduler.reconcile_installed(season.save, [{"kickoff": "2027-01-02",
		"home_club_id": "ENG-ARS1", "away_club_id": "ENG-FUL1"}])
	PLDatabase.defer_schedule = previous_defer
	FixtureScheduler.reconcile_installed(null, [{"kickoff": "2027-01-02"}])
	FixtureScheduler.reconcile_installed(season.save, [])
	FixtureScheduler.reconcile_installed(season.save, [
		{"kickoff": "", "home_club_id": "ENG-ARS1", "away_club_id": "ENG-FUL1"},
		{"kickoff": "2027-01-02", "home_club_id": "", "away_club_id": "ENG-FUL1"},
		{"kickoff": "2027-01-02", "home_club_id": "ENG-ARS1", "away_club_id": ""}])
	assert_eq(_clashes().size(), 0, "the guard calls changed the calendar")


func test_reconcile_installed_moves_a_league_clash_off_a_reserved_supercup_date() -> void:
	var season = _season(SNAP_REAL)
	var final := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'SCI' AND stage = 'F' LIMIT 1;")
	assert_false(final.is_empty(), "the Supercoppa is missing from the real snapshot")
	var reserved_date := str(final["kickoff"])
	assert_eq(reserved_date, "2027-01-06", "the Supercoppa date changed")
	var home := str(final["home_club_id"])
	var away := "ENG-ARS1"
	var after := CalendarArithmetic.add_days(reserved_date, -1)
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, stage) VALUES ('plant-clash-reconcile', "
		+ "'PL', 999, ?, '', ?, ?, 'pending', '');", [after, home, away])
	var original: Dictionary = season.save.rules_for("PL").duplicate(true)
	var open_rules := original.duplicate(true)
	open_rules.erase("winter_break")
	season.save.rules_by["PL"] = open_rules
	FixtureScheduler.reconcile_installed(season.save, [
		{"id": "plant-cup", "kickoff": after, "home_club_id": home, "away_club_id": away}])
	var moved := _row("plant-clash-reconcile")
	assert_true(str(moved.get("kickoff", "")) > after,
		"the clashing league fixture stayed on the Supercoppa window")
	assert_true(str(moved.get("kickoff", "")) != reserved_date,
		"the league fixture moved onto the reserved Supercoppa date")
	season.save.rules_by["PL"] = original
	PLDatabase.execute("DELETE FROM league_fixture WHERE id = 'plant-clash-reconcile';")


func test_reconcile_installed_leaves_a_competition_without_a_season_end() -> void:
	var season = _season(SNAP_GENERATED)
	var after := "2027-01-05"
	var home := "ENG-ARS1"
	var away := "ENG-FUL1"
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, stage) VALUES ('plant-noend', 'PL', 999, ?, "
		+ "'', ?, ?, 'pending', '');", [after, home, away])
	var had: bool = season.save.rules_by.has("PL")
	var original: Dictionary = season.save.rules_for("PL").duplicate(true)
	var bare := original.duplicate(true)
	bare["season_end"] = ""
	season.save.rules_by["PL"] = bare
	FixtureScheduler.reconcile_installed(season.save, [
		{"kickoff": after, "home_club_id": home, "away_club_id": away}])
	assert_eq(str(_row("plant-noend").get("kickoff", "")), after,
		"a league fixture moved without a season end")
	if had:
		season.save.rules_by["PL"] = original
	else:
		season.save.rules_by.erase("PL")
	PLDatabase.execute("DELETE FROM league_fixture WHERE id = 'plant-noend';")


func test_reconcile_installed_gives_up_when_the_window_is_blocked() -> void:
	var season = _season(SNAP_GENERATED)
	var after := "2026-11-07"
	var live := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'PL' AND stage = '' "
		+ "AND status <> 'played' ORDER BY kickoff LIMIT 1;")
	assert_false(live.is_empty(), "the generated snapshot has no live league fixture")
	var home := str(live["home_club_id"])
	var away := str(live["away_club_id"])
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, stage) VALUES ('plant-blocked', 'PL', 998, ?, "
		+ "'', ?, ?, 'pending', '');", [after, home, away])
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, stage) VALUES ('plant-block-9', 'PL', 997, "
		+ "'2026-11-09', '', ?, ?, 'pending', '');", [home, away])
	PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
		+ "home_club_id, away_club_id, status, stage) VALUES ('plant-block-10', 'PL', 996, "
		+ "'2026-11-10', '', ?, ?, 'pending', '');", [home, away])
	var had: bool = season.save.rules_by.has("PL")
	var original: Dictionary = season.save.rules_for("PL").duplicate(true)
	var blocked := original.duplicate(true)
	blocked["season_start"] = "2026-08-15"
	blocked["season_end"] = "2026-11-10"
	blocked["winter_break"] = {"from": "2026-11-08", "to": "2026-11-08"}
	season.save.rules_by["PL"] = blocked
	FixtureScheduler.reconcile_installed(season.save, [
		{"kickoff": after, "home_club_id": home, "away_club_id": away}])
	assert_eq(str(_row("plant-blocked").get("kickoff", "")), after,
		"a league fixture moved into a fully blocked window")
	if had:
		season.save.rules_by["PL"] = original
	else:
		season.save.rules_by.erase("PL")
	PLDatabase.execute("DELETE FROM league_fixture WHERE id = 'plant-blocked';")
	PLDatabase.execute("DELETE FROM league_fixture WHERE id = 'plant-block-9';")
	PLDatabase.execute("DELETE FROM league_fixture WHERE id = 'plant-block-10';")
