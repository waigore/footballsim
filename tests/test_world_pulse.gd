extends GdToolsTest

var SAVE_DIR := TestScratch.dir("saves_world_pulse")
var CACHE_DIR := TestScratch.dir("cache_world_pulse")
const PRISTINE := "world_pulse_pristine.sqlite"
const MULTI_PRISTINE := "world_pulse_multi.sqlite"
const SEED := 9371
const MULTI_SEED := 9372

var opened: Array = []
var pristine_ready := false
func before_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonInterest.create("_world_pulse_pristine", "generated", "fixture_days",
		SEED, ["PL"], false)
	assert_not_null(built, "the pulse pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()
	var multi := LeagueSeasonInterest.create("_world_pulse_multi", "generated", "fixture_days",
		MULTI_SEED, ["PL", "LL", "BL"], false)
	assert_not_null(multi, "the pulse multi-nation pristine season was not created")
	TestSeasonMint.snapshot(multi, SAVE_DIR, MULTI_PRISTINE)
	multi.close()
	pristine_ready = true
	WorldPulse.clear_cache()
func after_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = true
	for season in opened:
		season.close()
	opened.clear()
	WorldPulse.clear_cache()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
func _fresh(name: String, file: String = PRISTINE) -> LeagueSeasonInterest:
	assert_true(pristine_ready, "the pulse pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name, file)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	WorldPulse.clear_cache()
	return season
func _clubs(comp: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;", [comp]):
		out.append(str(row["id"]))
	return out
func _club(season: LeagueSeasonInterest, index: int = 0) -> String:
	return str(_clubs(str(season.save.actives[0]))[index])

func _seed_results(season: LeagueSeasonInterest, club_id: String) -> void:
	var rows := PLDatabase.rows(
		"SELECT id FROM league_fixture WHERE competition_id = 'PL' "
		+ "AND (home_club_id = ? OR away_club_id = ?) "
		+ "ORDER BY kickoff, kickoff_time, id LIMIT 4;", [club_id, club_id])
	for raw in rows:
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
			+ "WHERE id = ?;", [str((raw as Dictionary)["id"])])
func _player(season: LeagueSeasonInterest, club_id: String, index: int = 0) -> String:
	var rows := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id;", [club_id])
	return str(rows[index].get("id", "")) if index < rows.size() else ""
func test_the_band_helper_matches_the_exit_law_cuts() -> void:
	assert_almost_eq(JobPressure.chance(0.9, 0.5), 0.16, 0.000001,
		"the sack chance formula drifted")
	assert_almost_eq(JobPressure.chance(2.0, 0.5), 0.20, 0.000001,
		"the sack chance cap drifted")
	assert_eq(JobPressure.band(0.9, 0.5, 10, true), JobPressure.BAND_SECURE,
		"a honeymoon seat was not secure")
	assert_eq(JobPressure.band(0.9, 0.5, 5), JobPressure.BAND_SECURE,
		"a seat with five games was not secure")
	assert_eq(JobPressure.band(0.4, 0.8, 10), JobPressure.BAND_SECURE,
		"a zero sack chance was not secure")
	assert_eq(JobPressure.band(0.5, 0.5, 10), JobPressure.BAND_SCRUTINY,
		"the scrutiny band did not open")
	assert_eq(JobPressure.band(0.6, 0.5, 10), JobPressure.BAND_SCRUTINY,
		"the 0.10 boundary left scrutiny")
	assert_eq(JobPressure.band(0.61, 0.5, 10), JobPressure.BAND_UNDER_PRESSURE,
		"the under-pressure band did not open")
	assert_eq(JobPressure.band(1.1, 0.5, 10), JobPressure.BAND_BRINK,
		"the 0.20 cap did not reach the brink")
	assert_eq(JobPressure.band(0.8, 0.75, 10), JobPressure.BAND_BRINK,
		"the mutual-consent window did not reach the brink")
	var vacant := {"state": "vacant", "board_patience": 0.5}
	assert_eq(JobPressure.band_for(vacant, 1.0, 20, "2026-12-17"), "",
		"a vacant seat received a band")
	var order := {"secure": 0, "scrutiny": 1, "under_pressure": 2, "on_the_brink": 3}
	for raw_p in [0.3, 0.5, 0.7, 0.76, 0.9, 1.1, 1.5]:
		for raw_b in [0.35, 0.5, 0.65, 0.8, 1.0]:
			var p1 := float(raw_p)
			var b1 := float(raw_b)
			var here := int(order.get(JobPressure.band(p1, b1, 10), 0))
			var up := int(order.get(JobPressure.band(p1 + 0.05, b1, 10), 0))
			var down := int(order.get(JobPressure.band(p1, b1 + 0.05, 10), 0))
			assert_gte(up, here, "the band fell as pressure rose at %s/%s" % [p1, b1])
			assert_lte(down, here, "the band rose as patience rose at %s/%s" % [p1, b1])
func test_bands_follow_live_seats_vacancy_honeymoon_and_six_games() -> void:
	var season := _fresh("bands_live")
	var club_id := _club(season, 0)
	var date := str(season.save.current_date())
	var map := WorldPulse.bands(season.save)
	assert_false(map.is_empty(), "the band map is empty")
	for raw in map:
		var info: Dictionary = map[raw]
		if bool(info.get("seated", false)):
			assert_true(JobPressure.BAND_SCRUTINY in [info["band"]] \
				or info["band"] == JobPressure.BAND_SECURE \
				or info["band"] == JobPressure.BAND_UNDER_PRESSURE \
				or info["band"] == JobPressure.BAND_BRINK,
				"%s carries an unknown band" % str(raw))
	var expected := JobPressure.band_for(JobSeat.row(club_id),
		JobPressure.pressure_of(club_id), int(PLDatabase.row(
			"SELECT played FROM league_table WHERE club_id = ?;", [club_id]).get("played", 0)),
		date)
	assert_eq(str(WorldPulse.band_of(season.save, club_id).get("band", "")), expected,
		"band_of disagreed with the exit law")
	PLDatabase.execute(
		"UPDATE club_seat SET board_patience = 0.35, appointed_on = '2000-01-01' "
		+ "WHERE club_id = ?;", [club_id])
	PLDatabase.execute(
		"UPDATE league_table SET played = 10, won = 0, drawn = 0, lost = 10, points = 0, "
		+ "gf = 2, ga = 30 WHERE club_id = ?;", [club_id])
	PLDatabase.execute(
		"UPDATE club_finance SET reputation = (SELECT MAX(reputation) FROM club_finance "
		+ "WHERE club_id IN (SELECT id FROM club WHERE competition_id = 'PL')) "
		+ "WHERE club_id = ?;", [club_id])
	WorldPulse.clear_cache()
	var brink := WorldPulse.band_of(season.save, club_id)
	assert_eq(str(brink.get("band", "")), JobPressure.BAND_BRINK,
		"a crushed seat did not reach the brink")
	assert_eq(str(brink.get("band_label", "")), "ON THE BRINK",
		"the brink label is wrong")
	PLDatabase.execute("UPDATE club_seat SET appointed_on = ? WHERE club_id = ?;",
		[date, club_id])
	WorldPulse.clear_cache()
	assert_eq(str(WorldPulse.band_of(season.save, club_id).get("band", "")),
		JobPressure.BAND_SECURE, "the funnel did not close the honeymoon window")
	PLDatabase.execute("UPDATE league_table SET played = 5 WHERE club_id = ?;", [club_id])
	PLDatabase.execute(
		"UPDATE club_seat SET appointed_on = '2000-01-01' WHERE club_id = ?;", [club_id])
	WorldPulse.clear_cache()
	assert_eq(str(WorldPulse.band_of(season.save, club_id).get("band", "")),
		JobPressure.BAND_SECURE, "a five-game seat was not secure")
	JobAppoint.sack(season.save, _club(season, 1), date, "performance")
	WorldPulse.clear_cache()
	assert_eq(str(WorldPulse.band_of(season.save, _club(season, 1)).get("band", "")), "",
		"a vacant seat kept a band")
	assert_true(not bool(WorldPulse.band_of(season.save, _club(season, 1)).get(
		"seated", true)), "the vacant seat read as seated")
func test_the_detector_is_deterministic_and_read_only() -> void:
	var season := _fresh("determinism")
	var before_write := PLDatabase.write_stamp
	var before_epoch := PLDatabase.db_epoch
	var first := JSON.stringify(WorldPulse.snapshot(season.save))
	var second := JSON.stringify(WorldPulse.snapshot(season.save))
	assert_eq(second, first, "two snapshot reads disagreed")
	WorldPulse.clear_cache()
	var fresh := JSON.stringify(WorldPulse.snapshot(season.save))
	assert_eq(fresh, first, "a cold snapshot disagreed with the cached one")
	assert_eq(PLDatabase.write_stamp, before_write, "the detector wrote a row")
	assert_eq(PLDatabase.db_epoch, before_epoch, "the detector changed the schema epoch")
func test_the_view_caps_starves_nothing_and_counts_each_lens() -> void:
	var season := _fresh("cap_and_lens")
	var date := str(season.save.current_date())
	var clubs := _clubs("PL")
	for i in range(14):
		var club_id := str(clubs[i])
		_seed_results(season, club_id)
		PLDatabase.execute(
			"UPDATE league_table SET played = 10, won = 0, drawn = 0, lost = 10, "
			+ "points = 0, gf = 1, ga = 30 WHERE club_id = ?;", [club_id])
		PLDatabase.execute(
			"UPDATE club_seat SET board_patience = 0.35, appointed_on = '2000-01-01' "
			+ "WHERE club_id = ?;", [club_id])
	var crisis_club := str(clubs[14])
	PLDatabase.execute(
		"UPDATE club_finance SET in_arrears = 1, ffp_state = 'breach', updated_on = ?, "
		+ "season_index = ? WHERE club_id = ?;",
		[date, season.save.season_index(), crisis_club])
	var player_id := _player(season, crisis_club)
	var fixtures := PLDatabase.rows(
		"SELECT id, kickoff FROM league_fixture WHERE competition_id = 'PL' "
		+ "ORDER BY kickoff, id LIMIT 3;")
	assert_eq(fixtures.size(), 3, "the fresh save has no fixtures for the form fixture")
	for i in range(fixtures.size()):
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_form (player_id, fixture_id, kickoff, season_index, "
			+ "rating, goals, assists, yellow, red, own_goal, result) "
			+ "VALUES (?, ?, ?, ?, 8.0, 1, 0, 0, 0, 0, 'W');",
			[player_id, str(fixtures[i]["id"]), str(fixtures[i]["kickoff"]),
			 season.save.season_index()])
	WorldPulse.clear_cache()
	var world := WorldPulse.view(season.save, WorldPulse.LENS_WORLD, WorldPulse.CATEGORY_ALL)
	assert_eq((world["arcs"] as Array).size(), WorldPulse.CAP,
		"the world view did not cap at twelve")
	assert_true(bool(world["capped"]), "the capped view did not flag its cap")
	assert_gt(int(world["total"]), WorldPulse.CAP, "the cap test built too few arcs")
	assert_eq(str(world["arcs"][0].get("urgency", "")), "critical",
		"the critical arc did not lead the ranking")
	var hot_seat := WorldPulse.view(season.save, WorldPulse.LENS_WORLD, WorldPulse.CATEGORY_HOT_SEAT)
	assert_eq((hot_seat["arcs"] as Array).size(), WorldPulse.CAP,
		"the hot-seat category did not fill its own cap")
	var clubs_view := WorldPulse.view(season.save, WorldPulse.LENS_WORLD,
		WorldPulse.CATEGORY_CLUBS)
	assert_gte((clubs_view["arcs"] as Array).size(), 1,
		"the hot-seat cap starved the clubs category")
	assert_eq(int((clubs_view["counts"] as Dictionary)["category"]["clubs"]),
		int(clubs_view["total"]), "the clubs category count is wrong")
	var players_view := WorldPulse.view(season.save, WorldPulse.LENS_WORLD,
		WorldPulse.CATEGORY_PLAYERS)
	assert_gte((players_view["arcs"] as Array).size(), 1,
		"the hot-seat cap starved the players category")
	var world_count := int((world["counts"] as Dictionary)["lens"]["world"])
	var league_count := int((world["counts"] as Dictionary)["lens"]["my_teams"])
	assert_eq(world_count, (world["counts"] as Dictionary)["category"]["all"],
		"the world lens count disagreed with the category total")
	assert_eq(league_count, 0, "an unfollowed save had my-teams arcs")
	season.set_interest(crisis_club, true)
	WorldPulse.clear_cache()
	var mine := WorldPulse.view(season.save, WorldPulse.LENS_MY_TEAMS, WorldPulse.CATEGORY_ALL)
	assert_gte((mine["arcs"] as Array).size(), 1, "the followed club's arcs went missing")
	assert_gte(int((mine["counts"] as Dictionary)["lens"]["my_teams"]), 1,
		"the my-teams lens count stayed at zero")
	for raw in mine["arcs"]:
		var arc: Dictionary = raw
		assert_true(bool(arc.get("followed", false)), "the lens kept an unfollowed arc")
	assert_true((WorldPulse.view(season.save, WorldPulse.LENS_MY_TEAMS,
		WorldPulse.CATEGORY_ALL).get("arcs") as Array).size() > 0,
		"the followed lens emptied after a cache clear")
	var keys := {}
	for raw in world["arcs"]:
		var arc: Dictionary = raw
		var fam := str(arc.get("family", ""))
		var entity := str(arc.get("player_id", "")) if fam == "player" \
			else str(arc.get("club_id", ""))
		var dedupe := "%s|%s" % [fam, entity]
		assert_false(keys.has(dedupe), "two %s cards landed for one entity" % fam)
		keys[dedupe] = true
	assert_eq(str(WorldPulseCopy.footer_text(34, 12)),
		"SHOWING TOP 12 OF 34 ARCS · FILTER BY CATEGORY TO SEE MORE",
		"the capped footer copy drifted")
func test_beats_cite_backing_rows_and_arcs_carry_watch_doors() -> void:
	var season := _fresh("beats")
	var date := str(season.save.current_date())
	var club_id := _club(season, 0)
	var player_id := _player(season, club_id)
	var fixtures := PLDatabase.rows(
		"SELECT id, kickoff FROM league_fixture WHERE competition_id = 'PL' "
		+ "ORDER BY kickoff, id LIMIT 3;")
	for i in range(fixtures.size()):
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_form (player_id, fixture_id, kickoff, season_index, "
			+ "rating, goals, assists, yellow, red, own_goal, result) "
			+ "VALUES (?, ?, ?, ?, 8.0, 1, 0, 0, 0, 0, 'W');",
			[player_id, str(fixtures[i]["id"]), str(fixtures[i]["kickoff"]),
			 season.save.season_index()])
	WorldPulse.clear_cache()
	var snap := WorldPulse.snapshot(season.save)
	var arcs: Array = snap.get("arcs", [])
	assert_gte(arcs.size(), 1, "the crafted player form produced no arc")
	for raw in arcs:
		var arc: Dictionary = raw
		for beat_raw in arc.get("beats", []):
			var beat: Dictionary = beat_raw
			assert_true(str(beat.get("source", "")) != "", "a beat has no source")
			assert_true(str(beat.get("ref", "")) != "", "a beat has no backing ref")
			assert_true(str(beat.get("date", "")) != "", "a beat has no date")
			assert_true(str(beat.get("text", "")) != "", "a beat has no text")
		assert_lte((arc.get("beats", []) as Array).size(), 4,
			"a card carried more than four visible beats")
		assert_eq((arc.get("beats", []) as Array).size() \
			+ int(arc.get("earlier", 0)), int(arc.get("beat_total", 0)),
			"a card lost its earlier beat count")
	var info := WorldPulse.band_of(season.save, club_id)
	assert_true(info.has("next_fixture"), "the band info lost its next fixture")
	var next: Dictionary = info.get("next_fixture", {})
	if not next.is_empty():
		assert_true(str(next.get("id", "")) != "", "the next fixture has no id")
		assert_true(str(next.get("label", "")).begins_with("WATCH"),
			"the next fixture has no watch label")
		assert_true(str(next.get("opponent_abbr", "")) != "",
			"the next fixture has no opponent")
	assert_true(WorldPulseCopy.short_date(date) != "", "the date formatter returned empty")
func test_a_played_season_produces_family_arcs_without_error() -> void:
	var season := _fresh("played_season")
	for i in range(20):
		TestSeasonMint.fast_advance(season)
	WorldPulse.clear_cache()
	var snap := WorldPulse.snapshot(season.save)
	var arcs: Array = snap.get("arcs", [])
	var played_count := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status = 'played';").get("n", 0))
	assert_gte(arcs.size(), 1, "twenty played days (%d fixtures, %s) produced no arcs" % [
		played_count, str(season.save.current_date())])
	var families := {}
	var sources := {}
	for raw in arcs:
		var arc: Dictionary = raw
		families[str(arc.get("family", ""))] = true
		for beat_raw in arc.get("beats", []):
			sources[str((beat_raw as Dictionary).get("source", ""))] = true
	assert_true(families.has("club") or families.has("player") or families.has("hot_seat"),
		"the played season produced no recognised family")
	assert_true(sources.size() >= 1, "no played-season beat carried a source")
func _prev_month(month_key: String) -> String:
	var year := int(month_key.substr(0, 4))
	var month := int(month_key.substr(5, 2)) - 1
	if month <= 0:
		month = 12
		year -= 1
	return "%04d-%02d" % [year, month]

func _date_fixtures() -> Array:
	var out: Array = []
	for raw in PLDatabase.rows(
			"SELECT DISTINCT kickoff FROM league_fixture WHERE competition_id = 'PL' "
			+ "ORDER BY kickoff LIMIT 3;"):
		var fx := PLDatabase.row(
			"SELECT id, kickoff, matchday, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE competition_id = 'PL' AND kickoff = ? ORDER BY id LIMIT 1;",
			[str((raw as Dictionary)["kickoff"])])
		if not fx.is_empty():
			out.append(fx)
	return out

func test_every_arc_branch_emits_a_cited_arc() -> void:
	var season := _fresh("arc_branches")
	var clubs := _clubs("PL")
	var date := str(season.save.current_date())
	var si := season.save.season_index()
	var fxs := _date_fixtures()
	assert_eq(fxs.size(), 3, "the pristine PL calendar has fewer than three dates")
	var f0: Dictionary = fxs[0]
	var f1: Dictionary = fxs[1]
	var f2: Dictionary = fxs[2]
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
		+ "WHERE id = ?;", [str(f0["id"])])
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 1 "
		+ "WHERE id = ?;", [str(f1["id"])])
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 0, away_goals = 1 "
		+ "WHERE id = ?;", [str(f2["id"])])
	var c0 := str(clubs[0])
	var c1 := str(clubs[1])
	var c2 := str(clubs[2])
	var m0 := str(PLDatabase.row(
		"SELECT manager_id FROM club_seat WHERE club_id = ?;", [c0]).get("manager_id", ""))
	var m2 := str(PLDatabase.row(
		"SELECT manager_id FROM club_seat WHERE club_id = ?;", [c2]).get("manager_id", ""))
	PLDatabase.execute(
		"UPDATE club_seat SET state = 'vacant', manager_id = '', caretaker_id = ?, "
		+ "vacant_since = ?, appointed_on = ? WHERE club_id = ?;", [m2, date, date, c0])
	PLDatabase.execute(
		"INSERT OR IGNORE INTO job_news (season_index, date, kind, club_id, manager_id, "
		+ "from_club_id, detail, dedupe_key) VALUES (?, ?, 'sack', ?, ?, '', 'performance', 't-sack');",
		[si, date, c0, m0])
	PLDatabase.execute(
		"UPDATE club_seat SET state = 'vacant', manager_id = '', caretaker_id = '', "
		+ "vacant_since = ?, appointed_on = '2000-01-01' WHERE club_id = ?;", [date, c1])
	PLDatabase.execute(
		"INSERT OR IGNORE INTO job_news (season_index, date, kind, club_id, manager_id, "
		+ "from_club_id, detail, dedupe_key) VALUES (?, ?, 'appoint', ?, ?, '', '', 't-app');",
		[si, date, c2, m2])
	PLDatabase.execute(
		"INSERT OR IGNORE INTO job_news (season_index, date, kind, club_id, manager_id, "
		+ "from_club_id, detail, dedupe_key) VALUES (?, ?, 'trophy', ?, ?, '', 'CUP', 't-cup');",
		[si, date, c2, m2])
	PLDatabase.execute(
		"UPDATE club_finance SET in_arrears = 1, ffp_state = 'compliant', updated_on = ?, "
		+ "season_index = ? WHERE club_id = ?;", [date, si, str(clubs[3])])
	PLDatabase.execute(
		"UPDATE club_finance SET in_arrears = 0, ffp_state = 'breach', updated_on = ?, "
		+ "season_index = ? WHERE club_id = ?;", [date, si, str(clubs[4])])
	var c5 := str(clubs[5])
	PLDatabase.execute(
		"UPDATE club_finance SET in_arrears = 1, ffp_state = 'breach', updated_on = ?, "
		+ "season_index = ? WHERE club_id = ?;", [date, si, c5])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO season_penalty (club_id, competition_id, season_index, points, "
		+ "reason, booked_on, applied, voided, voided_on, god) "
		+ "VALUES (?, 'PL', ?, 4, 'breach', ?, 1, 0, '', '');", [c5, si, date])
	PLDatabase.execute(
		"UPDATE club_finance SET in_arrears = 1, ffp_state = 'compliant', updated_on = '', "
		+ "season_index = ? WHERE club_id = ?;", [si, str(clubs[6])])
	var p8 := _player(season, str(clubs[8]))
	for raw in fxs:
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_form (player_id, fixture_id, kickoff, season_index, "
			+ "rating, goals, assists, yellow, red, own_goal, result) "
			+ "VALUES (?, ?, ?, ?, 8.4, 0, 0, 0, 0, 0, 'D');",
			[p8, str((raw as Dictionary)["id"]), str((raw as Dictionary)["kickoff"]), si])
	assert_true(WorldPulsePlayers._form_arcs({
		"form_rows_by_player": {"x": [{"goals": 0}, {"goals": 0}]}}).is_empty(),
		"a two-row form produced an arc")
	assert_true(WorldPulsePlayers._form_arcs({
		"form_rows_by_player": {"x": [{"rating": 5.0}, {"rating": 5.0}, {"rating": 5.0}]}}
		).is_empty(), "cold form produced an arc")
	var pa := _player(season, str(clubs[9]))
	var pb := _player(season, str(clubs[10]))
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals, assists, yellow, red) VALUES (?, 'PL', ?, ?, 2, 1, 2, 0, 0);",
		[pa, str(clubs[9]), si])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals, assists, yellow, red) VALUES (?, 'PL', ?, ?, 2, 2, 1, 0, 0);",
		[pb, str(clubs[10]), si])
	for row in [[f0, "goal", pa, str(clubs[9])], [f0, "assist", pb, str(clubs[10])],
			[f1, "goal", pb, str(clubs[10])], [f1, "goal", pb, str(clubs[10])],
			[f1, "assist", pa, str(clubs[9])], [f1, "assist", pa, str(clubs[9])]]:
		PLDatabase.execute(
			"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, detail) "
			+ "VALUES (?, 20, ?, ?, ?, '');",
			[str((row[0] as Dictionary)["id"]), str(row[1]), str(row[2]), str(row[3])])
	var pd := _player(season, str(clubs[11]))
	var month := str(f0["kickoff"]).substr(0, 7)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_development (player_id, potential, peak_age, "
		+ "curve_seed, base_ovr) VALUES (?, 80, 27.0, 1, 60);", [pd])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_development_history (player_id, month_key, age_years, "
		+ "ovr) VALUES (?, ?, 18.0, 60);", [pd, _prev_month(month)])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_development_history (player_id, month_key, age_years, "
		+ "ovr) VALUES (?, ?, 18.0, 62);", [pd, month])
	var pt := _player(season, str(clubs[12]))
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_discipline (player_id, competition_id, club_id, "
		+ "yellows, yellow_mark) VALUES (?, 'PL', ?, 4, 0);", [pt, str(clubs[12])])
	for minute in [25, 40]:
		PLDatabase.execute(
			"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, detail) "
			+ "VALUES (?, ?, 'yellow', ?, ?, '');",
			[str(f0["id"]), minute, pt, str(clubs[12])])
	WorldPulse.clear_cache()
	var snap := WorldPulse.snapshot(season.save)
	var arcs := {}
	for raw in snap.get("arcs", []):
		arcs[str((raw as Dictionary).get("arc_key", ""))] = raw
	for key in ["hot_seat|vacancy|" + c0, "hot_seat|vacancy|" + c1,
			"hot_seat|appointment|" + c2, "club|ffp_arrears|" + str(clubs[3]),
			"club|ffp_embargo|" + str(clubs[4]), "club|ffp_points_deduction|" + c5,
			"player|hot_form|" + p8, "player|golden_boot|" + pb + "|PL",
			"player|assist_race|" + pa + "|PL", "player|youngster_breakthrough|" + pd,
			"player|tightrope|" + pt + "|PL"]:
		assert_true(arcs.has(key), "the crafted save missed %s" % key)
	assert_false(arcs.has("club|ffp_arrears|" + str(clubs[6])),
		"a beatless crisis emitted an arc")
	assert_eq(str(((arcs["hot_seat|vacancy|" + c0] as Dictionary)["beats"] as Array)[0].get(
		"source", "")), "job_news", "the vacancy news beat lost its source")
	assert_eq(str(((arcs["hot_seat|vacancy|" + c1] as Dictionary)["beats"] as Array)[0].get(
		"source", "")), "club_seat", "the seat vacancy beat lost its source")
	assert_true(WorldPulsePlayers._race_arc({}, "PL", "goals", {"goals": []}).is_empty(),
		"a one-horse race emitted an arc")
	assert_true(WorldPulsePlayers._tightrope_arc({"yellow_events": []},
		{"player_id": "x", "competition_id": "PL"}).is_empty(),
		"an eventless tightrope emitted an arc")
	assert_eq(WorldPulsePlayers._leader({}, {}), "", "an empty race named a leader")
	assert_true(WorldPulsePlayers._dev_arc({}, "x", [{"month_key": "2026-11", "ovr": 70,
		"age_years": 30.0, "peak_age": 27.0, "base_ovr": 60}], "").is_empty(),
		"a veteran breakthrough emitted an arc")
	assert_eq(str(WorldPulseClubs._club_info({"clubs": {}, "league": {}, "next_by": {}},
		"X").get("club_id", "")), "X",
		"the club info fallback lost its id")

func test_optional_tables_swing_and_copy_branches_are_safe() -> void:
	var season := _fresh("guards")
	var date := str(season.save.current_date())
	assert_true(WorldPulse.bands(null).is_empty(), "bands(null) answered rows")
	assert_true((WorldPulse.snapshot(null).get("arcs", []) as Array).is_empty(),
		"snapshot(null) emitted arcs")
	assert_true(WorldPulse.jobs_pressure(null).is_empty(), "jobs_pressure(null) answered rows")
	assert_eq(JobPressure.band_for({}, 1.0, 10, date), "", "an empty seat took a band")
	assert_false(JobPressure.honeymoon({}, date), "an empty appointment was a honeymoon")
	assert_eq(JobPressure.days_between("", ""), 0, "an invalid day count slipped")
	assert_eq(JobPressure.days_between("bad", "bad"), 0, "a malformed day count slipped")
	assert_true(JobPressure.batch([]).is_empty(), "an empty batch answered")
	assert_true(JobPressure.batch(["", ""]).is_empty(), "a blank id batch answered")
	assert_true(JobPressure.batch(["NOPE"]).has("NOPE"), "an unknown id left the batch")
	assert_eq(JobPressure.pressure_of("NOPE"), 0.0, "an unknown club carried pressure")
	assert_eq(YellowCards.last_matchday(""), 0, "an empty competition had a matchday")
	assert_eq(YellowCards.yellow_cutoffs("PL").size(), 3, "the PL cutoffs lost a step")
	assert_false(YellowCards.tightrope(4, 0, 10, 38).is_empty(), "a one-away card missed")
	assert_true(YellowCards.tightrope(4, 0, 20, 38).is_empty(), "a passed cutoff stayed live")
	assert_true(YellowCards.tightrope(3, 0, 10, 38).is_empty(), "a two-away card fired")
	var club_id := str(_clubs("PL")[0])
	var club_row := {"name": "Alpha", "abbr": "ALP", "competition_id": "PL"}
	var opp_row := {"name": "Beta", "abbr": "BET", "competition_id": "PL"}
	var info := {"club_id": "A", "club_name": "Alpha", "club_abbr": "ALP",
		"competition_id": "PL", "competition_name": "PL", "position": 2, "target": 1,
		"next_fixture": {}}
	var ctx := {"clubs": {"A": club_row, "B": opp_row},
		"league": {"A": {"position": 2}}, "bands": {"A": info}, "played_by": {"A": []},
		"date": date}
	var by_md := {}
	for md in range(1, 6):
		ctx["played_by"]["A"].append({"id": "F%d" % md, "kickoff": "2026-08-0%d" % md,
			"matchday": md, "home_club_id": "A", "away_club_id": "B",
			"home_goals": 2, "away_goals": 0})
		by_md[md] = {"A": 6 - md, "B": 1}
	var climb := WorldPulseClubs._swing_arc(ctx, "PL", "A", 6, 0, {"A": 1}, by_md)
	assert_true(str(climb.get("headline", "")).contains("CLIMB"),
		"a table climb lost its headline")
	var plunge := WorldPulseClubs._swing_arc(ctx, "PL", "A", -6, 0, {"A": 8}, by_md)
	assert_true(str(plunge.get("headline", "")).contains("PLUNGE"),
		"a table plunge lost its headline")
	PLDatabase.execute("DROP TABLE club_finance;")
	assert_true(JobPressure.batch([club_id]).has(club_id),
		"the batch lost a club without finance")
	assert_eq(JobPressure.target_position(club_id, "PL"), 1,
		"the target without finance was not one")
	for table in ["job_news", "season_penalty", "club_seat", "player_form",
			"league_player_stat", "match_event", "league_discipline",
			"player_development_history", "player_development", "league_rules",
			"competition"]:
		PLDatabase.execute("DROP TABLE IF EXISTS %s;" % table)
	assert_eq(YellowCards.last_matchday("PL"), 38, "the matchday fallback drifted")
	PLDatabase.execute("DROP TABLE league_table;")
	WorldPulse.clear_cache()
	var snap := WorldPulse.snapshot(season.save)
	assert_true((snap.get("arcs", []) as Array).is_empty(),
		"a stripped save emitted arcs")
	var copy := WorldPulseCopy
	assert_eq(copy.safe_text(null), "", "safe_text(null) drifted")
	assert_eq(copy.safe_text("<null>"), "", "safe_text(<null>) drifted")
	assert_eq(copy.band_label("x_y"), "X Y", "an unknown band label drifted")
	assert_eq(copy.family_label("x"), "X", "an unknown family label drifted")
	assert_eq(copy.severity_label("x_y"), "X Y", "an unknown severity label drifted")
	assert_eq(copy.category_label("x"), "X", "an unknown category label drifted")
	assert_eq(copy.lens_label("x"), "X", "an unknown lens label drifted")
	assert_eq(copy.short_date(""), "", "an empty date drifted")
	assert_eq(copy.short_date("2026-12"), "DEC 2026", "a month short date drifted")
	assert_eq(copy.short_date("2026-13-01"), "2026-13-01", "a bad month drifted")
	assert_eq(copy.short_date("2026-12-17"), "17 DEC", "a day short date drifted")
	assert_eq(copy.month_label("bad"), "BAD", "a bad month label drifted")
	assert_eq(copy.month_label("2026-13"), "2026-13", "a bad month key drifted")
	assert_eq(copy.ordinal(0), "—", "a zero ordinal drifted")
	for pair in [[1, "1ST"], [2, "2ND"], [3, "3RD"], [11, "11TH"], [21, "21ST"]]:
		assert_eq(copy.ordinal(int(pair[0])), str(pair[1]), "an ordinal drifted")
	assert_eq(copy.position_label(0, 0), "—", "an empty position drifted")
	assert_eq(copy.position_label(0, 5), "— (TGT 5TH)", "a no-game position drifted")
	assert_eq(copy.form_label(1, 2, 3), "1W 2D 3L", "the form label drifted")
	assert_eq(copy.watch_label("liv", "2026-12-20", true),
		"WATCHING · vs LIV 20 DEC", "the watching label drifted")
	assert_eq(copy.footer_text(34, 12),
		"SHOWING TOP 12 OF 34 ARCS · FILTER BY CATEGORY TO SEE MORE", "the footer drifted")
	assert_eq(str(copy.empty_view("my_teams", "all", false, 0)["text"]),
		"NO FOLLOWED TEAMS · FOLLOW CLUBS OR PLAYERS TO TRACK THEIR ARCS", "empty 1 drifted")
	assert_eq(str(copy.empty_view("my_teams", "all", true, 0)["text"]),
		"NO ARCS FOR YOUR TEAMS · SWITCH TO WORLD TO BROWSE ALL LEAGUES", "empty 2 drifted")
	assert_eq(str(copy.empty_view("world", "clubs", true, 2)["text"]),
		"NO CLUBS ARCS RIGHT NOW", "empty 3 drifted")
	assert_eq(str(copy.empty_view("world", "all", true, 2)["text"]),
		"NO ARCS · THE WORLD IS QUIET", "empty 4 drifted")
	assert_eq(copy.result_text(2, 1, true, "liv", 0), "Beat LIV 2-1", "win copy drifted")
	assert_eq(copy.result_text(1, 1, false, "liv", 2), "Drew 1-1 with LIV away; 2ND",
		"draw copy drifted")
	assert_eq(copy.result_text(0, 1, true, "liv", 3), "Lost 0-1 at home vs LIV; 3RD",
		"loss copy drifted")
	assert_eq(copy.swing_text(2, 1, true, "liv", 3, true), "Beat LIV 2-1; up to 3RD",
		"swing up drifted")
	assert_eq(copy.swing_text(1, 1, true, "liv", 0, false), "Drew 1-1 with LIV", "swing draw drifted")
	assert_eq(copy.swing_text(0, 1, false, "liv", 4, false), "Lost 0-1 vs LIV; down to 4TH",
		"swing down drifted")
	assert_eq(copy.news_text("trophy", "x", "cup"), "Won CUP", "a trophy line drifted")
	assert_eq(copy.news_text("sack", "x", "performance"), "Sacked X (performance)",
		"a sack line drifted")
	assert_eq(copy.news_text("appoint", "x", ""), "Appointed X", "an appoint line drifted")
	assert_eq(copy.yellow_text(4, "eve", 0), "4TH yellow vs EVE", "a yellow line drifted")
	assert_eq(copy.yellow_text(4, "eve", 20), "4TH yellow vs EVE 20'", "a timed yellow drifted")
	assert_eq(copy.form_text(2, 0, 8.0, "W", "liv", 2, 1),
		"Scored 2 in a 2-1 W vs LIV", "a goals form line drifted")
	assert_eq(copy.form_text(0, 1, 8.0, "D", "liv", 1, 1),
		"Assisted 1 in a 1-1 D vs LIV", "an assist form line drifted")
	assert_eq(copy.form_text(0, 0, 7.2, "L", "liv", 0, 1),
		"Rated 7.2 in a 0-1 L vs LIV", "a rating form line drifted")
	assert_eq(copy.breakthrough_text(60, 62, "2026-11"), "OVR 60 → 62 in NOV 2026",
		"a breakthrough line drifted")
	assert_eq(copy.penalty_text(4, 1, "breach"), "4-point deduction applied (BREACH)",
		"an applied penalty drifted")
	assert_eq(copy.penalty_text(4, 0, ""), "4-point FFP charge booked",
		"a booked penalty drifted")

func test_batched_queries_do_not_scale_with_nations() -> void:
	var single := _fresh("batch_pl")
	var multi := _fresh("batch_multi", MULTI_PRISTINE)
	WorldPulse.clear_cache()
	var before := PLDatabase.query_count
	WorldPulse.snapshot(single.save)
	var single_queries := PLDatabase.query_count - before
	WorldPulse.clear_cache()
	before = PLDatabase.query_count
	WorldPulse.snapshot(multi.save)
	var multi_queries := PLDatabase.query_count - before
	assert_lte(single_queries, 50, "the single-nation snapshot ran %d queries" % single_queries)
	assert_lte(multi_queries, 50, "the multi-nation snapshot ran %d queries" % multi_queries)
	assert_lte(multi_queries, single_queries + 8,
		"the snapshot scaled from %d to %d queries across nations" % [
			single_queries, multi_queries])
	WorldPulse.clear_cache()
	before = PLDatabase.query_count
	WorldPulse.bands(single.save)
	var single_bands := PLDatabase.query_count - before
	WorldPulse.clear_cache()
	before = PLDatabase.query_count
	WorldPulse.bands(multi.save)
	var multi_bands := PLDatabase.query_count - before
	assert_lte(single_bands, 15, "the single-nation bands ran %d queries" % single_bands)
	assert_lte(multi_bands, 15, "the multi-nation bands ran %d queries" % multi_bands)
	assert_lte(multi_bands, single_bands + 4,
		"the band load scaled from %d to %d queries across nations" % [
			single_bands, multi_bands])
