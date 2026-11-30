extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_availability_670")
var CACHE_DIR := TestScratch.dir("cache_availability_670")
const SEED := 6670
const COMP := "PL"
const COMPETITIONS := ["PL", "CH", "BL"]

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	AvailabilityConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_availability_pristine", "generated", "fixture_days", SEED,
		COMPETITIONS, false)
	assert_not_null(built, "the availability pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	AvailabilityConstraints.assert_on_breach = true
	AvailabilityConstraints.audit_enabled = false
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	assert_true(pristine_ready, "the availability pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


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


func test_the_clean_registry_reads_eleven_predicates_with_no_deferral() -> void:
	var counts := AvailabilityConstraints.registry_counts()
	assert_eq(int(counts["total"]), 11, "the registry should hold eleven predicates")
	assert_eq(int(counts["checked"]), 11, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(AvailabilityConstraints.checked_ids().size(), 11,
		"every tiered predicate needs a check")


func test_every_scope_is_green_on_a_clean_season() -> void:
	var season := _fresh("clean")
	var club := _club()
	for scope in AvailabilityConstraints.SCOPES:
		var report := AvailabilityConstraints.scan(str(scope), club)
		assert_true(bool(report.get("ok", false)),
			"the clean %s scan reported %s" % [str(scope), JSON.stringify(report.get("breaches"))])
		assert_eq(int(report.get("checked", 0)), 11, "the %s scan did not run every predicate"
			% str(scope))


func test_a_suspension_is_scoped_to_its_competition() -> void:
	var season := _fresh("ban_scope")
	var club := _club()
	var league := SeasonAvailability.league_of(club)
	var player := _bench_player(club)
	assert_true(player != "", "the squad has no bench player")
	assert_true(SeasonAvailability.suspend(player, club, 2, "red", "2026-08-15", "FAC"),
		"the cup ban did not land")
	PLRepository.shared().invalidate()
	assert_true(SeasonAvailability.unavailable(club, "FAC").has(player),
		"the cup ban does not apply in the cup")
	assert_false(SeasonAvailability.unavailable(club, league).has(player),
		"a cup ban emptied the league XI")
	var report := AvailabilityConstraints.scan("ban", club)
	assert_true(bool(report.get("ok", false)),
		"a scoped cup ban reported %s" % JSON.stringify(report.get("breaches")))


func test_an_injury_applies_in_every_competition() -> void:
	var season := _fresh("injury_scope")
	var club := _club()
	var player := _bench_player(club)
	assert_true(player != "", "the squad has no bench player")
	SeasonAvailability.injure(player, club, "2026-08-15", "knock", 7, 1.0)
	PLRepository.shared().invalidate()
	for cid in [SeasonAvailability.league_of(club), "FAC", "UCL"]:
		assert_true(SeasonAvailability.unavailable(club, str(cid)).has(player),
			"an injury did not apply in %s" % str(cid))
	var report := AvailabilityConstraints.scan("injury", club)
	assert_true(bool(report.get("ok", false)),
		"a body-wide injury reported %s" % JSON.stringify(report.get("breaches")))


func test_the_out_list_lists_only_the_rows_that_apply() -> void:
	var season := _fresh("out")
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
	PLRepository.shared().invalidate()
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
	var watch_season := _fresh("parity_watch")
	var engine = MatchEngine.new(SEED, _club(), _other_club())
	engine.tick()
	var hurt = null
	var booked = null
	for p in engine.players:
		if int(p.team) != 0:
			continue
		if hurt == null:
			hurt = p
		elif booked == null:
			booked = p
			break
	assert_true(hurt != null and booked != null, "the engine has no home players")
	hurt.injured = true
	booked.yellow = 2
	var home_club := str(engine.teams[0]["id"])
	var away_club := str(engine.teams[1]["id"])
	var hurt_id := str(hurt.key)
	var booked_id := str(booked.key)
	var date := "2026-08-15"
	LeagueSettle.watch(watch_season.record, engine, [], int(watch_season.rng.seed), date, 1, COMP)
	PLRepository.shared().invalidate()
	var watch_rows := _absence_rows(home_club)
	var auto_season := _fresh("parity_auto")
	var home_xi := [{"id": hurt_id}, {"id": booked_id}]
	var events := [
		{"kind": "injury", "player_id": hurt_id, "club_id": home_club},
		{"kind": "yellow", "player_id": booked_id, "club_id": home_club},
		{"kind": "yellow", "player_id": booked_id, "club_id": home_club},
	]
	LeagueSettle.auto(auto_season.record, "fx-parity", home_club, away_club, home_xi, [], events,
		int(auto_season.rng.seed), date, 1, COMP)
	PLRepository.shared().invalidate()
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
	for id in TeamData.team_ids(COMP):
		if str(id) != first:
			return str(id)
	return ""


func test_the_boundary_keeps_bans_and_clears_injuries_and_discipline() -> void:
	var season := _fresh("boundary")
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
	PLRepository.shared().invalidate()
	var report := AvailabilityConstraints.scan("boundary")
	assert_true(bool(report.get("ok", false)),
		"the boundary reported %s" % JSON.stringify(report.get("breaches")))
	var kinds := {}
	var left := {}
	for row in _absence_rows(club):
		kinds[str(row.get("player_id", ""))] = str(row.get("kind", ""))
		left[str(row.get("player_id", ""))] = int(row.get("matches_left", 0))
	assert_eq(str(kinds.get(banned, "")), "suspension", "the suspension did not survive")
	assert_eq(int(left.get(banned, 0)), 2, "the suspension lost its matches")
	assert_false(kinds.has(hurt), "the injury survived the boundary")
	assert_eq(int(PLDatabase.row("SELECT COUNT(*) AS n FROM league_discipline;").get("n", 0)), 0,
		"the discipline tally survived the boundary")


func test_each_league_clamps_the_house_cut_offs_to_its_own_length() -> void:
	var season := _fresh("cutoffs")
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
	var season := _fresh("length_fallback")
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
	var season := _fresh("ch_fifteen")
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
	var season := _fresh("bl_five")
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
	var season := _fresh("cup_yellow")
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
	var season := _fresh("rescope_relegated")
	var club := _foreign_club("CH")
	var player := _bench_player(club)
	assert_true(club != "" and player != "", "the save has no Championship club or bench player")
	SeasonAvailability.suspend(player, club, 2, "red", "2026-08-15", "PL")
	PLRepository.shared().invalidate()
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
	var season := _fresh("rescope_abroad_red")
	var club := _club()
	var player := _bench_player(club)
	var abroad := _foreign_club("LL")
	assert_true(player != "" and abroad != "", "the save needs a bench player and a La Liga club")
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


func test_an_accumulation_ban_sold_abroad_voids() -> void:
	var season := _fresh("rescope_abroad_yellow")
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
	var season := _fresh("rescope_uefa_lapse")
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
	var season := _fresh("rescope_uefa_pool")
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
	var spec := AvailabilityPlants.plant(name)
	assert_true(not spec.is_empty(), "the corpus does not hold %s" % name)
	var season := _fresh("probe_" + name)
	var club := _club()
	var overrides := AvailabilityPlants.overrides(spec)
	if bool(overrides.get("boundary", false)):
		SeasonArchive.clear_live(season)
		PLRepository.shared().invalidate()
	var scope := AvailabilityPlants.scope(spec)
	var expected := AvailabilityPlants.expected(spec)
	var pre := _ids(AvailabilityConstraints.scan(scope, club))
	for raw_id in expected:
		assert_false(pre.has(str(raw_id)), "the clean save already reported %s" % str(raw_id))
	AvailabilityPlants.apply_sql(spec, club)
	PLRepository.shared().invalidate()
	var after := _ids(AvailabilityConstraints.scan(scope, club))
	for raw_id in expected:
		if AvailabilityPlants.miss(spec):
			assert_false(after.has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % str(raw_id))
		else:
			assert_true(after.has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(after)])


func test_the_plant_corpus_trips_each_named_predicate() -> void:
	for name in ["ban_unknown_competition", "injury_scoped", "out_unknown_kind",
			"settle_zero_ban", "boundary_injury_survives", "yellow_ban_outside_league",
			"league_without_length", "ban_stranded", "accumulation_crosses_association",
			"ban_duplicated_family", "ban_printed_not_served"]:
		_probe(name)


func test_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in AvailabilityPlants.all():
		if AvailabilityPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe(str(controls[0]))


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
	for spec in AvailabilityPlants.all():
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
		if not AvailabilityConstraints.SCOPES.has(AvailabilityPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var season := _fresh("bad_scope")
	var report := AvailabilityConstraints.scan("moon", _club())
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_an_unknown_club_fails_closed() -> void:
	var report := AvailabilityConstraints.scan("ban", "NOPE")
	assert_false(bool(report.get("ok", true)), "an unknown club passed")
	assert_eq(str(report.get("reason", "")), "no_club", "the scan named another reason")


func test_the_audit_hooks_skip_when_idle_and_run_when_enabled() -> void:
	var season := _fresh("audit")
	AvailabilityConstraints.audit_enabled = false
	var idle := AvailabilityConstraints.after_settle()
	assert_true(bool(idle.get("skipped", false)), "the idle settle audit did not skip")
	var idle_boundary := AvailabilityConstraints.after_boundary()
	assert_true(bool(idle_boundary.get("skipped", false)), "the idle boundary audit did not skip")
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
	var yellow := AvailabilityConstraints.after_yellow()
	assert_true(bool(yellow.get("ok", false)),
		"a clean yellow reported %s" % JSON.stringify(yellow.get("breaches")))
	AvailabilityConstraints.audit_enabled = false


func test_scans_without_a_club_walk_the_save() -> void:
	var season := _fresh("all_clubs")
	for scope in ["ban", "injury", "out"]:
		var report := AvailabilityConstraints.scan(str(scope))
		assert_true(bool(report.get("ok", false)),
			"the all-clubs %s scan reported %s"
			% [str(scope), JSON.stringify(report.get("breaches"))])


func test_stale_and_orphan_rows_are_reported() -> void:
	var season := _fresh("stale")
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
	PLRepository.shared().invalidate()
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
	var season := _fresh("loader")
	var club := _club()
	AvailabilityPlants.apply_sql(
		{"sql": ["UPDATE player SET club_id = club_id WHERE club_id = ?;"]}, club)
	assert_eq(AvailabilityPlants.scope({}), "ban", "the default scope moved")
	assert_eq(AvailabilityPlants.overrides({}), {}, "a missing overrides block is not empty")
	assert_false(AvailabilityPlants.miss({}), "a missing plant is a control")
	assert_eq(AvailabilityPlants.expected({}), [], "a missing plant has expected ids")


func test_the_breach_log_dedupes_caps_and_clears() -> void:
	var season := _fresh("breach_log")
	AvailabilityConstraints.clear()
	AvailabilityConstraints.scan("ban", _club())
	AvailabilityConstraints._record([{"id": "C-AVAIL-99", "detail": "x"}])
	AvailabilityConstraints._record([{"id": "C-AVAIL-99", "detail": "x"}])
	var once := AvailabilityConstraints.breaches()
	var counted := 0
	for item in once:
		if str(item.get("id", "")) == "C-AVAIL-99":
			counted += 1
	assert_eq(counted, 1, "a repeated breach was recorded twice")
	for index in range(AvailabilityConstraints.CAP + 4):
		AvailabilityConstraints._record([{"id": "C-AVAIL-C%02d" % index, "detail": "x"}])
	assert_lte(AvailabilityConstraints.breaches().size(), AvailabilityConstraints.CAP,
		"the breach log did not cap")
	AvailabilityConstraints.clear()
	assert_eq(AvailabilityConstraints.breaches().size(), 0, "the log did not clear")
	assert_eq(int(AvailabilityConstraints.registry_counts()["deferred"]), 0,
		"the domain defers nothing")


func test_the_breach_log_lives_under_the_shared_namespaced_key() -> void:
	var season := _fresh("shared_breach")
	ConstraintOracles.clear()
	AvailabilityConstraints._record([{"id": "C-AVAIL-98", "detail": "x"}])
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


func test_ban_scope_guards_close_without_an_absence_table() -> void:
	var season := _fresh("ban_no_table")
	PLDatabase.execute("DROP TABLE league_absence;")
	assert_false(BanScope.available(), "a save without league_absence still looks ready")
	assert_eq(BanScope.rehome_player("p", "c"), 0, "rehome_player moved without absences")
	assert_eq(BanScope.rescope_league("c"), 0, "rescope_league moved without absences")
	assert_eq(BanScope.rescope_leagues_all(), 0, "rescope_leagues_all moved without absences")
	assert_eq(BanScope.boundary(), {"rescoped": 0, "lapsed": 0},
		"boundary acted without absences")
	BanScope.rescope_player("p")
	assert_eq(SeasonArchive.settle_bans(), {"rescoped": 0, "lapsed": 0},
		"settle_bans acted without absences")
	_fresh("ban_no_table_restore")


func test_ban_scope_guards_close_on_empty_ids() -> void:
	var season := _fresh("ban_empty_ids")
	assert_true(BanScope.available(), "a live save has no league_absence table")
	assert_eq(BanScope.kind_of(""), BanScope.KIND_NONE, "an empty competition kept a kind")
	assert_eq(BanScope.kind_of("NOPE"), BanScope.KIND_NONE, "an unknown competition kept a kind")
	assert_eq(BanScope.country_of(""), "", "an empty competition kept a country")
	assert_eq(BanScope.club_league(""), "", "an empty club kept a league")
	assert_eq(BanScope.country_of_club(""), "", "an empty club kept a country")
	assert_false(BanScope.entered("", "PL"), "an empty club still entered")
	assert_false(BanScope.entered(_club(), ""), "an empty competition still entered")
	assert_eq(BanScope.remaining("", "PL"), 0, "an empty club still had remaining")
	assert_eq(BanScope.next_kickoff("", "PL"), "", "an empty club still had a kickoff")
	assert_eq(BanScope.entered_of_kind("", BanScope.KIND_CUP), [],
		"an empty club still entered cups")
	assert_eq(BanScope.replacement(_club(), BanScope.KIND_NONE), "",
		"a none kind still found a replacement")
	assert_eq(BanScope.rehome_player("", _club()), 0, "an empty player still re-homed")
	assert_eq(BanScope.rehome_player(_bench_player(_club()), ""), 0,
		"an empty club still re-homed")
	assert_eq(BanScope.rescope_league(""), 0, "an empty club still re-scoped")
	BanScope.rescope_player("")
	BanScope._move("", "PL", "CH")
	BanScope._move("p", "", "CH")
	BanScope._move("p", "PL", "PL")
	BanScope._delete("", "")


func test_ban_scope_reads_kinds_entries_and_replacements() -> void:
	var season := _fresh("ban_kinds")
	var club := _club()
	assert_eq(BanScope.kind_of("PL"), BanScope.KIND_LEAGUE, "PL is not a league")
	assert_eq(BanScope.kind_of("FAC"), BanScope.KIND_CUP, "FAC is not a cup")
	assert_eq(BanScope.kind_of("UCL"), BanScope.KIND_UEFA, "UCL is not continental")
	assert_true(BanScope.country_of("PL") != "", "PL lost its country")
	assert_eq(BanScope.club_league(club), "PL", "the club lost its league")
	assert_eq(BanScope.country_of_club(club), BanScope.country_of("PL"),
		"the club lost its league country")
	assert_true(BanScope.entered(club, "PL"), "the club is not in its league")
	assert_true(BanScope.remaining(club, "PL") > 0, "the club has no league fixtures left")
	assert_true(BanScope.next_kickoff(club, "PL") != "", "the club has no next league kickoff")
	assert_true(BanScope.entered_of_kind(club, BanScope.KIND_LEAGUE).has("PL"),
		"entered_of_kind missed the league")
	assert_eq(BanScope.replacement(club, BanScope.KIND_LEAGUE), "PL",
		"league replacement missed the club league")
	assert_true(BanScope.kind_available(club, BanScope.KIND_LEAGUE),
		"the club has no league kind available")
	var cups := BanScope.entered_of_kind(club, BanScope.KIND_CUP)
	if not cups.is_empty():
		var cup := str(cups[0])
		assert_true(BanScope.entered(club, cup), "a cup member is not entered")
		assert_true(BanScope.replacement(club, BanScope.KIND_CUP) != "",
			"a cup club has no cup replacement")


func test_a_cup_ban_with_no_cup_left_lapses_at_the_boundary() -> void:
	var season := _fresh("ban_cup_lapse")
	var club := _club()
	var player := _bench_player(club)
	assert_true(player != "", "the squad has no bench player")
	SeasonAvailability.suspend(player, club, 1, "red", "2026-08-15", "FAC")
	for competition_id in BanScope.entered_of_kind(club, BanScope.KIND_CUP):
		PLDatabase.execute(
			"DELETE FROM competition_member WHERE member_kind = 'club' AND member_id = ? "
			+ "AND competition_id = ?;", [club, str(competition_id)])
		PLDatabase.execute(
			"DELETE FROM league_fixture WHERE competition_id = ? "
			+ "AND (home_club_id = ? OR away_club_id = ?);",
			[str(competition_id), club, club])
	PLRepository.shared().invalidate()
	assert_false(BanScope.kind_available(club, BanScope.KIND_CUP),
		"the club still has a cup after the wipe")
	var report := BanScope.boundary()
	assert_gte(int(report.get("lapsed", 0)), 1, "the stranded cup ban did not lapse")
	var row := PLDatabase.row(
		"SELECT 1 AS n FROM league_absence WHERE player_id = ? AND kind = 'suspension';",
		[player])
	assert_true(row.is_empty(), "the cup ban survived with no cup left")
	assert_eq(WikiAbsence.ban_return(club, 1, "FAC"), "LAPSES AT SEASON END",
		"the STATUS line did not mark a cup with no fixtures")


func test_an_unknown_competition_ban_lapses_at_the_boundary() -> void:
	var season := _fresh("ban_unknown_lapse")
	var club := _club()
	var player := _bench_player(club)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, grade, "
		+ "days_left, matches_left, started_on, due_on, rate) "
		+ "VALUES (?, 'ZZZ', ?, 'suspension', 'red', 0, 2, '2026-08-15', '', 1.0);",
		[player, club])
	var report := BanScope.boundary()
	assert_gte(int(report.get("lapsed", 0)), 1, "the unknown ban did not lapse")
	assert_true(PLDatabase.row(
		"SELECT 1 AS n FROM league_absence WHERE player_id = ? AND competition_id = 'ZZZ';",
		[player]).is_empty(), "the unknown ban survived the boundary")


func test_rescope_leagues_all_and_player_move_a_stranded_league_ban() -> void:
	var season := _fresh("ban_rescope_all")
	var club := _foreign_club("CH")
	var player := _bench_player(club)
	assert_true(club != "" and player != "", "the save has no Championship club or bench player")
	SeasonAvailability.suspend(player, club, 2, "red", "2026-08-15", "PL")
	PLRepository.shared().invalidate()
	assert_gte(BanScope.rescope_leagues_all(), 1, "rescope_leagues_all left the ban in PL")
	var row := PLDatabase.row(
		"SELECT competition_id FROM league_absence WHERE player_id = ? AND kind = 'suspension';",
		[player])
	assert_eq(str(row.get("competition_id", "")), "CH", "the all-league pass missed CH")
	SeasonAvailability.suspend(_bench_player(club, "ST"), club, 1, "red", "2026-08-15", "PL")
	BanScope.rescope_player(_bench_player(club, "ST"))
	var settle := SeasonArchive.settle_bans()
	assert_true(settle.has("rescoped") and settle.has("lapsed"),
		"settle_bans returned no counters")


func test_a_move_merges_into_an_existing_ban_row() -> void:
	var season := _fresh("ban_merge")
	var club := _foreign_club("CH")
	var player := _bench_player(club)
	assert_true(club != "" and player != "", "the save has no Championship club or bench player")
	SeasonAvailability.suspend(player, club, 1, "red", "2026-08-15", "CH")
	SeasonAvailability.suspend(player, club, 3, "red", "2026-08-15", "PL")
	PLRepository.shared().invalidate()
	BanScope._move(player, "PL", "CH")
	var rows := PLDatabase.rows(
		"SELECT competition_id, matches_left FROM league_absence WHERE player_id = ? "
		+ "AND kind = 'suspension' ORDER BY competition_id;", [player])
	assert_eq(rows.size(), 1, "the merge left both ban rows")
	assert_eq(str(rows[0].get("competition_id", "")), "CH", "the merge left the wrong competition")
	assert_eq(int(rows[0].get("matches_left", 0)), 3, "the merge kept the shorter ban")


func test_rescope_player_voids_a_yellow_sold_abroad() -> void:
	var season := _fresh("ban_rescope_player")
	var club := _club()
	var player := _bench_player(club)
	var abroad := _foreign_club("LL")
	assert_true(player != "" and abroad != "", "the save needs a bench player and a La Liga club")
	SeasonAvailability.suspend(player, club, 2, "yellow", "2026-08-15", "PL")
	PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [abroad, player])
	PLDatabase.execute("UPDATE league_absence SET club_id = ? WHERE player_id = ?;",
		[abroad, player])
	BanScope.rescope_player(player)
	assert_true(PLDatabase.row(
		"SELECT 1 AS n FROM league_absence WHERE player_id = ? AND kind = 'suspension';",
		[player]).is_empty(), "rescope_player left the cross-association yellow")
	BanScope._rescope_player(player, abroad, true)

func _insert_ban(player_id: String, competition_id: String, club: String, grade: String,
		matches: int) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, grade, "
		+ "days_left, matches_left, started_on, due_on, rate) "
		+ "VALUES (?, ?, ?, 'suspension', ?, 0, ?, '2026-08-15', '', 1.0);",
		[player_id, competition_id, club, grade, matches])
	PLRepository.shared().invalidate()


func test_the_scope_classifies_each_kind_of_competition() -> void:
	var season := _fresh("scope_kinds")
	assert_eq(BanScope.kind_of(""), BanScope.KIND_NONE, "an empty competition has a kind")
	assert_eq(BanScope.kind_of("NOPE"), BanScope.KIND_NONE, "an unknown competition has a kind")
	assert_eq(BanScope.kind_of("PL"), BanScope.KIND_LEAGUE, "the league is not a league")
	assert_eq(BanScope.kind_of("FAC"), BanScope.KIND_CUP, "the FA Cup is not a cup")
	assert_eq(BanScope.kind_of("UCL"), BanScope.KIND_UEFA, "the Champions League is not UEFA")
	assert_eq(BanScope.country_of(""), "", "an empty competition names a country")
	assert_eq(BanScope.country_of("PL"), "England", "the Premier League names no country")


func test_the_scope_names_a_clubs_league_and_country() -> void:
	var season := _fresh("scope_club")
	var club := _club()
	var league := SeasonAvailability.league_of(club)
	assert_eq(BanScope.club_league(""), "", "an empty club names a league")
	assert_eq(BanScope.club_league("NOPE"), "", "an unknown club names a league")
	assert_eq(BanScope.club_league(club), league, "the club's league is wrong")
	assert_eq(BanScope.country_of_club(""), "", "an empty club names a country")
	assert_eq(BanScope.country_of_club(club), "England", "the Premier League club's country is wrong")


func test_the_scope_reads_entry_fixtures_and_dates() -> void:
	var season := _fresh("scope_entries")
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
	var season := _fresh("merge_family")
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
	var season := _fresh("cup_rescope")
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
	var season := _fresh("lapse_unknown")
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
	var season := _fresh("lapse_none")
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
	var season := _fresh("noop")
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
