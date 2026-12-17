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
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeason.create("_world_pulse_pristine", "generated", "fixture_days",
		SEED, ["PL"], false)
	assert_not_null(built, "the pulse pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()
	var multi := LeagueSeason.create("_world_pulse_multi", "generated", "fixture_days",
		MULTI_SEED, ["PL", "LL", "BL"], false)
	assert_not_null(multi, "the pulse multi-nation pristine season was not created")
	TestSeasonMint.snapshot(multi, SAVE_DIR, MULTI_PRISTINE)
	multi.close()
	pristine_ready = true
	WorldPulse.clear_cache()

func after_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true
	for season in opened:
		(season as LeagueSeason).close()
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

func _fresh(name: String, file: String = PRISTINE) -> LeagueSeason:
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

func _club(season: LeagueSeason, index: int = 0) -> String:
	return str(_clubs(str(season.save.actives[0]))[index])


func _seed_results(season: LeagueSeason, club_id: String) -> void:
	var rows := PLDatabase.rows(
		"SELECT id FROM league_fixture WHERE competition_id = 'PL' "
		+ "AND (home_club_id = ? OR away_club_id = ?) "
		+ "ORDER BY kickoff, kickoff_time, id LIMIT 4;", [club_id, club_id])
	for raw in rows:
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
			+ "WHERE id = ?;", [str((raw as Dictionary)["id"])])

func _player(season: LeagueSeason, club_id: String, index: int = 0) -> String:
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
