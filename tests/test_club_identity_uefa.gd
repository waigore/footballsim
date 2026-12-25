extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_club_identity_uefa")


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _club_in(competition_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY name LIMIT 1;",
		[competition_id])
	assert_true(not row.is_empty(), "%s has no clubs" % competition_id)
	return str(row.get("id", ""))


func test_uefa_name_wrapper_reuses_the_cached_name_owner() -> void:
	var club_id := _club_in("PL")
	var name := str(PLDatabase.row("SELECT name FROM club WHERE id = ?;", [club_id]).get(
		"name", ""))
	assert_true(name != "", "the club has no name")
	LeagueUefa.club_name(club_id)
	PLDatabase.query_count = 0
	assert_eq(LeagueUefa.club_name(club_id), name, "LeagueUefa read a different name")
	assert_eq(PLDatabase.query_count, 0, "a warm club name was re-queried")
	assert_eq(LeagueUefa.club_name("NO_SUCH_CLUB"), "NO_SUCH_CLUB",
		"LeagueUefa lost the id fallback")


func test_country_wrappers_reuse_the_cached_country_owner() -> void:
	var club_id := _club_in("PL")
	var country := str(PLDatabase.row("SELECT country FROM club WHERE id = ?;", [club_id]).get(
		"country", ""))
	assert_true(country != "", "the club has no country")
	LeagueUefa.association_of(club_id)
	PLDatabase.query_count = 0
	assert_eq(LeagueUefa.association_of(club_id), country,
		"LeagueUefa read a different country")
	assert_eq(SquadList.association(club_id), country, "SquadList read a different country")
	assert_eq(PLDatabase.query_count, 0, "a warm club country was re-queried")
