extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_league_tie")
var CACHE_DIR := TestScratch.dir("cache_test_league_tie")
const SEED := 9043
const ITALIAN := ["SA", "SB"]

var season: LeagueSeason = null

func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = LeagueSeason.create("Tie Pair", "generated", "fixture_days", SEED, ITALIAN)
	assert_not_null(season, "the tie season was not created")

func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()

func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))

func _pair(competition_id: String) -> Array:
	var table := season.record.standings.table(competition_id)
	var high := {"club_id": str(table[2]["club_id"]), "name": str(table[2]["club_name"]),
		"position": 3, "points": 70}
	var low := {"club_id": str(table[5]["club_id"]), "name": str(table[5]["club_name"]),
		"position": 6, "points": 60}
	return [high, low]

func test_the_seed_is_the_models_key() -> void:
	var expected := int(season.rng.seed) + LeagueTie.hash_key("SB|FINAL|A|B")
	assert_eq(LeagueTie.seed_for(season, "SB", "FINAL", "A", "B"), expected,
		"the tie seed no longer reads the season plus the key hash")
	assert_eq(LeagueTie.hash_key("playout|SB"), LeagueTie.hash_key("playout|SB"),
		"the key hash drifted between calls")
	assert_true(LeagueTie.hash_key("playout|SA") != LeagueTie.hash_key("playout|SB"),
		"two competitions share one key hash")

func test_one_leg_puts_the_higher_place_at_home() -> void:
	var pair := _pair("SB")
	var tie := LeagueTie.one_leg(season, "SB", "P1", pair[0], pair[1])
	var legs: Array = tie["legs"]
	assert_eq(legs.size(), 1, "a one-leg tie played more than one leg")
	assert_eq(str(legs[0]["home"]), str((pair[0] as Dictionary)["club_id"]),
		"the one-leg tie is not at the higher place")
	var goals := int(tie["home_goals"]) + int(tie["away_goals"])
	assert_eq(goals, int(legs[0]["home_goals"]) + int(legs[0]["away_goals"]),
		"the one-leg tie aggregates its own leg twice")
	var same := LeagueTie.one_leg(season, "SB", "P1", pair[0], pair[1])
	assert_eq(same, tie, "a one-leg tie moved between runs of one seed")

func test_the_aggregate_names_a_winner_and_a_loser() -> void:
	var pair := _pair("SB")
	var tie := LeagueTie.aggregate(season, "SB", "SEMI-FINAL 1", pair[0], pair[1], 2)
	var legs: Array = tie["legs"]
	assert_eq(legs.size(), 2, "an aggregate tie is not two legs")
	assert_eq(str(legs[0]["home"]), str((pair[1] as Dictionary)["club_id"]),
		"the first leg is not at the lower place")
	assert_eq(str(legs[1]["home"]), str((pair[0] as Dictionary)["club_id"]),
		"the return is not at the higher place")
	assert_true(str(tie["winner_club_id"]) in [
		str((pair[0] as Dictionary)["club_id"]), str((pair[1] as Dictionary)["club_id"])],
		"the aggregate winner is not one of the two clubs")
	assert_true(str(tie["loser_club_id"]) != str(tie["winner_club_id"]),
		"the aggregate names one club twice")
	assert_true(str(tie["decided_by"]) in ["aggregate", "extra time", "higher place"],
		"an aggregate without a points law took penalties")
	assert_eq(str(tie["conditions_key"]), "playoffs|SB|SEMI-FINAL 1|%s|%s" % [
		str((pair[0] as Dictionary)["club_id"]), str((pair[1] as Dictionary)["club_id"])],
		"the aggregate does not publish its weather key")
	assert_true(str(tie["text"]).begins_with(str((pair[0] as Dictionary)["name"])),
		"the aggregate reading does not open on the higher place")

func test_the_side_reads_the_bracket() -> void:
	var pair := _pair("SB")
	var seeds := [pair[0], pair[1]]
	assert_eq(LeagueTie.side(seeds, str((pair[0] as Dictionary)["club_id"])), pair[0],
		"the side did not find the seed")
	assert_eq(LeagueTie.side(seeds, "NONE"), pair[1],
		"an unknown side did not fall back to the last seed")
	var tie := LeagueTie.aggregate(season, "SB", "SEMI-FINAL 2", pair[0], pair[1], 2)
	assert_eq(LeagueTie.side_of(seeds, tie)["club_id"], tie["winner_club_id"],
		"the side of a tie is not its winner")
	var sides := LeagueTie.higher(pair[1], pair[0])
	assert_eq(sides[0], pair[0], "the higher seed was not seated first")
	assert_eq(sides[1], pair[1], "the lower seed was not seated second")