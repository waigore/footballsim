extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_tie_quiet_cache")
var CACHE_DIR := TestScratch.dir("cache_test_tie_quiet_cache")
const SEED := 4242

var season = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = TestCupMint.create("Tie Quiet Cache", "generated", "fixture_days", SEED)
	assert_not_null(season, "the quiet-cache season was not created")


func after_all() -> void:
	LeagueTieQuietCache.end()
	if season != null:
		season.close()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func before_each() -> void:
	LeagueTieQuietCache.end()
	PLDatabase.defer_schedule = true


func after_each() -> void:
	LeagueTieQuietCache.end()
	PLDatabase.defer_schedule = false
	_drop_temp()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _drop_temp() -> void:
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'TQC';")
	PLDatabase.execute("DELETE FROM cup_tie WHERE competition_id = 'TQC';")
	PLDatabase.execute("DELETE FROM cup_round WHERE competition_id = 'TQC';")
	PLDatabase.execute("DELETE FROM group_member WHERE competition_id = 'TQC';")


func _install_round(defer_store: bool) -> void:
	LeagueTieStore.install_round("TQC", "R1", 1,
		[{"home": "a", "away": "b"}],
		{"date": "2026-09-01", "second_leg": "2026-09-08", "legs": 2},
		"cup", 0, defer_store)


func test_a_disabled_quiet_cache_is_a_noop() -> void:
	var before := PLDatabase.query_count
	LeagueTieQuietCache.put("flag|TQC", 7)
	assert_null(LeagueTieQuietCache.lookup("flag|TQC"), "a disabled cache kept a value")
	assert_null(LeagueTieQuietCache.fixtures_for("TQC", "R1"),
		"a disabled cache reported fixtures")
	assert_null(LeagueTieQuietCache.ties_for("TQC", "R1"), "a disabled cache reported ties")
	assert_null(LeagueTieQuietCache.winners_for("TQC", "R1"),
		"a disabled cache reported winners")
	assert_null(LeagueTieQuietCache.losers_for("TQC", "R1"), "a disabled cache reported losers")
	LeagueTieQuietCache.prime_competitions(["FAC"])
	LeagueTieQuietCache.preload_active(["TQC"])
	LeagueTieQuietCache.note_round("TQC", "R1")
	LeagueTieQuietCache.note_stage("TQC", "R1")
	LeagueTieQuietCache.invalidate_complete("TQC", "R1")
	LeagueTieQuietCache.invalidate_stage_complete("TQC", "R1")
	LeagueTieQuietCache.buffer_member_rows([["TQC", "club", "a", "member"]])
	LeagueTieQuietCache.buffer_member_clear("TQC", "club")
	var deferred := LeagueTieQuietCache.take_deferred()
	assert_eq((deferred.get("ties", []) as Array).size(), 0,
		"a disabled cache deferred ties")
	assert_eq(PLDatabase.query_count, before, "a disabled quiet cache touched the database")


func test_a_plain_install_still_writes_round_ties_and_fixtures() -> void:
	_install_round(false)
	var round := PLDatabase.row(
		"SELECT * FROM cup_round WHERE competition_id = 'TQC' AND round_id = 'R1';")
	assert_eq(int(round.get("position", 0)), 1, "the plain install lost its round position")
	var tie := PLDatabase.row(
		"SELECT * FROM cup_tie WHERE competition_id = 'TQC' AND round_id = 'R1';")
	assert_eq(str(tie.get("home_club_id", "")), "a", "the plain install lost its tie")
	var fixtures := PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = 'TQC' ORDER BY leg;")
	assert_eq(fixtures.size(), 2, "the plain install wrote the wrong number of legs")
	assert_eq(str(fixtures[1].get("home_club_id", "")), "b",
		"the second leg did not swap home")


func test_begin_primes_rounds_and_end_clears_everything() -> void:
	_install_round(false)
	PLDatabase.execute(
		"UPDATE cup_tie SET winner_club_id = 'b' WHERE competition_id = 'TQC';")
	LeagueTieQuietCache.begin()
	assert_true(LeagueTieQuietCache.enabled, "begin did not enable the quiet cache")
	assert_eq(LeagueTieQuietCache.lookup("has|TQC|R1"), true,
		"begin missed the existing round")
	assert_eq(LeagueTieQuietCache.lookup("stage|TQC|R1"), true,
		"begin missed the existing stage")
	assert_eq(LeagueTieQuietCache.lookup("complete|TQC|R1"), true,
		"begin did not mark the settled round complete")
	LeagueTieQuietCache.put("flag|TQC", 7)
	assert_eq(LeagueTieQuietCache.lookup("flag|TQC"), 7, "put and lookup disagreed")
	LeagueTieQuietCache.put_winners("TQC", "R1", ["a"], ["b"])
	var before := PLDatabase.query_count
	assert_eq(LeagueTieStore.winners("TQC", "R1"), ["a"],
		"the cached winners drifted")
	assert_eq(LeagueTieStore.winner_of("TQC", "R1"), "a",
		"the cached winner did not resolve")
	assert_eq(PLDatabase.query_count, before, "a cached winner queried the database")
	LeagueTieQuietCache.end()
	assert_false(LeagueTieQuietCache.enabled, "end left the cache enabled")
	assert_null(LeagueTieQuietCache.lookup("flag|TQC"), "end left a cached flag")
	assert_null(LeagueTieQuietCache.winners_for("TQC", "R1"), "end left cached winners")


func test_a_quiet_install_notes_its_round_and_writes_rows() -> void:
	LeagueTieQuietCache.begin()
	_install_round(false)
	var ties := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'TQC';")
	assert_eq(int(ties.get("n", 0)), 1, "a quiet install did not write its tie")
	var fixtures := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'TQC';")
	assert_eq(int(fixtures.get("n", 0)), 2, "a quiet install did not write its fixtures")
	var rounds := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_round WHERE competition_id = 'TQC';")
	assert_eq(int(rounds.get("n", 0)), 0, "a quiet install wrote a cup_round row")
	assert_eq(LeagueTieQuietCache.lookup("has|TQC|R1"), true,
		"a quiet install did not note its round")
	assert_eq(LeagueTieQuietCache.lookup("complete|TQC|R1"), false,
		"a quiet install claimed completion")
	assert_eq((LeagueTieQuietCache.fixtures_for("TQC", "R1") as Array).size(), 2,
		"a quiet install cached the wrong fixture count")
	assert_eq((LeagueTieQuietCache.ties_for("TQC", "R1") as Array).size(), 1,
		"a quiet install cached the wrong tie count")


func test_a_deferred_quiet_install_holds_rows_until_taken() -> void:
	LeagueTieQuietCache.begin()
	_install_round(true)
	var ties := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'TQC';")
	assert_eq(int(ties.get("n", 0)), 0, "a deferred install wrote its tie early")
	var fixtures := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'TQC';")
	assert_eq(int(fixtures.get("n", 0)), 0, "a deferred install wrote its fixtures early")
	LeagueTieQuietCache.buffer_member_rows([["TQC", "club", "a", "member"]])
	LeagueTieQuietCache.buffer_member_clear("TQC", "club")
	var deferred := LeagueTieQuietCache.take_deferred()
	assert_eq((deferred.get("rounds", []) as Array).size(), 1,
		"the deferred blob lost its round")
	assert_eq((deferred.get("ties", []) as Array).size(), 1,
		"the deferred blob lost its tie")
	assert_eq((deferred.get("fixtures", []) as Array).size(), 2,
		"the deferred blob lost its fixtures")
	assert_eq((deferred.get("member_adds", []) as Array).size(), 1,
		"the deferred blob lost its member add")
	assert_eq((deferred.get("member_clears", []) as Array).size(), 1,
		"the deferred blob lost its member clear")
	var again := LeagueTieQuietCache.take_deferred()
	assert_eq((again.get("ties", []) as Array).size(), 0,
		"taking the deferred blob did not drain it")


func test_uefa_table_order_and_settled_reuse_the_quiet_cache() -> void:
	LeagueTieQuietCache.begin()
	var season_index: int = season.save.season_index()
	var rows := [
		{"club_id": "ITA-INT1", "club_name": "Inter", "points": 3, "gf": 2, "ga": 1,
			"away_gf": 1, "won": 1, "away_won": 0},
		{"club_id": "ITA-MIL1", "club_name": "Milan", "points": 0, "gf": 1, "ga": 2,
			"away_gf": 1, "won": 0, "away_won": 0},
	]
	var first := LeagueUefaTable.order(rows, "UCL", season_index)
	assert_eq(first.size(), 2, "the quiet order dropped a row")
	var before := PLDatabase.query_count
	var second := LeagueUefaTable.order(rows, "UCL", season_index)
	assert_eq(second, first, "the quiet order cache returned other rows")
	assert_eq(PLDatabase.query_count, before, "the quiet order cache missed its second read")
	var settled := LeagueUefaTable.season_settled(season_index)
	before = PLDatabase.query_count
	assert_eq(LeagueUefaTable.season_settled(season_index), settled,
		"the settled cache changed its answer")
	assert_eq(PLDatabase.query_count, before, "the settled cache missed its second read")
	PLDatabase.invalidate_caches()
	assert_null(LeagueTieQuietCache.lookup("clear|probe"),
		"an epoch change kept a quiet value")
	LeagueTieQuietCache.end()


func test_group_queries_reuse_the_quiet_cache_and_forget() -> void:
	PLDatabase.insert_many("group_member", ["competition_id", "group_id", "club_id"],
		[["TQC", "A", "ua"], ["TQC", "B", "ub"]], "REPLACE")
	LeagueTieQuietCache.begin()
	var groups := LeagueGroupFixtures.groups("TQC")
	assert_eq(groups, ["A", "B"], "the quiet groups cache lost a group")
	var before := PLDatabase.query_count
	assert_eq(LeagueGroupFixtures.groups("TQC"), groups,
		"the quiet groups cache missed its second read")
	var clubs := LeagueGroupFixtures.clubs("TQC", "A")
	assert_eq(clubs, ["ua"], "the quiet members cache lost its club")
	before = PLDatabase.query_count
	assert_eq(LeagueGroupFixtures.clubs("TQC", "A"), clubs,
		"the quiet members cache missed its second read")
	assert_eq(PLDatabase.query_count, before, "the quiet members cache queried again")
	assert_eq(LeagueGroupFixtures.group_of("TQC", "ua"), "A",
		"the quiet group map read the wrong group")
	before = PLDatabase.query_count
	assert_eq(LeagueGroupFixtures.group_of("TQC", "ub"), "B",
		"the quiet group map missed its second club")
	assert_eq(PLDatabase.query_count, before, "the quiet group map queried again")
	LeagueTieQuietCache.forget_groups("TQC")
	assert_null(LeagueTieQuietCache.lookup("gf_members|TQC|A"),
		"forget_groups left a member entry")
	LeagueTieQuietCache.end()


func test_preload_rows_handles_empty_and_empty_fixtures() -> void:
	assert_eq(SeasonMidseasonPreload._load_league_rows_all([], "2026-07-01"), {},
		"empty leagues produced rows")
	assert_eq(SeasonMidseasonPreload._load_league_rows_all(["TQC"], "2026-07-01"), {},
		"a league without pending fixtures produced rows")


func test_prime_and_preload_seed_one_round_and_its_active_rows() -> void:
	LeagueTieQuietCache.begin()
	var rounds := CompetitionRules.round_ids("FAC")
	assert_gte(rounds.size(), 1, "the FA Cup lost its rounds in the seed")
	var rid := str(rounds[0])
	LeagueTieQuietCache.prime_competitions(["FAC"])
	assert_eq(LeagueTieQuietCache.lookup("has|FAC|" + rid), false,
		"a primed competition invented a round")
	assert_eq(LeagueTieQuietCache.fixtures_for("FAC", rid), [],
		"a primed competition kept no empty fixture list")
	LeagueTieQuietCache.preload_active(["PL"])
	var fixtures: Variant = LeagueTieQuietCache.fixtures_for("PL", "")
	assert_not_null(fixtures, "preload did not cache the Premier League fixtures")
	assert_eq((fixtures as Array).size(), 380,
		"preload dropped a Premier League fixture")
	assert_eq(str((fixtures as Array)[0].get("competition_id", "")), "PL",
		"preload cached another competition's fixture")
	LeagueTieQuietCache.put("complete|PL|", true)
	LeagueTieQuietCache.note_stage("PL", "")
	assert_null(LeagueTieQuietCache.fixtures_for("PL", ""),
		"note_stage kept the stale fixture rows")
	assert_eq(LeagueTieQuietCache.lookup("stage_done|PL|"), false,
		"note_stage did not mark the stage done")
	LeagueTieQuietCache.invalidate_complete("PL", "")
	assert_null(LeagueTieQuietCache.lookup("complete|PL|"),
		"invalidate_complete kept the completion flag")
	LeagueTieQuietCache.invalidate_stage_complete("PL", "")
	assert_null(LeagueTieQuietCache.lookup("stage_done|PL|"),
		"invalidate_stage_complete kept the stage flag")
