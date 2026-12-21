extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_uefa_ledger")
var CACHE_DIR := TestScratch.dir("cache_uefa_ledger")
const SEED := 909091

var season: LeagueSeason = null
var played := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeason.create("_uefa_ledger", "generated", "fixture_days", SEED,
		["PL"], false, [], true)
	assert_not_null(season, "no ledger season")


func after_all() -> void:
	if season != null:
		season.close()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func test_settlement_writes_a_club_ledger() -> void:
	_play_once()
	var settled := LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	assert_true(bool(settled.get("ok", true)), "settlement refused a played competition")
	assert_gte(int(settled["written"]), 30, "settlement wrote no club rows")
	var total := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM uefa_club_coefficient WHERE season_index = 0;")
	assert_eq(int(total["n"]), int(settled["written"]), "the ledger row count drifted")
	for row in PLDatabase.rows(
			"SELECT club_id, total, match_points, bonus FROM uefa_club_coefficient "
			+ "WHERE season_index = 0;"):
		assert_gte(float(row["total"]), float(row["match_points"]),
			"%s earned less than its match points" % row["club_id"])
		assert_lte(float(row["total"]), float(row["match_points"]) + float(row["bonus"]) + 3.0,
			"%s total outran its parts by more than the minimum" % row["club_id"])


func test_the_association_coefficient_divides_by_clubs_entered() -> void:
	_play_once()
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var unmatched := 0
	for row in PLDatabase.rows(
			"SELECT association, club_points, clubs_entered, coefficient "
			+ "FROM uefa_association_coefficient WHERE season_index = 0;"):
		var expected := snappedf(float(row["club_points"]) /
			float(maxi(int(row["clubs_entered"]), 1)), 0.001)
		if absf(expected - float(row["coefficient"])) > 0.002:
			unmatched += 1
	assert_eq(unmatched, 0, "an association coefficient does not divide by clubs entered")


func test_the_five_seasons_window_is_never_short() -> void:
	_play_once()
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var five := LeagueUefaCoefficients.five_year(season.save, 0)
	assert_gte(five.size(), 50, "the five-season window lost associations")
	for iso in five.keys():
		assert_gt(float(five[iso]), 0.0, "%s read an empty five-season total" % iso)


func test_the_seeding_value_lifts_a_weak_club_to_the_association_floor() -> void:
	var club := float(2.0)
	var association := float(40.0)
	assert_almost_eq(LeagueUefaCoefficients.seeding_value(club, association), 8.0, 0.0001,
		"the association floor did not lift a weak club")
	assert_almost_eq(LeagueUefaCoefficients.seeding_value(association, club), 40.0, 0.0001,
		"a strong club took the floor instead of its own total")


func test_the_pots_read_monotonic_in_the_seeding_value() -> void:
	_play_once()
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var clubs: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT club_id FROM uefa_club_coefficient WHERE season_index = 0;"):
		clubs.append(str(row["club_id"]))
	var values := LeagueUefaCoefficients.seeding_values(season.save, 0)
	var order := LeagueUefaPots.ranked(season.save, "UCL", 0, clubs)
	for index in range(1, order.size()):
		var previous := float(values.get(str(order[index - 1]), 0.0))
		var current := float(values.get(str(order[index]), 0.0))
		assert_gte(previous + 0.0001, current,
			"the pot order climbs above a better seeding value at %d" % index)


func test_the_table_owner_reads_the_same_club_window() -> void:
	_play_once()
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var owned := LeagueUefaTable.club_five_year(season.save, 0)
	var delegated := LeagueUefaCoefficients.club_five_year(season.save, 0)
	assert_false(owned.is_empty(), "the table owner read no club window")
	assert_eq(owned, delegated, "the table owner and coefficients read different windows")


func test_a_reload_reproduces_the_ledger() -> void:
	_play_once()
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var before := PLDatabase.rows(
		"SELECT club_id, total FROM uefa_club_coefficient WHERE season_index = 0 "
		+ "ORDER BY club_id;")
	season.save.reload()
	var after := PLDatabase.rows(
		"SELECT club_id, total FROM uefa_club_coefficient WHERE season_index = 0 "
		+ "ORDER BY club_id;")
	assert_eq(before.size(), after.size(), "a reload changed the ledger row count")
	for index in range(before.size()):
		assert_eq(float((before[index] as Dictionary)["total"]),
			float((after[index] as Dictionary)["total"]),
			"a reload changed a club's coefficient")


func _play_once() -> void:
	if played:
		return
	_play_through("UCL")
	played = true


func _play_through(competition_id: String) -> void:
	TestUefaMint.until_stage(season, competition_id, LeagueUefa.LEAGUE_STAGE)
	for rid in LeagueUefa.round_ids(competition_id):
		var round_id := str(rid)
		if not LeagueUefa.has_stage(competition_id, round_id):
			continue
		_play(competition_id, round_id)


func _play(competition_id: String, round_id: String) -> void:
	if round_id == LeagueUefa.LEAGUE_STAGE:
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
			+ "WHERE competition_id = ? AND stage = ?;", [competition_id, round_id])
		season.record.standings.recompute()
	else:
		PLDatabase.execute(
			"UPDATE cup_tie SET home_goals = 2, away_goals = 1, winner_club_id = home_club_id "
			+ "WHERE competition_id = ? AND round_id = ?;", [competition_id, round_id])
		if LeagueEurope.KO_ROUNDS.has(round_id):
			LeagueUefaKnockout.after_round(season, competition_id, round_id)
