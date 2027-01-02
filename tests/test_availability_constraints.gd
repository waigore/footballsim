extends GdToolsTest


var scratch := TestPristineSeasons.new()
const PLANT_PATH := "res://data/availability_plants.json"
const SEED := 6670
const COMP := "PL"
const CUP := "FAC"
const COMPETITIONS := ["PL", "CH", "BL"]
const ITERATIONS := 30

var opened: Array = []
var pristine_ready := false
var keeping := ""


func before_all() -> void:
	AvailabilityConstraints.assert_on_breach = false
	scratch.open(null, "test_availability_constraints")
	var built := TestPristineSeasons.create("_availability_pristine", "generated", "fixture_days", SEED,
		COMPETITIONS, false)
	scratch.mint(built, "test_availability_constraints")
	assert_not_null(built, "the availability pristine season was not created")
	built.close()
	pristine_ready = true


func after_all() -> void:
	AvailabilityConstraints.assert_on_breach = true
	AvailabilityConstraints.audit_enabled = false
	for season in opened:
		season.close()
	opened.clear()
	scratch.release()


func _clean() -> void:
	scratch.clean()


func _fresh(name: String):
	if name == keeping and TestPristineSeasons.active() != null:
		return TestPristineSeasons.active()
	assert_true(pristine_ready, "the availability pristine season was never snapped")
	var season := scratch.restore(scratch.name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func before_each() -> void:
	keeping = ""


func _keep(name: String):
	keeping = name
	return _fresh(name)


func _club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY name LIMIT 1;",
		[COMP]).get("id", ""))


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _player_ids(rows: Array) -> Array:
	var out: Array = []
	for row in rows:
		out.append(str((row as Dictionary).get("player_id", "")))
	return out


func _bench_player(club: String, role: String = "") -> String:
	var sql := "SELECT id FROM player WHERE club_id = ? AND squad = 'bench'"
	var bindings: Array = [club]
	if role != "":
		sql += " AND role = ?"
		bindings.append(role)
	sql += " ORDER BY ord LIMIT 1;"
	return str(PLDatabase.row(sql, bindings).get("id", ""))


func _absence_rows(club: String) -> Array:
	return PLDatabase.rows(
		"SELECT player_id, competition_id, kind, grade, days_left, matches_left "
		+ "FROM league_absence WHERE club_id = ? ORDER BY player_id, competition_id;", [club])


func test_the_clean_registry_reads_fourteen_predicates_with_no_deferral() -> void:
	var counts := AvailabilityConstraints.registry_counts()
	assert_eq(int(counts["total"]), 14, "the registry should hold fourteen predicates")
	assert_eq(int(counts["checked"]), 14, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(AvailabilityConstraints.checked_ids().size(), 14,
		"every tiered predicate needs a check")


func test_every_scope_is_green_on_a_clean_season() -> void:
	var season = _fresh("clean")
	var club := _club()
	for scope in AvailabilityConstraints.SCOPES:
		var report := AvailabilityConstraints.scan(str(scope), club)
		assert_true(bool(report.get("ok", false)),
			"the clean %s scan reported %s" % [str(scope), JSON.stringify(report.get("breaches"))])
		assert_eq(int(report.get("checked", 0)), 14, "the %s scan did not run every predicate"
			% str(scope))


func test_a_suspension_is_scoped_to_its_competition() -> void:
	var season = _fresh("ban_scope")
	var club := _club()
	var league := SeasonAvailability.league_of(club)
	var player := _bench_player(club)
	assert_true(player != "", "the squad has no bench player")
	assert_true(SeasonAvailability.suspend(player, club, 2, "red", "2026-08-15", "FAC"),
		"the cup ban did not land")
	PLDatabase.invalidate_caches()
	assert_true(SeasonAvailability.unavailable(club, "FAC").has(player),
		"the cup ban does not apply in the cup")
	assert_false(SeasonAvailability.unavailable(club, league).has(player),
		"a cup ban emptied the league XI")
	var report := AvailabilityConstraints.scan("ban", club)
	assert_true(bool(report.get("ok", false)),
		"a scoped cup ban reported %s" % JSON.stringify(report.get("breaches")))


func test_an_injury_applies_in_every_competition() -> void:
	var season = _keep("injury_scope")
	var club := _club()
	var player := _bench_player(club)
	assert_true(player != "", "the squad has no bench player")
	SeasonAvailability.injure(player, club, "2026-08-15", "knock", 7, 1.0)
	PLDatabase.invalidate_caches()
	for cid in [SeasonAvailability.league_of(club), "FAC", "UCL"]:
		assert_true(SeasonAvailability.unavailable(club, str(cid)).has(player),
			"an injury did not apply in %s" % str(cid))
	var report := AvailabilityConstraints.scan("injury", club)
	assert_true(bool(report.get("ok", false)),
		"a body-wide injury reported %s" % JSON.stringify(report.get("breaches")))


func test_the_out_list_lists_only_the_rows_that_apply() -> void:
	var season = _fresh("out")
	var club := _club()
	var league := SeasonAvailability.league_of(club)
	var cup_player := _bench_player(club)
	var league_player := _bench_player(club, "ST")
	if league_player == cup_player:
		league_player = _bench_player(club, "CB")
	assert_true(cup_player != "" and league_player != "" and cup_player != league_player,
		"the squad needs two distinct bench players")
	SeasonAvailability.suspend(cup_player, club, 1, "red", "2026-08-15", "FAC")
	SeasonAvailability.suspend(league_player, club, 1, "red", "2026-08-15", league)
	PLDatabase.invalidate_caches()
	var league_out := _player_ids(SeasonAvailability.absences(club, league))
	assert_true(league_out.has(league_player), "the league OUT list misses the league ban")
	assert_false(league_out.has(cup_player), "the league OUT list shows a cup ban")
	var cup_out := _player_ids(SeasonAvailability.absences(club, "FAC"))
	assert_true(cup_out.has(cup_player), "the cup OUT list misses the cup ban")
	assert_false(cup_out.has(league_player), "the cup OUT list shows a league ban")
	var report := AvailabilityConstraints.scan("out", club)
	assert_true(bool(report.get("ok", false)),
		"the OUT parity check reported %s" % JSON.stringify(report.get("breaches")))


func test_auto_and_watch_settle_the_same_events_into_the_same_rows() -> void:
	var watch_season = _fresh("parity_watch")
	var home_club := _club()
	var away_club := _other_club()
	var team := PLRepositoryCatalogue.shared().team(home_club)
	var starters: Array = team["starters"]
	assert_gte(starters.size(), 2, "the club needs two starters")
	var hurt_id := str((starters[0] as Dictionary).get("id", ""))
	var booked_id := str((starters[1] as Dictionary).get("id", ""))
	assert_true(hurt_id != "" and booked_id != "" and hurt_id != booked_id,
		"the squad needs two distinct starters")
	LeagueSettle.watch_facts(watch_season.record, [
		{
			"club_id": home_club,
			"players": [
				{"player_id": hurt_id, "injured": true},
				{"player_id": booked_id, "yellow": 2},
			],
		},
		{"club_id": away_club, "players": []},
	], int(watch_season.rng.seed), "2026-08-15", 1, COMP)
	var date := "2026-08-15"
	PLDatabase.invalidate_caches()
	var watch_rows := _absence_rows(home_club)
	var auto_season = _fresh("parity_auto")
	var home_xi := [{"id": hurt_id}, {"id": booked_id}]
	var events := [
		{"kind": "injury", "player_id": hurt_id, "club_id": home_club},
		{"kind": "yellow", "player_id": booked_id, "club_id": home_club},
		{"kind": "yellow", "player_id": booked_id, "club_id": home_club},
	]
	LeagueSettle.auto(auto_season.record, "fx-parity", home_club, away_club, home_xi, [], events,
		int(auto_season.rng.seed), date, 1, COMP)
	PLDatabase.invalidate_caches()
	var auto_rows := _absence_rows(home_club)
	assert_eq(auto_rows, watch_rows, "AUTO and WATCH settled the same events differently")
	var kinds := {}
	for row in auto_rows:
		kinds[str(row.get("player_id", ""))] = str(row.get("kind", ""))
	assert_eq(str(kinds.get(hurt_id, "")), "injury", "the parity probe did not settle the knock")
	assert_eq(str(kinds.get(booked_id, "")), "suspension",
		"the parity probe did not settle the second yellow")


func _other_club() -> String:
	var first := _club()
	for id in PLRepositoryCatalogue.shared().club_ids(COMP):
		if str(id) != first:
			return str(id)
	return ""


func test_the_boundary_keeps_bans_and_injuries_and_clears_discipline() -> void:
	var season = _keep("boundary")
	var club := _club()
	var banned := _bench_player(club)
	var hurt := _bench_player(club, "ST")
	if hurt == banned:
		hurt = _bench_player(club, "CB")
	assert_true(banned != "" and hurt != "" and banned != hurt,
		"the squad needs two distinct bench players")
	SeasonAvailability.suspend(banned, club, 2, "red", "2026-08-15", COMP)
	SeasonAvailability.injure(hurt, club, "2026-08-15", "knock", 7, 1.0)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_discipline (player_id, competition_id, club_id, yellows, "
		+ "yellow_mark) VALUES (?, ?, ?, 5, 0);", [banned, COMP, club])
	assert_true(SeasonArchive.clear_live(season), "the boundary did not run")
	PLDatabase.invalidate_caches()
	var report := AvailabilityConstraints.scan("boundary")
	assert_true(bool(report.get("ok", false)),
		"the boundary reported %s" % JSON.stringify(report.get("breaches")))
	var kinds := {}
	var left := {}
	var days := {}
	for row in _absence_rows(club):
		kinds[str(row.get("player_id", ""))] = str(row.get("kind", ""))
		left[str(row.get("player_id", ""))] = int(row.get("matches_left", 0))
		days[str(row.get("player_id", ""))] = int(row.get("days_left", 0))
	assert_eq(str(kinds.get(banned, "")), "suspension", "the suspension did not survive")
	assert_eq(int(left.get(banned, 0)), 2, "the suspension lost its matches")
	assert_eq(str(kinds.get(hurt, "")), "injury", "the injury was wiped at the boundary")
	assert_eq(int(days.get(hurt, 0)), 7, "the injury lost its remaining days")
	assert_eq(int(PLDatabase.row("SELECT COUNT(*) AS n FROM league_discipline;").get("n", 0)), 0,
		"the discipline tally survived the boundary")


func test_the_boundary_oracle_faults_a_wiped_injury_and_passes_a_carried_one() -> void:
	var season = _fresh("boundary_oracle")
	var club := _club()
	var hurt := _bench_player(club)
	assert_true(hurt != "", "the squad has no bench player")
	var today := str(season.save.current_date())
	SeasonAvailability.injure(hurt, club, today, "muscle", 30, 1.0)
	AvailabilityBoundarySnapshot.snapshot_boundary_prior(season)
	PLDatabase.invalidate_caches()
	var clean := _ids(AvailabilityConstraints.scan("boundary"))
	assert_false(clean.has(AvailabilityConstraints.ID_BOUNDARY),
		"a carried injury was reported before any wipe (%s)" % str(clean))
	PLDatabase.execute(
		"DELETE FROM league_absence WHERE player_id = ? AND kind = 'injury';", [hurt])
	PLDatabase.invalidate_caches()
	var wiped := _ids(AvailabilityConstraints.scan("boundary"))
	assert_true(wiped.has(AvailabilityConstraints.ID_BOUNDARY),
		"a wiped open injury slipped past the boundary oracle (%s)" % str(wiped))


func test_the_carried_boundary_skips_finished_departed_and_stale_rows() -> void:
	var season = _keep("boundary_carry")
	var club := _club()
	var carried := _bench_player(club)
	var stale := _bench_player(club, "ST")
	var migrated := _bench_player(club, "CB")
	if stale == carried:
		stale = _bench_player(club, "LW")
	if migrated == carried or migrated == stale:
		migrated = _bench_player(club, "RW")
	assert_true(carried != "" and stale != "" and migrated != "",
		"the squad needs three distinct bench players")
	var today := str(season.save.current_date())
	var snapshot := {
		"date": CalendarArithmetic.add_days(today, -5),
		"injuries": {
			carried: {"days": 20, "rate": 1.0, "club": club},
			stale: {"days": 20, "rate": 1.0, "club": club},
			migrated: {"days": 20, "rate": 1.0, "club": club},
			"GHOST": {"days": 20, "rate": 1.0, "club": club},
			"FIT": {"days": 3, "rate": 1.0, "club": club},
		},
	}
	season.save.put_meta(AvailabilityBoundarySnapshot.BOUNDARY_KEY, JSON.stringify(snapshot))
	SeasonAvailability.injure(carried, club, today, "muscle", 15, 1.0)
	SeasonAvailability.injure(stale, club, today, "muscle", 18, 1.0)
	SeasonAvailability.injure(migrated, club, today, "muscle", 15, 1.0)
	PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [_other_club(), migrated])
	PLDatabase.invalidate_caches()
	var report := AvailabilityConstraints.scan("boundary")
	var ids := _ids(report)
	assert_true(ids.has(AvailabilityConstraints.ID_BOUNDARY),
		"the mismatched carried injury was not reported (%s)" % str(ids))
	var details := ""
	for item in report.get("breaches", []):
		if str(item.get("id", "")) == AvailabilityConstraints.ID_BOUNDARY:
			details += str(item.get("detail", ""))
	assert_true(details.contains(stale), "the stale-day carried injury was not named")
	assert_false(details.contains(carried), "a matching carried injury was reported")
	assert_false(details.contains(migrated), "a departed player's injury was reported")
	assert_false(details.contains("GHOST"), "a ghost player's injury was reported")
	assert_false(details.contains("FIT"), "a finished injury was reported")


func test_the_boundary_snapshot_owner_reports_nothing_without_a_live_season() -> void:
	var season = _keep("boundary_owner")
	TestPristineSeasons.set_active(null)
	assert_eq(AvailabilityBoundarySnapshot.carried_breaches(), [],
		"a carried boundary read without a live season")
	TestPristineSeasons.set_active(season)
	assert_false(AvailabilityBoundarySnapshot.still_rostered("GHOST", ""),
		"a ghost player was treated as rostered")
	var club := _club()
	var player := _bench_player(club)
	assert_true(player != "", "the squad has no bench player")
	assert_true(AvailabilityBoundarySnapshot.still_rostered(player, ""),
		"a rostered player was dropped by an empty club filter")
	assert_true(AvailabilityBoundarySnapshot.still_rostered(player, club),
		"a rostered player was dropped by his own club filter")


func test_the_carried_boundary_guards_a_missing_season_and_a_dateless_snapshot() -> void:
	AvailabilityBoundarySnapshot.snapshot_boundary_prior(null)
	var season = _keep("boundary_guards")
	var club := _club()
	var hurt := _bench_player(club)
	assert_true(hurt != "", "the squad has no bench player")
	SeasonAvailability.injure(hurt, club, str(season.save.current_date()), "muscle", 15, 1.0)
	season.save.put_meta(AvailabilityBoundarySnapshot.BOUNDARY_KEY, JSON.stringify({
		"date": "", "injuries": {hurt: {"days": 15, "rate": 1.0, "club": club}}}))
	PLDatabase.invalidate_caches()
	var report := AvailabilityConstraints.scan("boundary")
	assert_true(bool(report.get("ok", false)),
		"a dateless snapshot with a matching row reported %s"
		% JSON.stringify(report.get("breaches")))
	season.save.put_meta(AvailabilityBoundarySnapshot.BOUNDARY_KEY, "")
	TestPristineSeasons.set_active(null)
	assert_true(bool(AvailabilityConstraints.scan("boundary").get("ok", false)),
		"the boundary scan reported without a live season")
	TestPristineSeasons.set_active(season)


func test_a_heal_tick_refreshes_the_return_date_and_clears_the_row() -> void:
	var season = _fresh("heal_tick")
	var club := _club()
	var player := _bench_player(club)
	var today := str(season.save.current_date())
	assert_true(player != "" and today != "", "the save needs a bench player and a date")
	SeasonAvailability.injure(player, club, today, "knock", 6, 1.0)
	var after_three := CalendarArithmetic.add_days(today, 3)
	SeasonAvailability.day_tick(today, after_three)
	season.save.set_date(after_three)
	var report := AvailabilityConstraints.scan("heal")
	assert_true(bool(report.get("ok", false)),
		"the mid-recovery heal scan reported %s" % JSON.stringify(report.get("breaches")))
	var row := PLDatabase.row(
		"SELECT days_left, due_on FROM league_absence WHERE player_id = ?;", [player])
	assert_eq(int(row.get("days_left", 0)), 3, "the tick did not take the elapsed days")
	assert_eq(str(row.get("due_on", "")), CalendarArithmetic.add_days(after_three, 3),
		"the return date did not follow the days left")
	var back := str(row.get("due_on", ""))
	SeasonAvailability.day_tick(after_three, back)
	assert_true(PLDatabase.row(
		"SELECT 1 AS n FROM league_absence WHERE player_id = ?;", [player]).is_empty(),
		"the injury row survived its return day")
	report = AvailabilityConstraints.scan("heal")
	assert_true(bool(report.get("ok", false)),
		"the healed scan reported %s" % JSON.stringify(report.get("breaches")))


func test_each_league_clamps_the_house_cut_offs_to_its_own_length() -> void:
	var season = _fresh("cutoffs")
	assert_eq(AvailabilityApply.last_matchday("PL"), 38, "the Premier League length moved")
	assert_eq(AvailabilityApply.last_matchday("CH"), 46, "the Championship length moved")
	assert_eq(AvailabilityApply.last_matchday("BL"), 34, "the Bundesliga length moved")
	var pl := AvailabilityApply.yellow_cutoffs("PL")
	assert_eq(_cutoff(pl, 5), 19, "the Premier League five-card cut-off moved")
	assert_eq(_cutoff(pl, 10), 32, "the Premier League ten-card cut-off moved")
	assert_eq(_cutoff(pl, 15), 38, "the Premier League fifteen-card cut-off is not matchday 38")
	var ch := AvailabilityApply.yellow_cutoffs("CH")
	assert_eq(_cutoff(ch, 5), 19, "the Championship five-card cut-off moved")
	assert_eq(_cutoff(ch, 10), 32, "the Championship ten-card cut-off moved")
	assert_eq(_cutoff(ch, 15), 46, "the Championship fifteen-card cut-off is not its matchday 46")
	var bl := AvailabilityApply.yellow_cutoffs("BL")
	assert_eq(_cutoff(bl, 5), 19, "the Bundesliga five-card cut-off moved")
	assert_eq(_cutoff(bl, 10), 32, "the Bundesliga ten-card cut-off moved")
	assert_eq(_cutoff(bl, 15), 34, "the Bundesliga fifteen-card cut-off is not its matchday 34")
	assert_eq(AvailabilityApply.cutoff(19, 14), 14, "an early cut-off was not clamped down")
	assert_eq(AvailabilityApply.cutoff(0, 34), 34, "the last-matchday cut-off was not the length")
	assert_eq(AvailabilityApply.cutoff(0, 0), 0, "a zero length produced a cut-off")
	assert_eq(AvailabilityApply.cutoff(19, 0), 19, "a zero length dropped the absolute cut-off")
	assert_eq(AvailabilityApply.last_matchday(""), 0, "an empty competition produced a length")
	assert_true(bool(AvailabilityConstraints.scan("yellow").get("ok", false)),
		"the clamped cut-offs breached the yellow scan")


func test_a_league_without_a_rules_row_falls_back_to_its_fixtures() -> void:
	var season = _fresh("length_fallback")
	PLDatabase.execute("UPDATE league_rules SET matchdays = 0 WHERE competition_id = 'PL';")
	assert_eq(AvailabilityApply.last_matchday("PL"), 38,
		"the length did not fall back to the fixture matchdays")
	assert_eq(_cutoff(AvailabilityApply.yellow_cutoffs("PL"), 15), 38,
		"the fallback length did not drive the fifteen-card cut-off")


func _cutoff(steps: Array, cards: int) -> int:
	for step in steps:
		if int((step as Dictionary).get("cards", 0)) == cards:
			return int((step as Dictionary).get("by", -1))
	return -1


func _book(club: String, player_id: String, yellow: int, red: int, matchday: int,
		competition_id: String = "") -> void:
	AvailabilityApply.apply_fixture(matchday, "2026-08-15", [{
		"club_id": club,
		"rows": [{"player_id": player_id, "yellow": yellow, "red": red}],
		"events": [],
	}], SEED, competition_id)


func test_a_championship_player_who_reaches_fifteen_late_still_bans() -> void:
	var season = _fresh("ch_fifteen")
	var club := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'CH' AND stub = 0 ORDER BY name LIMIT 1;")
		.get("id", ""))
	assert_true(club != "", "the save carries no Championship club")
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND squad = 'starters' ORDER BY ord LIMIT 1;",
		[club]).get("id", ""))
	assert_true(player != "", "the Championship club has no starter")
	_book(club, player, 14, 0, 1, "CH")
	_book(club, player, 1, 0, 40, "CH")
	var yellow_bans: Array = []
	for row in SeasonAvailability.rows(club):
		if str(row.get("kind", "")) == "suspension" and str(row.get("grade", "")) == "yellow":
			yellow_bans.append(int(row.get("matches_left", 0)))
	assert_eq(yellow_bans, [3], "fifteen Championship yellows on matchday 40 paid nothing")


func test_a_bundesliga_player_hits_five_before_its_own_cut_off() -> void:
	var season = _fresh("bl_five")
	var club := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'BL' AND stub = 0 ORDER BY name LIMIT 1;")
		.get("id", ""))
	assert_true(club != "", "the save carries no Bundesliga club")
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND squad = 'starters' ORDER BY ord LIMIT 1;",
		[club]).get("id", ""))
	for i in range(5):
		_book(club, player, 1, 0, 19, "BL")
	var bans := 0
	for row in SeasonAvailability.rows(club):
		if str(row.get("kind", "")) == "suspension" and str(row.get("grade", "")) == "yellow":
			bans += 1
	assert_eq(bans, 1, "five Bundesliga yellows by matchday 19 did not ban one match")
	_book(club, player, 0, 1, 20, "BL")
	assert_true(bool(AvailabilityConstraints.scan("yellow").get("ok", false)),
		"the Bundesliga threshold breached the yellow scan")


func test_a_league_yellow_never_bars_a_cup_xi() -> void:
	var season = _fresh("cup_yellow")
	var club := _club()
	var league := SeasonAvailability.league_of(club)
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND squad = 'starters' ORDER BY ord LIMIT 1;",
		[club]).get("id", ""))
	for i in range(5):
		_book(club, player, 1, 0, 1, league)
	var cup_rows := 0
	for row in SeasonAvailability.rows(club, "FAC"):
		if str(row.get("player_id", "")) == player:
			cup_rows += 1
	assert_eq(cup_rows, 0, "a league yellow ban emptied the cup XI")
	assert_true(bool(AvailabilityConstraints.scan("yellow").get("ok", false)),
		"the league-only yellow ban breached the scan")


func _foreign_club(competition_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY name LIMIT 1;",
		[competition_id]).get("id", ""))


func _uefa_entry() -> Array:
	for competition_id in ["UCL", "UEL", "UECL"]:
		var row := PLDatabase.row(
			"SELECT m.member_id FROM competition_member m JOIN club c ON c.id = m.member_id "
			+ "WHERE m.competition_id = ? AND m.member_kind = 'club' "
			+ "AND c.competition_id = 'PL' ORDER BY m.member_id LIMIT 1;", [str(competition_id)])
		if not row.is_empty():
			return [str(row["member_id"]), str(competition_id)]
	return []


func test_a_relegated_ban_rescopes_to_the_new_league() -> void:
	var season = _keep("rescope_relegated")
	var club := _foreign_club("CH")
	var player := _bench_player(club)
	assert_true(club != "" and player != "", "the save has no Championship club or bench player")
	SeasonAvailability.suspend(player, club, 2, "red", "2026-08-15", "PL")
	PLDatabase.invalidate_caches()
	assert_gte(BanScope.rescope_league(club), 1, "the relegated ban was not re-scoped")
	var row := PLDatabase.row(
		"SELECT competition_id, matches_left FROM league_absence WHERE player_id = ? "
		+ "AND kind = 'suspension';", [player])
	assert_eq(str(row.get("competition_id", "")), "CH", "the ban did not move to the Championship")
	assert_eq(int(row.get("matches_left", 0)), 2, "the re-scope reset the count")
	assert_true(SeasonAvailability.unavailable(club, "CH").has(player),
		"the Championship pitch still fields the banned player")
	assert_false(SeasonAvailability.unavailable(club, "PL").has(player),
		"the ban still empties a Premier League XI")
	var status := WikiAbsence.status_of(club, player)
	assert_true(status.contains("CHAMPIONSHIP"), "the STATUS line does not name the Championship")
	assert_false(status.contains("BACK AFTER SEASON"), "the STATUS promised a season, not games")
	var report := AvailabilityConstraints.scan("rehome")
	assert_true(bool(report.get("ok", false)),
		"the re-scope breached the rehome scope: %s" % JSON.stringify(report.get("breaches")))


func test_a_red_ban_sold_abroad_rescopes_into_the_new_association() -> void:
	var season = _fresh("rescope_abroad_red")
	var club := _club()
	var player := _bench_player(club)
	var abroad := _foreign_club("LL")
	assert_true(player != "" and abroad != "", "the save needs a bench player and a La Liga club")
	PLDatabase.execute("SAVEPOINT redo;")
	SeasonAvailability.suspend(player, club, 2, "red", "2026-08-15", "PL")
	PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [abroad, player])
	assert_gte(BanScope.rehome_player(player, abroad), 1, "the red ban was not re-homed")
	var row := PLDatabase.row(
		"SELECT competition_id, matches_left FROM league_absence WHERE player_id = ? "
		+ "AND kind = 'suspension';", [player])
	assert_eq(str(row.get("competition_id", "")), "LL", "a red ban did not cross into La Liga")
	assert_eq(int(row.get("matches_left", 0)), 2, "the cross-association move reset the count")
	assert_true(SeasonAvailability.unavailable(abroad, "LL").has(player),
		"La Liga does not enforce the moved ban")
	PLDatabase.execute("ROLLBACK TO redo;")
	PLDatabase.execute("RELEASE redo;")
	PLDatabase.invalidate_caches()


func test_an_accumulation_ban_sold_abroad_voids() -> void:
	var season = _keep("rescope_abroad_yellow")
	var club := _club()
	var player := _bench_player(club)
	var abroad := _foreign_club("LL")
	assert_true(player != "" and abroad != "", "the save needs a bench player and a La Liga club")
	SeasonAvailability.suspend(player, club, 2, "yellow", "2026-08-15", "PL")
	PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [abroad, player])
	BanScope.rehome_player(player, abroad)
	var row := PLDatabase.row(
		"SELECT 1 AS n FROM league_absence WHERE player_id = ? AND kind = 'suspension';",
		[player])
	assert_true(row.is_empty(), "a cross-association move did not void the accumulation ban")


func test_a_uefa_ban_lapses_when_the_club_does_not_qualify() -> void:
	var season = _keep("rescope_uefa_lapse")
	var entry := _uefa_entry()
	assert_eq(entry.size(), 2, "the save carries no Premier League club in Europe")
	var club := str(entry[0])
	var competition_id := str(entry[1])
	var player := _bench_player(club)
	assert_true(player != "", "the European club has no bench player")
	SeasonAvailability.suspend(player, club, 1, "red", "2026-08-15", competition_id)
	assert_true(SeasonAvailability.unavailable(club, competition_id).has(player),
		"the UEFA ban did not land")
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE member_kind = 'club' AND member_id = ? "
		+ "AND competition_id IN ('UCL', 'UEL', 'UECL');", [club])
	BanScope.boundary()
	var row := PLDatabase.row(
		"SELECT 1 AS n FROM league_absence WHERE player_id = ? AND kind = 'suspension';",
		[player])
	assert_true(row.is_empty(), "a UEFA ban on a club that did not qualify survived the boundary")


func test_a_uefa_ban_follows_the_club_into_another_european_pool() -> void:
	var season = _keep("rescope_uefa_pool")
	var entry := _uefa_entry()
	assert_eq(entry.size(), 2, "the save carries no Premier League club in Europe")
	var club := str(entry[0])
	var competition_id := str(entry[1])
	var player := _bench_player(club)
	SeasonAvailability.suspend(player, club, 1, "red", "2026-08-15", competition_id)
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE member_kind = 'club' AND member_id = ? "
		+ "AND competition_id = ?;", [club, competition_id])
	PLDatabase.execute(
		"INSERT OR IGNORE INTO competition_member (competition_id, member_kind, member_id, role) "
		+ "VALUES ('UEL', 'club', ?, 'LP');", [club])
	BanScope.boundary()
	var row := PLDatabase.row(
		"SELECT competition_id FROM league_absence WHERE player_id = ? AND kind = 'suspension';",
		[player])
	assert_false(row.is_empty(), "the pool ban vanished")
	assert_eq(str(row.get("competition_id", "")), "UEL",
		"the ban did not follow the club into the Europa League pool")


func _probe(name: String) -> void:
	var spec := TestPlants.plant(PLANT_PATH, name)
	assert_true(not spec.is_empty(), "the corpus does not hold %s" % name)
	var season = _fresh("probe_" + name)
	var club := _club()
	if bool(TestPlants.overrides(spec).get("boundary", false)):
		SeasonArchive.clear_live(season)
		PLDatabase.invalidate_caches()
	_assert_plant(spec, club, season)


func _probe_shared(spec: Dictionary, club: String) -> void:
	PLDatabase.execute("SAVEPOINT plant;")
	_assert_plant(spec, club, null)
	PLDatabase.execute("ROLLBACK TO plant;")
	PLDatabase.execute("RELEASE plant;")
	PLDatabase.invalidate_caches()


func _assert_plant(spec: Dictionary, club: String, season: Variant) -> void:
	var scope := TestPlants.scope(spec, "ban")
	var expected := TestPlants.expected(spec)
	if scope == "forfeit":
		var clean := _ids(AvailabilityConstraints.audit_forfeit({}))
		for raw_id in expected:
			assert_false(clean.has(str(raw_id)), "the clean save already reported %s" % str(raw_id))
		var report := _ids(AvailabilityConstraints.audit_forfeit(TestPlants.overrides(spec)))
		for raw_id in expected:
			assert_true(report.has(str(raw_id)),
				"the forfeit plant did not report %s (got %s)" % [str(raw_id), str(report)])
		return
	var pre := _ids(AvailabilityConstraints.scan(scope, club))
	for raw_id in expected:
		assert_false(pre.has(str(raw_id)), "the clean save already reported %s" % str(raw_id))
	for statement in spec.get("pre_sql", []):
		var binds: Array = []
		for key_name in (statement as Dictionary).get("binds", []):
			binds.append(club if str(key_name) == "club" else str(key_name))
		PLDatabase.execute(str((statement as Dictionary).get("sql", "")), binds)
	if season != null and bool(TestPlants.overrides(spec).get("snapshot_prior", false)):
		AvailabilityBoundarySnapshot.snapshot_boundary_prior(season)
	TestPlants.apply_sql(spec, {"club": club})
	PLDatabase.invalidate_caches()
	var after := _ids(AvailabilityConstraints.scan(scope, club))
	for raw_id in expected:
		if TestPlants.miss(spec):
			assert_false(after.has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % str(raw_id))
		else:
			assert_true(after.has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(after)])


func test_the_plant_corpus_trips_each_named_predicate() -> void:
	var names := ["ban_unknown_competition", "injury_scoped", "out_unknown_kind",
		"settle_zero_ban", "heal_zero_day_injury", "injury_return_date_stale",
		"boundary_wiped_injury", "yellow_ban_outside_league", "league_without_length",
		"ban_stranded", "accumulation_crosses_association", "ban_duplicated_family",
		"ban_printed_not_served", "forfeit_skips_serve"]
	_fresh("probe_corpus")
	var club := _club()
	PLDatabase.execute("BEGIN TRANSACTION;")
	for name in names:
		var spec := TestPlants.plant(PLANT_PATH, name)
		assert_true(not spec.is_empty(), "the corpus does not hold %s" % name)
		if TestPlants.overrides(spec).is_empty():
			_probe_shared(spec, club)
	PLDatabase.execute("COMMIT;")
	for name in names:
		if not TestPlants.overrides(TestPlants.plant(PLANT_PATH, name)).is_empty():
			_probe(name)


func test_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		if TestPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe(str(controls[0]))


func test_the_injury_row_plant_trips_its_predicate() -> void:
	var spec := TestPlants.plant(PLANT_PATH, "injury_row_duplicate")
	assert_false(spec.is_empty(), "the corpus does not hold injury_row_duplicate")
	var clean := AvailabilityConstraints.audit_injury_row({
		"rows_before": 0, "rows_after": 1, "grade": "knock", "days": 5,
		"span_low": 3, "span_high": 9, "rate": 1.0, "duplicate": false,
		"deterministic": true,
	})
	assert_true(bool(clean.get("ok", false)), "a clean injury row breached")
	var state := {
		"rows_before": 0, "rows_after": 1, "grade": "knock", "days": 5,
		"span_low": 3, "span_high": 9, "rate": 1.0, "duplicate": false,
		"deterministic": true,
	}
	for key in TestPlants.overrides(spec):
		state[key] = TestPlants.overrides(spec)[key]
	var after := AvailabilityConstraints.audit_injury_row(state)
	assert_true(_ids(after).has("C-AVAIL-14"),
		"the injury row plant did not report C-AVAIL-14 (got %s)" % str(_ids(after)))


func test_every_injury_row_breach_is_named() -> void:
	var base := {
		"rows_before": 0, "rows_after": 1, "grade": "knock", "days": 5,
		"span_low": 3, "span_high": 9, "rate": 1.0, "duplicate": false,
		"deterministic": true,
	}
	var cases := [
		{"rows_after": 2},
		{"rows_before": 1, "rows_after": 3},
		{"days": 40},
		{"rate": 3.0},
		{"duplicate": true},
		{"deterministic": false},
	]
	for patch in cases:
		var state: Dictionary = base.duplicate(true)
		for key in patch:
			state[key] = patch[key]
		var report := AvailabilityConstraints.audit_injury_row(state)
		assert_true(_ids(report).has("C-AVAIL-14"),
			"the state %s reported %s" % [str(patch), str(_ids(report))])


func test_the_world_scan_names_stored_injury_rows() -> void:
	var season = _keep("injury_row_scan")
	assert_not_null(season, "the scan season was not restored")
	PLDatabase.execute("DELETE FROM league_absence WHERE kind = ?;",
		[SeasonAvailability.KIND_INJURY])
	var club := _club()
	var ids := _player_ids(PLDatabase.rows(
		"SELECT id AS player_id FROM player WHERE club_id = ? LIMIT 2;", [club]))
	assert_eq(ids.size(), 2, "the club holds fewer than two players")
	for row in [[ids[0], "", 0.9], [ids[0], "FAC", 2.0]]:
		PLDatabase.execute(
			"INSERT INTO league_absence (player_id, competition_id, club_id, kind, grade, "
			+ "days_left, matches_left, started_on, due_on, rate) "
			+ "VALUES (?, ?, ?, ?, 'knock', 5, 0, '2026-08-15', '', ?);",
			[row[0], row[1], club, SeasonAvailability.KIND_INJURY, row[2]])
	var found := AvailabilityLedgerScopes.injury_row_breaches()
	var named := 0
	for breach in found:
		if str((breach as Dictionary).get("id", "")) == "C-AVAIL-14":
			named += 1
	assert_true(named >= 2, "the scan found %d breaches for two stored rows" % named)
	PLDatabase.execute("DELETE FROM league_absence WHERE kind = ?;",
		[SeasonAvailability.KIND_INJURY])


func test_the_settle_skips_repeat_and_empty_injury_events() -> void:
	var season = _keep("injury_row_settle")
	assert_not_null(season, "the settle season was not restored")
	var club := _club()
	var ids := _player_ids(PLDatabase.rows(
		"SELECT id AS player_id FROM player WHERE club_id = ? LIMIT 2;", [club]))
	assert_eq(ids.size(), 2, "the club holds fewer than two players")
	PLDatabase.execute("DELETE FROM league_absence WHERE kind = ?;",
		[SeasonAvailability.KIND_INJURY])
	var events := [
		{"kind": SeasonAvailability.KIND_INJURY, "player_id": ""},
		{"kind": "yellow", "player_id": ids[1]},
		{"kind": SeasonAvailability.KIND_INJURY, "player_id": ids[0]},
		{"kind": SeasonAvailability.KIND_INJURY, "player_id": ids[0]},
	]
	AvailabilityApply._injuries(club, events, "2026-08-15", 7)
	AvailabilityApply._injuries(club, events, "2026-08-15", 7)
	var rows := PLDatabase.rows(
		"SELECT player_id FROM league_absence WHERE kind = ? AND player_id = ?;",
		[SeasonAvailability.KIND_INJURY, ids[0]])
	assert_eq(rows.size(), 1, "the repeat event stored %d rows" % rows.size())
	assert_eq(AvailabilityLedgerScopes.injury_row_breaches().size(), 0,
		"a clean settle stored a breach")


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/availability_constraints.json"))
	var known: Array = []
	var deferred: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
		if (entry.get("tiers", []) as Array).is_empty():
			deferred.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		var expected: Array = spec.get("expected", [])
		if expected.is_empty():
			problems.append("%s: no expected id" % name)
		for raw_id in expected:
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
			if deferred.has(str(raw_id)):
				problems.append("%s: %s is deferred" % [name, str(raw_id)])
		if not AvailabilityConstraints.SCOPES.has(TestPlants.scope(spec, "ban")):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var season = _fresh("bad_scope")
	var report := AvailabilityConstraints.scan("moon", _club())
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_an_unknown_club_fails_closed() -> void:
	var report := AvailabilityConstraints.scan("ban", "NOPE")
	assert_false(bool(report.get("ok", true)), "an unknown club passed")
	assert_eq(str(report.get("reason", "")), "no_club", "the scan named another reason")


func test_the_audit_hooks_skip_when_idle_and_run_when_enabled() -> void:
	var season = _fresh("audit")
	AvailabilityConstraints.audit_enabled = false
	var idle := AvailabilityConstraints.after_settle()
	assert_true(bool(idle.get("skipped", false)), "the idle settle audit did not skip")
	var idle_boundary := AvailabilityConstraints.after_boundary()
	assert_true(bool(idle_boundary.get("skipped", false)), "the idle boundary audit did not skip")
	var idle_move := AvailabilityConstraints.after_move()
	assert_true(bool(idle_move.get("skipped", false)), "the idle heal audit did not skip")
	var idle_yellow := AvailabilityConstraints.after_yellow()
	assert_true(bool(idle_yellow.get("skipped", false)), "the idle yellow audit did not skip")
	AvailabilityConstraints.audit_enabled = true
	var report := AvailabilityConstraints.after_settle()
	assert_true(report.has("ok"), "the enabled settle audit returned no report")
	assert_true(bool(report.get("ok", false)),
		"a clean settle reported %s" % JSON.stringify(report.get("breaches")))
	var boundary := AvailabilityConstraints.after_boundary()
	assert_true(bool(boundary.get("ok", false)),
		"a clean boundary reported %s" % JSON.stringify(boundary.get("breaches")))
	var move := AvailabilityConstraints.after_move()
	assert_true(bool(move.get("ok", false)),
		"a clean heal reported %s" % JSON.stringify(move.get("breaches")))
	var yellow := AvailabilityConstraints.after_yellow()
	assert_true(bool(yellow.get("ok", false)),
		"a clean yellow reported %s" % JSON.stringify(yellow.get("breaches")))
	AvailabilityConstraints.audit_enabled = false


func test_scans_without_a_club_walk_the_save() -> void:
	var season = _fresh("all_clubs")
	for scope in ["ban", "injury", "out"]:
		var report := AvailabilityConstraints.scan(str(scope))
		assert_true(bool(report.get("ok", false)),
			"the all-clubs %s scan reported %s"
			% [str(scope), JSON.stringify(report.get("breaches"))])


func test_a_scoped_boundary_audit_reads_only_its_competitions() -> void:
	var season = _fresh("scoped_boundary")
	var club := _club()
	var player := _bench_player(club)
	assert_true(player != "", "the squad has no bench player")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_discipline (player_id, competition_id, club_id, yellows, "
		+ "yellow_mark) VALUES (?, ?, ?, 5, 0);", [player, COMP, club])
	ConstraintBreaches.clear_domain(AvailabilityConstraints.DOMAIN)
	AvailabilityConstraints.audit_enabled = true
	var outside := AvailabilityConstraints.after_boundary(["CH"])
	assert_true(bool(outside.get("ok", false)),
		"an out-of-scope competition reported %s" % JSON.stringify(outside.get("breaches")))
	var inside := AvailabilityConstraints.after_boundary([COMP])
	assert_false(bool(inside.get("ok", true)),
		"the scoped boundary missed its own discipline")
	assert_true(_ids(inside).has(AvailabilityConstraints.ID_BOUNDARY),
		"the scoped boundary named %s" % str(_ids(inside)))
	AvailabilityConstraints.audit_enabled = false
	ConstraintBreaches.clear_domain(AvailabilityConstraints.DOMAIN)
	PLDatabase.execute("DELETE FROM league_discipline WHERE player_id = ?;", [player])


func test_stale_and_orphan_rows_are_reported() -> void:
	var season = _fresh("stale")
	var club := _club()
	SeasonArchive.clear_live(season)
	var player := _bench_player(club)
	var other := _bench_player(club, "ST")
	if other == player:
		other = _bench_player(club, "CB")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, grade, "
		+ "days_left, matches_left, started_on, due_on, rate) "
		+ "VALUES (?, 'ZZ', ?, 'suspension', 'red', 0, 0, '2026-08-15', '', 1.0);", [player, club])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, grade, "
		+ "days_left, matches_left, started_on, due_on, rate) "
		+ "VALUES (?, '', ?, 'suspension', 'red', 0, 1, '2026-08-15', '', 1.0);", [other, club])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, grade, "
		+ "days_left, matches_left, started_on, due_on, rate) "
		+ "VALUES ('GHOST', '', ?, 'injury', 'knock', 0, 0, '2026-08-15', '', 1.0);", [club])
	PLDatabase.invalidate_caches()
	var boundary := _ids(AvailabilityConstraints.scan("boundary"))
	assert_true(boundary.has(AvailabilityConstraints.ID_BOUNDARY),
		"the stale boundary was not reported")
	var settle := _ids(AvailabilityConstraints.scan("settle"))
	assert_true(settle.has(AvailabilityConstraints.ID_SETTLE),
		"the orphan and stale rows were not reported")
	var injury := _ids(AvailabilityConstraints.scan("injury", club))
	assert_true(injury.has(AvailabilityConstraints.ID_BODY_INJURY),
		"the zero-day injury was not reported")


func test_the_plant_loader_reads_a_string_statement() -> void:
	var season = _fresh("loader")
	var club := _club()
	TestPlants.apply_sql(
		{"sql": ["UPDATE player SET club_id = club_id WHERE club_id = ?;"]}, [club])
	assert_eq(TestPlants.scope({"scope": "ban"}), "ban", "an explicit scope was ignored")
	assert_eq(TestPlants.scope({}, "ban"), "ban", "the supplied scope fallback was dropped")
	assert_eq(TestPlants.overrides({}), {}, "a missing overrides block is not empty")
	assert_false(TestPlants.miss({}), "a missing plant is a control")
	assert_eq(TestPlants.expected({}), [], "a missing plant has expected ids")


func test_the_breach_log_dedupes_caps_and_clears() -> void:
	var season = _fresh("breach_log")
	AvailabilityConstraints.clear()
	AvailabilityConstraints.scan("ban", _club())
	ConstraintOracles.record(AvailabilityConstraints.DOMAIN, [{"id": "C-AVAIL-99", "detail": "x"}])
	ConstraintOracles.record(AvailabilityConstraints.DOMAIN, [{"id": "C-AVAIL-99", "detail": "x"}])
	var once := AvailabilityConstraints.breaches()
	var counted := 0
	for item in once:
		if str(item.get("id", "")) == "C-AVAIL-99":
			counted += 1
	assert_eq(counted, 1, "a repeated breach was recorded twice")
	for index in range(AvailabilityConstraints.CAP + 4):
		ConstraintOracles.record(AvailabilityConstraints.DOMAIN,
			[{"id": "C-AVAIL-C%02d" % index, "detail": "x"}])
	assert_lte(AvailabilityConstraints.breaches().size(), AvailabilityConstraints.CAP,
		"the breach log did not cap")
	AvailabilityConstraints.clear()
	assert_eq(AvailabilityConstraints.breaches().size(), 0, "the log did not clear")
	assert_eq(int(AvailabilityConstraints.registry_counts()["deferred"]), 0,
		"the domain defers nothing")


func test_the_breach_log_lives_under_the_shared_namespaced_key() -> void:
	var season = _fresh("shared_breach")
	ConstraintOracles.clear()
	ConstraintOracles.record(AvailabilityConstraints.DOMAIN, [{"id": "C-AVAIL-98", "detail": "x"}])
	var raw := str(PLDatabase.row("SELECT value FROM save_meta WHERE key = ?;",
		[ConstraintBreaches.META_KEY]).get("value", "{}"))
	var parsed: Variant = JSON.parse_string(raw)
	assert_true(parsed is Dictionary, "the shared breach log is not an object")
	assert_true((parsed as Dictionary).has("availability:C-AVAIL-98"),
		"the breach was not named under availability:")
	assert_eq(ConstraintOracles.breaches_for("availability").size(), 1,
		"the seam does not read the availability breach")
	assert_true(PLDatabase.row("SELECT value FROM save_meta WHERE key = ?;",
		["availability_constraint_breaches"]).is_empty(),
		"the domain still writes its own breach key")
	ConstraintOracles.clear()


func _insert_ban(player_id: String, competition_id: String, club: String, grade: String,
		matches: int) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, grade, "
		+ "days_left, matches_left, started_on, due_on, rate) "
		+ "VALUES (?, ?, ?, 'suspension', ?, 0, ?, '2026-08-15', '', 1.0);",
		[player_id, competition_id, club, grade, matches])
	PLDatabase.invalidate_caches()


func test_the_scope_classifies_each_kind_of_competition() -> void:
	var season = _fresh("scope_kinds")
	assert_eq(BanScope.kind_of(""), BanScope.KIND_NONE, "an empty competition has a kind")
	assert_eq(BanScope.kind_of("NOPE"), BanScope.KIND_NONE, "an unknown competition has a kind")
	assert_eq(BanScope.kind_of("PL"), BanScope.KIND_LEAGUE, "the league is not a league")
	assert_eq(BanScope.kind_of("FAC"), BanScope.KIND_CUP, "the FA Cup is not a cup")
	assert_eq(BanScope.kind_of("UCL"), BanScope.KIND_UEFA, "the Champions League is not UEFA")
	assert_eq(BanScope.country_of(""), "", "an empty competition names a country")
	assert_eq(BanScope.country_of("PL"), "England", "the Premier League names no country")


func test_the_scope_names_a_clubs_league_and_country() -> void:
	var season = _keep("scope_club")
	var club := _club()
	var league := SeasonAvailability.league_of(club)
	assert_eq(BanScope.club_league(""), "", "an empty club names a league")
	assert_eq(BanScope.club_league("NOPE"), "", "an unknown club names a league")
	assert_eq(BanScope.club_league(club), league, "the club's league is wrong")
	assert_eq(BanScope.country_of_club(""), "", "an empty club names a country")
	assert_eq(BanScope.country_of_club(club), "England", "the Premier League club's country is wrong")


func test_the_scope_reads_entry_fixtures_and_dates() -> void:
	var season = _keep("scope_entries")
	var club := _club()
	var league := SeasonAvailability.league_of(club)
	assert_false(BanScope.entered("", league), "an empty club entered a competition")
	assert_false(BanScope.entered(club, ""), "a club entered no competition")
	assert_true(BanScope.entered(club, league), "the club did not enter its own league")
	assert_false(BanScope.entered(club, "NOPE"), "the club entered an unknown competition")
	assert_false(BanScope.entered(club, "CH"), "the Premier League club entered the Championship")
	assert_gte(BanScope.remaining(club, league), 1, "the league club has no fixture left")
	assert_eq(BanScope.remaining("", league), 0, "an empty club has fixtures left")
	assert_eq(BanScope.next_kickoff("", league), "", "an empty club has a next kickoff")
	assert_true(BanScope.next_kickoff(club, league) != "", "the club has no next kickoff")
	assert_true(BanScope.entered_of_kind("", BanScope.KIND_CUP).is_empty(),
		"an empty club entered a cup")
	var cups := BanScope.entered_of_kind(club, BanScope.KIND_LEAGUE)
	assert_true(cups.has(league), "the league is not in the club's leagues")
	assert_eq(BanScope.replacement("", BanScope.KIND_LEAGUE), "",
		"an empty club replaced its league")


func test_the_scope_availability_guard_fails_closed() -> void:
	if not PLDatabase.get_db() == null:
		assert_true(BanScope.available(), "the open save has no absence table")
	assert_eq(BanScope.rehome_player("", ""), 0, "an empty rehome moved rows")
	assert_eq(BanScope.rehome_player("NOPE", "NOPE"), 0, "an unknown rehome moved rows")
	assert_eq(BanScope.rescope_league(""), 0, "an empty league re-scope moved rows")
	assert_true(BanScope.boundary().has("lapsed"), "the boundary has no counters")
	assert_eq(BanScope.kind_available(_club(), BanScope.KIND_NONE), false,
		"an unknown kind is available")
	BanScope.rescope_player("")
	BanScope.rescope_player("NOPE")


func test_a_ban_into_a_family_with_an_existing_row_keeps_the_longer_count() -> void:
	var season = _keep("merge_family")
	var club := _club()
	var player := _bench_player(club)
	assert_true(player != "", "the squad has no bench player")
	_insert_ban(player, "CH", club, "red", 1)
	_insert_ban(player, "L1", club, "red", 3)
	BanScope.rescope_league(club)
	var rows := PLDatabase.rows(
		"SELECT competition_id, matches_left FROM league_absence WHERE player_id = ? "
		+ "AND kind = 'suspension';", [player])
	assert_eq(rows.size(), 1, "the re-scope left a duplicate family row")
	assert_eq(str((rows[0] as Dictionary).get("competition_id", "")),
		SeasonAvailability.league_of(club), "the merged ban is in the wrong league")
	assert_eq(int((rows[0] as Dictionary).get("matches_left", 0)), 3,
		"the merge dropped the longer count")


func test_a_cup_ban_rescopes_to_the_countrys_cup() -> void:
	var season = _keep("cup_rescope")
	var club := _club()
	var player := _bench_player(club)
	assert_true(player != "", "the squad has no bench player")
	_insert_ban(player, "FAC", club, "red", 2)
	BanScope.rescope_player(player)
	var row := PLDatabase.row(
		"SELECT competition_id FROM league_absence WHERE player_id = ? AND kind = 'suspension';",
		[player])
	assert_eq(str(row.get("competition_id", "")), "FAC",
		"a cup ban on a cup entrant moved away")


func test_a_boundary_ban_without_a_competition_lapses() -> void:
	var season = _fresh("lapse_unknown")
	var club := _club()
	var player := _bench_player(club)
	assert_true(player != "", "the squad has no bench player")
	_insert_ban(player, "ZZ", club, "red", 2)
	var out := BanScope.boundary()
	assert_gte(int(out["lapsed"]), 1, "an unknown-competition ban did not lapse")
	assert_true(PLDatabase.row(
		"SELECT 1 AS n FROM league_absence WHERE player_id = ?;", [player]).is_empty(),
		"the lapsed ban survived")


func test_a_league_ban_below_its_league_lapses_at_the_boundary() -> void:
	var season = _fresh("lapse_none")
	var club := _club()
	var player := _bench_player(club)
	assert_true(player != "", "the squad has no bench player")
	PLDatabase.execute("UPDATE club SET competition_id = 'NL' WHERE id = ?;", [club])
	_insert_ban(player, "PL", club, "red", 2)
	BanScope.boundary()
	var row := PLDatabase.row(
		"SELECT competition_id FROM league_absence WHERE player_id = ? AND kind = 'suspension';",
		[player])
	assert_false(row.is_empty(), "the league ban vanished instead of re-scoping")
	assert_eq(str(row.get("competition_id", "")), "NL", "the ban did not follow the club down")


func test_rescoping_a_served_row_is_a_no_op() -> void:
	var season = _keep("noop")
	var club := _club()
	var player := _bench_player(club)
	BanScope._move("NOPE", "PL", "CH")
	BanScope._move("", "PL", "CH")
	BanScope._delete("", "")
	_insert_ban(player, "PL", club, "red", 2)
	BanScope._move(player, "PL", "PL")
	assert_eq(int(PLDatabase.row(
		"SELECT matches_left FROM league_absence WHERE player_id = ?;", [player])
		.get("matches_left", 0)), 2, "a same-competition move touched the row")
	assert_false(BanScope._voided({"grade": "red"}, club), "a red ban was voided")
	assert_false(BanScope._voided({"grade": "yellow", "competition_id": "PL"}, ""),
		"a blank club voided a yellow ban")

func _roster(club: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM player WHERE club_id = ? ORDER BY id;", [club]):
		out.append(str(row.get("id", "")))
	return out


func _insert_absence(player_id: String, competition_id: String, club: String, kind: String,
		grade: String, days: int, matches: int) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, grade, "
		+ "days_left, matches_left, started_on, due_on, rate) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, '2026-08-15', '', 1.0);",
		[player_id, competition_id, club, kind, grade, days, matches])


func _draw(rng: RandomNumberGenerator, club: String, roster: Array) -> Dictionary:
	var injuries: Array = []
	var league_bans: Array = []
	var cup_bans: Array = []
	var yellow_bans: Array = []
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("DELETE FROM league_absence WHERE club_id = ?;", [club])
	for id in roster:
		if rng.randf() < 0.25:
			injuries.append(id)
			_insert_absence(id, "", club, "injury", "knock", rng.randi_range(3, 20), 0)
		if rng.randf() < 0.20:
			league_bans.append(id)
			_insert_absence(id, COMP, club, "suspension", "red", 0, rng.randi_range(1, 3))
		elif rng.randf() < 0.12:
			yellow_bans.append(id)
			_insert_absence(id, COMP, club, "suspension", "yellow", 0, rng.randi_range(1, 3))
		if rng.randf() < 0.15:
			cup_bans.append(id)
			_insert_absence(id, CUP, club, "suspension", "red", 0, rng.randi_range(1, 3))
	PLDatabase.transaction("COMMIT;")
	PLDatabase.invalidate_caches()
	return {"injuries": injuries, "league_bans": league_bans, "cup_bans": cup_bans,
		"yellow_bans": yellow_bans}


func _mask(ids: Array) -> Dictionary:
	var out := {}
	for id in ids:
		out[str(id)] = true
	return out


func _assert_out(club: String, competition_id: String, expected: Dictionary) -> void:
	var listed := {}
	for row in SeasonAvailability.absences(club, competition_id):
		listed[str(row.get("player_id", ""))] = true
	for id in expected:
		assert_true(listed.has(id),
			"%s is missing from the %s OUT list" % [str(id), competition_id])
	for id in listed:
		assert_true(expected.has(id),
			"%s is listed out for %s but no row applies" % [str(id), competition_id])


func _assert_invariants(club: String, drawn: Dictionary) -> void:
	var injuries := _mask(drawn["injuries"])
	var league_bans := _mask(drawn["league_bans"])
	var cup_bans := _mask(drawn["cup_bans"])
	var yellow_bans := _mask(drawn["yellow_bans"])
	var league_unavailable := SeasonAvailability.unavailable(club, COMP)
	var cup_unavailable := SeasonAvailability.unavailable(club, CUP)
	for id in injuries:
		assert_true(league_unavailable.has(id),
			"%s's injury is missing from the league list" % str(id))
		assert_true(cup_unavailable.has(id),
			"%s's injury is missing from the cup list" % str(id))
	for id in league_bans:
		assert_true(league_unavailable.has(id),
			"%s's league ban is missing from the league list" % str(id))
		if not injuries.has(id) and not cup_bans.has(id):
			assert_false(cup_unavailable.has(id),
				"%s's league ban leaked into the cup" % str(id))
	for id in yellow_bans:
		assert_true(league_unavailable.has(id),
			"%s's yellow ban is missing from the league list" % str(id))
		if not injuries.has(id) and not cup_bans.has(id):
			assert_false(cup_unavailable.has(id),
				"%s's yellow ban leaked into the cup" % str(id))
	for id in cup_bans:
		assert_true(cup_unavailable.has(id),
			"%s's cup ban is missing from the cup list" % str(id))
		if not injuries.has(id) and not league_bans.has(id) and not yellow_bans.has(id):
			assert_false(league_unavailable.has(id),
				"%s's cup ban leaked into the league" % str(id))
	var league_out := injuries.duplicate()
	league_out.merge(league_bans, true)
	league_out.merge(yellow_bans, true)
	_assert_out(club, COMP, league_out)
	var cup_out := injuries.duplicate()
	cup_out.merge(cup_bans, true)
	_assert_out(club, CUP, cup_out)
	var ban_report := AvailabilityConstraints.scan("ban", club)
	assert_true(bool(ban_report.get("ok", false)),
		"the ban scan reported %s" % JSON.stringify(ban_report.get("breaches")))
	var injury_report := AvailabilityConstraints.scan("injury", club)
	assert_true(bool(injury_report.get("ok", false)),
		"the injury scan reported %s" % JSON.stringify(injury_report.get("breaches")))
	var settle_report := AvailabilityConstraints.scan("settle", club)
	assert_true(bool(settle_report.get("ok", false)),
		"the settle scan reported %s" % JSON.stringify(settle_report.get("breaches")))
	var yellow_report := AvailabilityConstraints.scan("yellow", club)
	assert_true(bool(yellow_report.get("ok", false)),
		"the yellow scan reported %s" % JSON.stringify(yellow_report.get("breaches")))


func test_a_seeded_corpus_keeps_the_scoped_ban_and_body_wide_injury() -> void:
	var season = _fresh("fuzz")
	var club := _club()
	var roster := _roster(club)
	var rng := RandomNumberGenerator.new()
	var drew_any := false
	for iteration in range(ITERATIONS):
		rng.seed = SEED + iteration * 977
		var drawn := _draw(rng, club, roster)
		if not drawn["injuries"].is_empty() or not drawn["league_bans"].is_empty() \
				or not drawn["cup_bans"].is_empty():
			drew_any = true
		_assert_invariants(club, drawn)
	assert_true(drew_any, "the seeded corpus drew no absences")


func test_a_seeded_short_knock_heals_over_moves_that_cross_a_month() -> void:
	var season = _fresh("fuzz_heal")
	var club := _club()
	var roster := _roster(club)
	assert_gte(roster.size(), 1, "the club has no player to injure")
	var player := str(roster[0])
	var date := str(season.save.current_date())
	var days := 12
	SeasonAvailability.injure(player, club, date, "muscle", days, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 991
	var remaining := days
	for step in range(8):
		if remaining <= 0:
			break
		var span := rng.randi_range(2, 5)
		var next := CalendarArithmetic.add_days(date, span)
		SeasonAvailability.day_tick(date, next)
		season.save.set_date(next)
		var report := AvailabilityConstraints.scan("heal")
		assert_true(bool(report.get("ok", false)),
			"the seeded heal tick reported %s" % JSON.stringify(report.get("breaches")))
		remaining = maxi(remaining - span, 0)
		var row := PLDatabase.row(
			"SELECT days_left, due_on FROM league_absence WHERE player_id = ?;", [player])
		if remaining == 0:
			assert_true(row.is_empty(), "a zero-day injury survived the seeded tick")
			assert_false(SeasonAvailability.unavailable(club).has(player),
				"the healed player is still unavailable")
		else:
			assert_eq(int(row.get("days_left", -1)), remaining,
				"the seeded tick did not take the elapsed days")
			assert_eq(str(row.get("due_on", "")), CalendarArithmetic.add_days(next, remaining),
				"the seeded return date does not follow the days left")
		date = next
	assert_eq(remaining, 0, "the seeded moves never reached the return day")


func test_a_seeded_corpus_carries_open_injuries_across_the_season_boundary() -> void:
	var season = _fresh("fuzz_boundary")
	var club := _club()
	var roster := _roster(club)
	assert_gte(roster.size(), 6, "the club has too few players to seed a boundary")
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 4404
	var heal_from := "2027-06-01"
	var crossing := 41
	var heal_to := CalendarArithmetic.add_days(heal_from, crossing)
	season.save.set_date(heal_from)
	var seeded := {}
	for index in range(6):
		var player := str(roster[index])
		var days := rng.randi_range(85, 240)
		var rate := rng.randf_range(SeasonAvailability.RATE_MIN, SeasonAvailability.RATE_MAX)
		SeasonAvailability.injure(player, club, heal_from, "severe", days, rate)
		seeded[player] = {"days": days, "rate": rate}
	PLDatabase.invalidate_caches()
	AvailabilityBoundarySnapshot.snapshot_boundary_prior(season)
	var report := AvailabilityConstraints.scan("boundary")
	assert_true(bool(report.get("ok", false)),
		"the seeded boundary reported before the wipe %s"
		% JSON.stringify(report.get("breaches")))
	assert_true(SeasonArchive.clear_live(season), "the boundary did not run")
	PLDatabase.invalidate_caches()
	var clean := AvailabilityConstraints.scan("boundary")
	assert_true(bool(clean.get("ok", false)),
		"clear_live wiped an open injury: %s" % JSON.stringify(clean.get("breaches")))
	SeasonAvailability.day_tick(heal_from, heal_to)
	season.save.set_date(heal_to)
	PLDatabase.invalidate_caches()
	var survived := 0
	var finished := 0
	for player in seeded:
		var drawn: Dictionary = seeded[player]
		var left := maxi(int(drawn["days"])
			- int(round(float(crossing) * float(drawn["rate"]))), 0)
		var row := PLDatabase.row(
			"SELECT days_left, due_on FROM league_absence WHERE player_id = ? AND kind = 'injury';",
			[str(player)])
		if left <= 0:
			finished += 1
			assert_true(row.is_empty(), "%s's injury finished but stayed on the books" % str(player))
			assert_false(SeasonAvailability.unavailable(club).has(str(player)),
				"%s healed across the boundary but is still OUT" % str(player))
			continue
		survived += 1
		assert_false(row.is_empty(), "%s's open injury was wiped at the boundary" % str(player))
		assert_eq(int(row.get("days_left", -1)), left,
			"%s's carried injury lost its crossing tick" % str(player))
		assert_eq(str(row.get("due_on", "")), CalendarArithmetic.add_days(heal_to, left),
			"%s's carried return date does not follow its days left" % str(player))
		assert_true(SeasonAvailability.unavailable(club).has(str(player)),
			"%s's carried injury no longer keeps him OUT" % str(player))
	assert_gte(survived, 1, "the seed healed every injury before the boundary")
	assert_true(survived + finished == seeded.size(),
		"an injury neither survived nor finished")


func test_the_same_seed_draws_the_same_masks() -> void:
	var season = _keep("fuzz_seed")
	var club := _club()
	var roster := _roster(club)
	var first := RandomNumberGenerator.new()
	first.seed = SEED
	var one := _draw(first, club, roster)
	var second := RandomNumberGenerator.new()
	second.seed = SEED
	var two := _draw(second, club, roster)
	assert_eq(one["injuries"], two["injuries"], "the same seed split injuries differently")
	assert_eq(one["league_bans"], two["league_bans"],
		"the same seed split league bans differently")
	assert_eq(one["cup_bans"], two["cup_bans"], "the same seed split cup bans differently")
	assert_eq(one["yellow_bans"], two["yellow_bans"],
		"the same seed split yellow bans differently")


func test_every_shipped_league_reads_its_own_length_and_never_a_premier_league_constant() -> void:
	var season = _keep("fuzz_lengths")
	var leagues: Array = []
	for row in PLDatabase.rows(
			"SELECT competition_id FROM league_rules ORDER BY competition_id;"):
		leagues.append(str(row.get("competition_id", "")))
	assert_gte(leagues.size(), 3, "the save carries fewer leagues than the pristine three")
	for cid in leagues:
		var competition := str(cid)
		if LeagueCup.is_cup(competition) or LeagueUefa.is_continental(competition):
			continue
		var length := AvailabilityApply.last_matchday(competition)
		assert_gt(length, 0, "%s declares no length" % competition)
		for step in AvailabilityApply.yellow_cutoffs(competition):
			var by := int(step["by"])
			if int(step["cards"]) == 15:
				assert_eq(by, length,
					"%s's fifteen-card cut-off is not its own last matchday" % competition)
			else:
				assert_lte(by, length,
					"%s's %d-card cut-off passes its own length" % [competition, int(step["cards"])])
	var report := AvailabilityConstraints.scan("yellow")
	assert_true(bool(report.get("ok", false)),
		"the shipped lengths reported %s" % JSON.stringify(report.get("breaches")))


func test_a_seeded_move_rescopes_and_lapses_without_losing_a_match() -> void:
	var season = _fresh("fuzz_rehome")
	var club := _club()
	var roster := _roster(club)
	var league := SeasonAvailability.league_of(club)
	var abroad := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'LL' AND stub = 0 ORDER BY name LIMIT 1;")
		.get("id", ""))
	assert_true(abroad != "", "the save carries no La Liga club")
	var count := mini(roster.size(), 6)
	PLDatabase.execute("SAVEPOINT rehome;")
	for i in range(count):
		_insert_absence(str(roster[i]), league, club, "suspension", "red", 0, 2)
	var moved_player := str(roster[0])
	PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [abroad, moved_player])
	BanScope.rehome_player(moved_player, abroad)
	for i in range(1, count):
		var row := PLDatabase.row(
			"SELECT matches_left FROM league_absence WHERE player_id = ? AND kind = 'suspension';",
			[str(roster[i])])
		assert_eq(int(row.get("matches_left", 0)), 2, "a re-scope reset a booked count")
	var moved := PLDatabase.row(
		"SELECT competition_id, matches_left FROM league_absence WHERE player_id = ? "
		+ "AND kind = 'suspension';", [moved_player])
	assert_eq(str(moved.get("competition_id", "")), "LL",
		"the sold red ban did not re-scope into La Liga")
	assert_eq(int(moved.get("matches_left", 0)), 2, "the sold ban lost a match")
	var report := AvailabilityConstraints.scan("rehome")
	assert_true(bool(report.get("ok", false)),
		"the rehome scan reported %s" % JSON.stringify(report.get("breaches")))
	PLDatabase.execute("ROLLBACK TO rehome;")
	PLDatabase.execute("RELEASE rehome;")
	PLDatabase.invalidate_caches()
	season.save.reload()
