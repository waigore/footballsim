extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_entity_search")
var SAVE_DIR := TestScratch.dir("saves_test_entity_search")
const SEED := 1098

var season: LeagueSeason = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	TestScratch.clear(CACHE_DIR)
	TestScratch.clear(SAVE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	EntitySearch.invalidate()


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	LeagueSeason.active = null
	LeagueSave.close()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	EntitySearch.invalidate()
	TestScratch.clear(CACHE_DIR)
	TestScratch.clear(SAVE_DIR)


func test_every_page_bearing_entity_is_offered_and_carries_its_row() -> void:
	EntitySearch.ensure()
	assert_gt(EntitySearch.count(), 17000, "the corpus lost entities")
	var club := EntitySearch.row_for(EntitySearch.CLUB, "ENG-MUN1")
	assert_eq(str(club["label"]), "Manchester United", "the club row lost its name")
	assert_eq(str(club["caption"]), "PREMIER LEAGUE", "the club row lost its competition")
	var stub := EntitySearch.row_for(EntitySearch.CLUB, "GER-OSN2")
	assert_false(stub.is_empty(), "a cup stub club has no row")
	var league := EntitySearch.row_for(EntitySearch.LEAGUE, "PL")
	assert_eq(str(league["caption"]), "England", "a league row lost its country")
	var cup := EntitySearch.row_for(EntitySearch.CUP, "FAC")
	assert_eq(str(cup["caption"]), "England", "a cup row lost its country")
	assert_eq(EntitySearch.row_for(EntitySearch.LEAGUE, "FAC"), {},
		"a domestic cup is offered as a league")


func test_every_league_and_domestic_cup_is_typed_by_its_page() -> void:
	var leagues := 0
	var cups := 0
	for cid in ["PL", "CH", "L1", "L2", "NL", "LL", "BL2", "SA", "SB", "LL2", "ER", "ED"]:
		if not EntitySearch.row_for(EntitySearch.LEAGUE, cid).is_empty():
			leagues += 1
	for cid in ["FAC", "EFLC", "CS", "CDR", "SCE", "DFBP", "DFLS", "CI", "SCI", "KNVB", "JCS"]:
		if not EntitySearch.row_for(EntitySearch.CUP, cid).is_empty():
			cups += 1
	assert_eq(leagues, 12, "a league is missing from the League rows")
	assert_eq(cups, 11, "a domestic cup is missing from the Cup rows")


func test_a_prefix_picks_one_type_and_strips_itself() -> void:
	var read := EntitySearch.parse("club:manchest")
	assert_eq(str(read["type"]), EntitySearch.CLUB, "the prefix did not pick the type")
	assert_eq(str(read["text"]), "manchest", "the prefix was not stripped")
	assert_eq(str(EntitySearch.parse("team:ars")["type"]), EntitySearch.CLUB,
		"team: is not a club alias")
	assert_eq(str(EntitySearch.parse("CLUB:  ars")["text"]), "ars",
		"a prefix or a following space was not normalised")
	for row in EntitySearch.run("club:manchest"):
		assert_eq(str(row["type"]), EntitySearch.CLUB, "a typed query returned another type")


func test_a_bare_prefix_lists_that_type_and_an_unknown_prefix_is_plain_text() -> void:
	assert_eq(str(EntitySearch.parse("player:")["type"]), EntitySearch.PLAYER,
		"a bare prefix lost its type")
	assert_eq(EntitySearch.parse("foo:bar")["type"], EntitySearch.ALL,
		"an unknown prefix was treated as a type")
	assert_eq(str(EntitySearch.parse("foo:bar")["text"]), "foo:bar",
		"an unknown prefix was eaten")


func test_a_query_is_trimmed_and_collapsed() -> void:
	assert_eq(EntitySearch.collapse("  man   united  "), "man united",
		"a query was not trimmed and collapsed")
	assert_eq(EntitySearch.run("   ").size(), 0, "a blank query returned rows")
	assert_eq(EntitySearch.run("").size(), 0, "an empty query returned rows")


func test_matching_folds_accents() -> void:
	var rows: Array = EntitySearch.run("osnabruck")
	assert_gt(rows.size(), 0, "an accent-folded query found nothing")
	var seen := false
	for row in rows:
		if str(row["label"]).find("rück") >= 0:
			seen = true
	assert_true(seen, "the accented Osnabrück club was not offered")
	assert_eq(EntitySearch.fold("VfL Osnabrück"), "vfl osnabruck", "fold lost an accent")


func test_rank_bands_put_the_whole_name_first() -> void:
	var rows: Array = EntitySearch.run("Manchester United")
	assert_eq(str(rows[0]["label"]), "Manchester United", "an exact name did not lead")
	assert_eq(int(rows[0]["band"]), EntitySearch.BAND_EXACT, "an exact name is not band 0")
	var heads: Array = EntitySearch.run("manchest")
	assert_true(str(heads[0]["label"]).begins_with("Manchester"),
		"a prefix hit did not lead its band")


func test_the_cap_the_order_and_the_empty_answer() -> void:
	assert_eq(EntitySearch.run("zzzzzzzz").size(), 0, "a miss returned rows")
	assert_lte(EntitySearch.run("a").size(), EntitySearch.CAP, "the list exceeded its cap")
	assert_eq(EntitySearch.run("a", EntitySearch.ALL, 3).size(), 3, "the cap was ignored")
	assert_eq(EntitySearch.run("a"), EntitySearch.run("a"),
		"the same world and query returned a different order")
	var mixed := EntitySearch.run("jo")
	var types := {}
	for row in mixed:
		types[str(row["type"])] = true
	assert_gt(types.size(), 1, "an untyped query never mixes types")
	assert_gt(mixed.size(), 0, "an untyped query returned nothing")
	var played := EntitySearch.run("a", EntitySearch.PLAYER, 40)
	assert_gt(played.size(), 0, "a typed query returned nothing")
	for row in played:
		assert_eq(str(row["type"]), EntitySearch.PLAYER, "a typed query mixed types")


func test_a_player_row_carries_his_club_and_position() -> void:
	var rows: Array = EntitySearch.run("player:a", EntitySearch.PLAYER, 6)
	assert_gt(rows.size(), 0, "no player rows")
	for row in rows:
		var caption := str(row["caption"])
		assert_true(caption == EntitySearch.FREE_AGENT or caption.find("·") >= 0,
			"a player caption is neither a club and position nor FREE AGENT: " + caption)


func test_a_manager_is_offered_only_while_a_save_is_open() -> void:
	assert_false(JobPeople.available(), "the seed carries a manager table")
	assert_eq(EntitySearch.run("manager:a").size(), 0,
		"a manager was offered with no save open")
	assert_eq(EntitySearch.run("player:a", EntitySearch.MANAGER, 4).size(), 0,
		"the manager chip matched a player")


func test_the_list_follows_a_transfer_and_a_youth_intake() -> void:
	var player_id := ""
	for row in EntitySearch.run("player:a", EntitySearch.PLAYER, 8):
		if str(row["caption"]) != EntitySearch.FREE_AGENT:
			player_id = str(row["id"])
			break
	assert_true(player_id != "", "no signed player to move")
	var before: Dictionary = EntitySearch.row_for(EntitySearch.PLAYER, player_id)
	PLDatabase.execute("UPDATE player SET club_id = '' WHERE id = ?;", [player_id])
	var after: Dictionary = EntitySearch.row_for(EntitySearch.PLAYER, player_id)
	assert_ne(str(before["caption"]), str(after["caption"]),
		"the row did not follow the transfer")
	assert_eq(str(after["caption"]), EntitySearch.FREE_AGENT, "a released man is not a free agent")
	var name := str(after["name"])
	var rows: Array = EntitySearch.run(name, EntitySearch.PLAYER, 8)
	var still := false
	for row in rows:
		if str(row["id"]) == player_id:
			still = true
	assert_true(still, "the released man fell out of the list")


func test_a_query_never_writes_the_world() -> void:
	EntitySearch.ensure()
	var stamp := PLDatabase.write_stamp
	var edited := PLDatabase.row("SELECT COUNT(*) AS n FROM player;")
	for query in ["man", "club:ars", "player:a", "league:prem", "cup:fa"]:
		EntitySearch.run(query)
	assert_eq(PLDatabase.write_stamp, stamp, "a query wrote the world")
	var again := PLDatabase.row("SELECT COUNT(*) AS n FROM player;")
	assert_eq(edited, again, "a query changed the player table")


func test_a_keystroke_does_no_database_query() -> void:
	EntitySearch.invalidate()
	var stamp := PLDatabase.write_stamp
	var build0 := Time.get_ticks_usec()
	EntitySearch.ensure()
	var build_ms := float(Time.get_ticks_usec() - build0) / 1000.0
	EntitySearch.run("manch")
	var t0 := Time.get_ticks_usec()
	for i in range(12):
		EntitySearch.run("manchester" if i > 6 else "manch")
	var spent := float(Time.get_ticks_usec() - t0) / 1000.0 / 12.0
	assert_eq(PLDatabase.write_stamp, stamp, "a keystroke wrote the world")
	assert_lt(spent, build_ms,
		"a keystroke rebuilt the corpus: %.2fms (build %.2fms)" % [spent, build_ms])


func test_a_duplicate_name_still_tells_its_rows_apart() -> void:
	var row := PLDatabase.row(
		"SELECT name, COUNT(*) AS n FROM player GROUP BY name HAVING n > 1 ORDER BY n DESC LIMIT 1;")
	assert_false(row.is_empty(), "the seed has no duplicated player name to test")
	var duplicated := str(row["name"])
	var rows: Array = EntitySearch.run(duplicated, EntitySearch.PLAYER, EntitySearch.CAP)
	assert_gte(rows.size(), 2, "a duplicated name returned one row")
	var ids := {}
	for hit in rows:
		ids[str(hit["id"])] = true
	assert_eq(ids.size(), rows.size(), "a duplicated name returned one id twice")
