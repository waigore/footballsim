extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_availability_fuzz_670")
var CACHE_DIR := TestScratch.dir("cache_availability_fuzz_670")
const SEED := 6670
const COMP := "PL"
const CUP := "FAC"
const COMPETITIONS := ["PL", "CH", "BL"]
const ITERATIONS := 30

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	AvailabilityConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_availability_fuzz_pristine", "generated", "fixture_days",
		SEED, COMPETITIONS, false)
	assert_not_null(built, "the availability fuzz pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	AvailabilityConstraints.assert_on_breach = true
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
	assert_true(pristine_ready, "the availability fuzz pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY name LIMIT 1;",
		[COMP]).get("id", ""))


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
	PLRepository.shared().invalidate()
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
	var season := _fresh("fuzz")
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
	var season := _fresh("fuzz_heal")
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
		var next := FixtureCalendar.add_days(date, span)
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
			assert_eq(str(row.get("due_on", "")), FixtureCalendar.add_days(next, remaining),
				"the seeded return date does not follow the days left")
		date = next
	assert_eq(remaining, 0, "the seeded moves never reached the return day")


func test_a_seeded_corpus_carries_open_injuries_across_the_season_boundary() -> void:
	var season := _fresh("fuzz_boundary")
	var club := _club()
	var roster := _roster(club)
	assert_gte(roster.size(), 6, "the club has too few players to seed a boundary")
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 4404
	var heal_from := "2027-06-01"
	var crossing := 41
	var heal_to := FixtureCalendar.add_days(heal_from, crossing)
	season.save.set_date(heal_from)
	var seeded := {}
	for index in range(6):
		var player := str(roster[index])
		var days := rng.randi_range(85, 240)
		var rate := rng.randf_range(SeasonAvailability.RATE_MIN, SeasonAvailability.RATE_MAX)
		SeasonAvailability.injure(player, club, heal_from, "severe", days, rate)
		seeded[player] = {"days": days, "rate": rate}
	PLRepository.shared().invalidate()
	AvailabilityConstraintScopes.snapshot_boundary_prior(season)
	var report := AvailabilityConstraints.scan("boundary")
	assert_true(bool(report.get("ok", false)),
		"the seeded boundary reported before the wipe %s"
		% JSON.stringify(report.get("breaches")))
	assert_true(SeasonArchive.clear_live(season), "the boundary did not run")
	PLRepository.shared().invalidate()
	var clean := AvailabilityConstraints.scan("boundary")
	assert_true(bool(clean.get("ok", false)),
		"clear_live wiped an open injury: %s" % JSON.stringify(clean.get("breaches")))
	SeasonAvailability.day_tick(heal_from, heal_to)
	season.save.set_date(heal_to)
	PLRepository.shared().invalidate()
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
		assert_eq(str(row.get("due_on", "")), FixtureCalendar.add_days(heal_to, left),
			"%s's carried return date does not follow its days left" % str(player))
		assert_true(SeasonAvailability.unavailable(club).has(str(player)),
			"%s's carried injury no longer keeps him OUT" % str(player))
	assert_gte(survived, 1, "the seed healed every injury before the boundary")
	assert_true(survived + finished == seeded.size(),
		"an injury neither survived nor finished")


func test_the_same_seed_draws_the_same_masks() -> void:
	var season := _fresh("fuzz_seed")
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
	var season := _fresh("fuzz_lengths")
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
	var season := _fresh("fuzz_rehome")
	var club := _club()
	var roster := _roster(club)
	var league := SeasonAvailability.league_of(club)
	var abroad := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'LL' AND stub = 0 ORDER BY name LIMIT 1;")
		.get("id", ""))
	assert_true(abroad != "", "the save carries no La Liga club")
	var count := mini(roster.size(), 6)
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
