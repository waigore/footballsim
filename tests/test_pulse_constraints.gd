extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_pulse_constraints")
var CACHE_DIR := TestScratch.dir("cache_pulse_constraints")
const PRISTINE_A := "pulse_a.sqlite"
const PRISTINE_B := "pulse_b.sqlite"
const SEED_A := 3371
const SEED_B := 3372
const FUZZ_SEED := 3375
const FUZZ_ITERATIONS := 8

var opened: Array = []


func before_all() -> void:
	PulseConstraints.assert_on_breach = false
	JobsConstraints.assert_on_breach = false
	MarketConstraints.assert_on_breach = false
	SeasonAdvanceConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeason.create("_pulse_a", "generated", "fixture_days", SEED_A,
		["PL"], false)
	assert_not_null(built, "the pulse constraint pristine A was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE_A)
	built.close()
	built = LeagueSeason.create("_pulse_b", "generated", "fixture_days", SEED_B,
		["PL", "LL"], false)
	assert_not_null(built, "the pulse constraint pristine B was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE_B)
	built.close()
	WorldPulse.clear_cache()


func after_all() -> void:
	PulseConstraints.assert_on_breach = false
	JobsConstraints.assert_on_breach = true
	MarketConstraints.assert_on_breach = true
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


func _fresh(name: String, which: String = "a") -> LeagueSeason:
	var file := PRISTINE_A if which == "a" else PRISTINE_B
	var season := TestSeasonMint.restore(SAVE_DIR, name, file)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	WorldPulse.clear_cache()
	return season


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str((item as Dictionary).get("id", ""))):
			out.append(str((item as Dictionary).get("id", "")))
	return out


func _clubs(comp: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;", [comp]):
		out.append(str(row["id"]))
	return out


func _player(season: LeagueSeason, club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;",
		[club_id]).get("id", ""))


func _prev_month(month_key: String) -> String:
	var year := int(month_key.substr(0, 4))
	var month := int(month_key.substr(5, 2)) - 1
	if month <= 0:
		month = 12
		year -= 1
	return "%04d-%02d" % [year, month]


func _assert_green(season: LeagueSeason, label: String) -> void:
	var bands := PulseConstraints.scan("bands")
	assert_true(bool(bands.get("ok", false)),
		"%s bands reported %s" % [label, JSON.stringify(bands)])
	var cards := PulseConstraints.scan("cards")
	assert_true(bool(cards.get("ok", false)),
		"%s cards reported %s" % [label, JSON.stringify(cards)])


func test_the_registry_reads_three_predicates_and_mirrors_the_page() -> void:
	var counts := PulseConstraints.registry_counts()
	assert_eq(int(counts["total"]), 3, "the registry should hold three predicates")
	assert_eq(int(counts["checked"]), 3, "every predicate needs a tier")
	assert_eq(int(counts["deferred"]), 0, "no pulse predicate is deferred")
	assert_eq(PulseConstraints.checked_ids().size(), 3,
		"every tiered predicate needs a check")
	assert_eq(PulseConstraints.deferred().size(), 0, "pulse defers nothing")
	var registry_text := FileAccess.get_file_as_string("res://data/pulse_constraints.json")
	var page_text := FileAccess.get_file_as_string("res://data/pulse_constraints.md")
	for raw_id in ["C-PULSE-01", "C-PULSE-02", "C-PULSE-03"]:
		assert_true(registry_text.contains(raw_id), "the registry is missing %s" % raw_id)
		assert_true(page_text.contains("| %s |" % raw_id),
			"the prose mirror is missing %s" % raw_id)


func test_the_clean_save_passes_both_scopes() -> void:
	var season := _fresh("clean_a")
	_assert_green(season, "clean")
	var season_b := _fresh("clean_b", "b")
	_assert_green(season_b, "clean multi-nation")


func test_the_oracle_covers_every_arc_family_and_beat_source() -> void:
	var season := _fresh("families")
	var clubs := _clubs("PL")
	var date := str(season.save.current_date())
	var season_index := season.save.season_index()
	var brink := str(clubs[0])
	PLDatabase.execute(
		"UPDATE league_table SET played = 10, won = 0, drawn = 0, lost = 10, "
		+ "points = 0, gf = 2, ga = 30 WHERE club_id = ?;", [brink])
	PLDatabase.execute(
		"UPDATE club_seat SET board_patience = 0.35, appointed_on = '2000-01-01' "
		+ "WHERE club_id = ?;", [brink])
	PLDatabase.execute(
		"UPDATE club_finance SET reputation = (SELECT MAX(reputation) FROM club_finance "
		+ "WHERE club_id IN (SELECT id FROM club WHERE competition_id = 'PL')) "
		+ "WHERE club_id = ?;", [brink])
	for row in PLDatabase.rows(
			"SELECT id FROM league_fixture WHERE competition_id = 'PL' "
			+ "AND (home_club_id = ? OR away_club_id = ?) "
			+ "ORDER BY kickoff, kickoff_time, id LIMIT 4;", [brink, brink]):
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
			+ "WHERE id = ?;", [str(row["id"])])
	var fixtures := PLDatabase.rows(
		"SELECT id, matchday, kickoff FROM league_fixture WHERE competition_id = 'PL' "
		+ "ORDER BY kickoff, kickoff_time, id LIMIT 4;")
	assert_eq(fixtures.size(), 4, "the pristine save is missing league fixtures")
	var form_club := str(clubs[1])
	var form_player := _player(season, form_club)
	for i in range(3):
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_form (player_id, fixture_id, kickoff, season_index, "
			+ "rating, goals, assists, yellow, red, own_goal, result) "
			+ "VALUES (?, ?, ?, ?, 8.2, 1, 0, 0, 0, 0, 'W');",
			[form_player, str((fixtures[i] as Dictionary)["id"]),
			 str((fixtures[i] as Dictionary)["kickoff"]), season_index])
	var dev_club := str(clubs[2])
	var dev_player := _player(season, dev_club)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_development (player_id, potential, peak_age, "
		+ "curve_seed, base_ovr) VALUES (?, 80, 27.0, 1, 60);", [dev_player])
	var season_month := str((fixtures[0] as Dictionary)["kickoff"]).substr(0, 7)
	var prior_month := _prev_month(season_month)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_development_history (player_id, month_key, "
		+ "age_years, ovr) VALUES (?, ?, 18.0, 60);", [dev_player, prior_month])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_development_history (player_id, month_key, "
		+ "age_years, ovr) VALUES (?, ?, 18.0, 62);", [dev_player, season_month])
	var crisis_club := str(clubs[3])
	PLDatabase.execute(
		"UPDATE club_finance SET in_arrears = 1, ffp_state = 'breach', updated_on = ?, "
		+ "season_index = ? WHERE club_id = ?;", [date, season_index, crisis_club])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO season_penalty (club_id, competition_id, season_index, "
		+ "points, reason, booked_on, applied, voided, voided_on, god) "
		+ "VALUES (?, 'PL', ?, 4, 'breach', ?, 1, 0, '', '');",
		[crisis_club, season_index, date])
	var tight_club := str(clubs[4])
	var tight_player := _player(season, tight_club)
	var played_fixture := str((fixtures[0] as Dictionary)["id"])
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
		+ "WHERE id = ?;", [played_fixture])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_discipline (player_id, competition_id, club_id, "
		+ "yellows, yellow_mark) VALUES (?, 'PL', ?, 4, 0);",
		[tight_player, tight_club])
	PLDatabase.execute(
		"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, detail) "
		+ "VALUES (?, 33, 'yellow', ?, ?, '');",
		[played_fixture, tight_player, tight_club])
	var race_club := str(clubs[5])
	var race_other := str(clubs[6])
	var race_a := _player(season, race_club)
	var race_b := _player(season, race_other)
	var fixture_a := str((fixtures[1] as Dictionary)["id"])
	var fixture_b := str((fixtures[2] as Dictionary)["id"])
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
		+ "WHERE id = ?;", [fixture_a])
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 0, away_goals = 2 "
		+ "WHERE id = ?;", [fixture_b])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals, assists, yellow, red) "
		+ "VALUES (?, 'PL', ?, ?, 1, 1, 0, 0, 0);", [race_a, race_club, season_index])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals, assists, yellow, red) "
		+ "VALUES (?, 'PL', ?, ?, 2, 2, 0, 0, 0);", [race_b, race_other, season_index])
	PLDatabase.execute(
		"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, detail) "
		+ "VALUES (?, 20, 'goal', ?, ?, '');", [fixture_a, race_a, race_club])
	PLDatabase.execute(
		"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, detail) "
		+ "VALUES (?, 30, 'goal', ?, ?, '');", [fixture_b, race_b, race_other])
	PLDatabase.execute(
		"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, detail) "
		+ "VALUES (?, 70, 'goal', ?, ?, '');", [fixture_b, race_b, race_other])
	JobAppoint.sack(season.save, str(clubs[7]), date, "performance")
	WorldPulse.clear_cache()
	var snap := WorldPulse.snapshot(season.save)
	var families := {}
	var sources := {}
	for raw in snap.get("arcs", []):
		var arc: Dictionary = raw
		families[str(arc.get("family", ""))] = true
		for beat_raw in arc.get("beats", []):
			sources[str((beat_raw as Dictionary).get("source", ""))] = true
	assert_true(families.has("hot_seat"), "the crafted save produced no hot-seat arc")
	assert_true(families.has("club"), "the crafted save produced no club arc")
	assert_true(families.has("player"), "the crafted save produced no player arc")
	for source in ["league_fixture", "player_form", "match_event", "job_news",
			"season_penalty", "club_finance", "player_development_history"]:
		assert_true(sources.has(source),
			"no crafted beat cited %s (got %s)" % [source, str(sources.keys())])
	_assert_green(season, "families")


func test_seeded_fuzz_over_two_saves_keeps_both_scopes_green() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	for which in ["a", "b"]:
		var season := _fresh("fuzz_" + which, which)
		var comps: Array = season.save.actives
		var comp := str(comps[0])
		var clubs: Array = _clubs(comp)
		for iteration in range(FUZZ_ITERATIONS):
			var club_id := str(clubs[rng.randi_range(0, clubs.size() - 1)])
			var followed := rng.randf() < 0.5
			season.set_interest(club_id, followed)
			var player_id := _player(season, club_id)
			if player_id != "" and rng.randf() < 0.5:
				season.set_player_interest(player_id, rng.randf() < 0.5)
			var patience := 0.35 + 0.40 * rng.randf()
			var played := rng.randi_range(0, 14)
			var points := rng.randi_range(0, played * 3)
			var won := rng.randi_range(0, played)
			var drawn := rng.randi_range(0, played - won)
			var lost := played - won - drawn
			PLDatabase.execute(
				"UPDATE club_seat SET board_patience = ?, appointed_on = '2000-01-01' "
				+ "WHERE club_id = ?;", [patience, club_id])
			PLDatabase.execute(
				"UPDATE league_table SET played = ?, won = ?, drawn = ?, lost = ?, "
				+ "points = ? WHERE club_id = ? AND competition_id = ?;",
				[played, won, drawn, lost, points, club_id, comp])
			if rng.randf() < 0.4:
				PLDatabase.execute(
					"UPDATE club_finance SET in_arrears = ?, ffp_state = ?, updated_on = ?, "
					+ "season_index = ? WHERE club_id = ?;",
					[1 if rng.randf() < 0.5 else 0,
					 "breach" if rng.randf() < 0.5 else "compliant",
					 str(season.save.current_date()), season.save.season_index(), club_id])
			_assert_green(season, "fuzz %s iteration %d" % [which, iteration])
