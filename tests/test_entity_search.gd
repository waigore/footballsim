extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_entity_search")
var SAVE_DIR := TestScratch.dir("saves_test_entity_search")
const SEED := 1098

var season: LeagueSeasonCore = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(CACHE_DIR)
	TestScratch.clear(SAVE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	EntitySearch.invalidate()


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	LeagueSeasonCore.active = null
	LeagueSaveBoot.close()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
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
	for cid in ["PL", "CH", "L1", "L2", "NL", "LL", "BL2", "SA", "SB", "LL2", "ER", "ED", "FL", "FL2"]:
		if not EntitySearch.row_for(EntitySearch.LEAGUE, cid).is_empty():
			leagues += 1
	for cid in ["FAC", "EFLC", "CS", "CDR", "SCE", "DFBP", "DFLS", "CI", "SCI", "KNVB", "JCS", "CDF", "TDC"]:
		if not EntitySearch.row_for(EntitySearch.CUP, cid).is_empty():
			cups += 1
	assert_eq(leagues, 14, "a league is missing from the League rows")
	assert_eq(cups, 13, "a domestic cup is missing from the Cup rows")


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
	var mixed := EntitySearch.run("al")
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


func test_band_helpers_and_matches_cover_every_band() -> void:
	EntitySearch.invalidate()
	assert_true(EntitySearch.stale(), "invalidate did not mark the corpus stale")
	assert_eq(EntitySearch.band_of("", "A", "B", "C"), EntitySearch.BAND_NONE,
		"an empty band query is not none")
	assert_eq(EntitySearch.band_of("manchester united", "Manchester United", "Man Utd", "MUN"),
		EntitySearch.BAND_EXACT, "an exact name is not band 0")
	assert_eq(EntitySearch.band_of("manchest", "Manchester United", "Man Utd", "MUN"),
		EntitySearch.BAND_PREFIX, "a name prefix is not band 1")
	assert_eq(EntitySearch.band_of("mu", "Manchester United", "Man Utd", "MUN"),
		EntitySearch.BAND_SHORT, "an abbr prefix is not band 2")
	assert_eq(EntitySearch.band_of("united", "Manchester United", "Man Utd", "MUN"),
		EntitySearch.BAND_ANY, "a mid-name hit is not band 3")
	assert_eq(EntitySearch.band_of("zzzz", "Manchester United", "Man Utd", "MUN"),
		EntitySearch.BAND_NONE, "a miss is not none")
	assert_eq(EntitySearch.band_prefold("", "a", "b", "c"), EntitySearch.BAND_NONE,
		"an empty prefold query is not none")
	assert_eq(EntitySearch.band_prefold("z", "a", "b", "c"), EntitySearch.BAND_NONE,
		"a prefold miss is not none")
	assert_eq(EntitySearch.band_hay("", "hay", "a", "b", "c"), EntitySearch.BAND_NONE,
		"an empty hay query is not none")
	assert_eq(EntitySearch.band_hay("zz", "manchester", "manchester", "", ""),
		EntitySearch.BAND_NONE, "a hay miss is not none")
	assert_true(EntitySearch.matches(["Osnabrück", "OSN"], "osnabruck"),
		"matches missed an accent-folded club")
	assert_false(EntitySearch.matches(["Arsenal"], ""), "an empty matches query hit")
	assert_false(EntitySearch.matches(["Arsenal"], "zzzz"), "matches hit a miss")


func test_run_edges_and_club_excludes() -> void:
	assert_eq(EntitySearch.run("a", EntitySearch.ALL, 0).size(), 0, "a zero cap returned rows")
	var typed: Array = EntitySearch.run("player:")
	assert_gt(typed.size(), 0, "a bare player prefix listed nothing")
	for row in typed:
		assert_eq(str(row["type"]), EntitySearch.PLAYER, "a bare prefix mixed types")
	var clubs: Array = EntitySearch.clubs("manchest", ["ENG-MUN1"], 8)
	for club in clubs:
		assert_ne(str(club["id"]), "ENG-MUN1", "an excluded club was offered")
	assert_gt(EntitySearch.clubs("manchest").size(), 0, "club search found nothing")


func test_the_search_state_answers_every_keystroke_and_restore() -> void:
	EntitySearch.ensure()
	var state := EntitySearchState.new()
	assert_true(state.can_lift(), "a closed list cannot lift")
	assert_false(state.type_char(""), "an empty char typed")
	assert_true(state.type_char("a"), "a letter did not type")
	assert_true(state.open, "typing did not open the list")
	assert_gt(state.rows.size(), 0, "typing listed nothing")
	assert_true(state.accept_unicode("b".unicode_at(0)), "unicode did not type")
	assert_false(state.accept_unicode(0), "a zero unicode typed")
	assert_false(state.accept_unicode(8), "a control unicode typed")
	assert_true(state.type_code(KEY_SPACE), "space did not type")
	assert_true(state.backspace(), "backspace did nothing")
	state.query = ""
	assert_false(state.backspace(), "backspace on an empty query succeeded")
	assert_false(state.type_code(KEY_ESCAPE), "escape typed a character")
	state.set_type(EntitySearch.CLUB)
	assert_eq(state.type_filter, EntitySearch.CLUB, "set_type lost the club filter")
	state.chip_kind("not-a-type")
	assert_eq(state.type_filter, EntitySearch.ALL, "a bad chip kept a filter")
	state.type_char("m")
	state.move(1)
	assert_eq(state.highlight, 0, "the first move did not land on row 0")
	state.move(1)
	assert_gte(state.highlight, 0, "a second move lost the highlight")
	state.mark(0)
	assert_eq(state.highlight, 0, "mark did not pin row 0")
	state.mark(-3)
	assert_eq(state.highlight, 0, "a bad mark moved the highlight")
	assert_false(state.chosen().is_empty(), "chosen returned nothing with rows")
	state.rows = []
	state.move(1)
	assert_eq(state.highlight, -1, "move on no rows kept a highlight")
	assert_true(state.chosen().is_empty(), "chosen returned a row with none")
	state.query = "zzzzzzzz"
	state.typed_session = true
	state.open = true
	state.refresh()
	assert_true(state.is_empty_result(), "a miss is not an empty result")
	var shot: Dictionary = state.snapshot()
	state.collapse()
	assert_false(state.expanded, "collapse kept the field open")
	assert_true(state.can_lift(), "collapse left the list open")
	state.expand()
	assert_true(state.expanded, "expand did not reopen the field")
	state.restore(shot)
	assert_eq(str(state.query), str(shot["query"]), "restore lost the query")
	state.blur()
	assert_eq(state.query, "", "blur kept the query")

func test_doors_list_the_field_clear_collapse_chips_and_rows() -> void:
	var box := Control.new()
	box.size = Vector2(1600, 900)
	add_child(box)
	var overlay := SearchOverlay.new()
	box.add_child(overlay)
	var state := EntitySearchState.new()
	state.changed()
	state.set_type(EntitySearch.CLUB)
	var door := Rect2(300, 6, 44, 44)
	overlay.settle(state, Vector2(1600, 900), true, Rect2(24, 64, 1552, 48), -1.0, door)
	var ids: Array = []
	for item in overlay.doors():
		ids.append(str(item["id"]))
	assert_true(ids.has("search:door"), "a phone door lost its press target")
	assert_true(ids.has("search:field"), "the field lost its press target")
	assert_true(ids.has("search:collapse"), "the phone collapse lost its press target")
	assert_true(ids.has("search:chip:%s" % EntitySearch.CLUB), "the chips lost their press targets")
	state.expanded = false
	overlay.settle(state, Vector2(1600, 900), true, Rect2(), -1.0, door)
	var bare: Array = []
	for item in overlay.doors():
		bare.append(str(item["id"]))
	assert_true(bare.has("search:door"), "a pateless phone lost its door")
	assert_false(bare.has("search:field"), "a pateless phone painted a field")
	assert_eq(overlay.list_rect(), Rect2(), "a closed list kept a rect")
	box.queue_free()


func test_the_clear_door_wins_over_the_field() -> void:
	var box := Control.new()
	box.size = Vector2(1600, 900)
	add_child(box)
	var overlay := SearchOverlay.new()
	box.add_child(overlay)
	var state := EntitySearchState.new()
	state.query = "man"
	state.expanded = true
	state.open = true
	overlay.settle(state, Vector2(1600, 900), false, Rect2(640, 14, 320, 30), -1.0)
	assert_true(overlay._field.clear.visible, "a typed query hid its clear door")
	var clear := Rect2(overlay._field.clear.position, overlay._field.clear.size)
	assert_eq(overlay.button_at(clear.get_center()), "search:clear",
		"a press on the clear glyph focused the field instead")
	box.queue_free()


func test_player_search_offers_typed_rows_and_honours_exclude() -> void:
	var rows := EntitySearch.players("haaland")
	assert_false(rows.is_empty(), "the player search found nobody")
	var first := rows[0] as Dictionary
	assert_ne(str(first.get("name", "")), "", "a player hit lost its name")
	assert_true(first.has("abbr") and first.has("caption"), "a player hit lost its row fields")
	var excluded := EntitySearch.players("haaland", [str(first["id"])])
	for row in excluded:
		assert_ne(str((row as Dictionary)["id"]), str(first["id"]), "the excluded player returned")
	assert_true(EntitySearch.players("zzzzzz").is_empty(), "a nonsense query found a player")


func _player_hit(rows: Array, id: String) -> Dictionary:
	for row in rows:
		if str((row as Dictionary)["id"]) == id:
			return row
	return {}


func test_global_search_finds_players_by_full_name_and_keeps_compact_labels() -> void:
	var rows := EntitySearch.run("bukayo", EntitySearch.PLAYER, EntitySearch.CAP)
	var hit := _player_hit(rows, "01f6c74d-0a2a-5c42-b21e-2d08e0d17267")
	assert_false(hit.is_empty(), "a full-name query missed the player")
	assert_eq(str(hit["label"]), "B. Saka", "a full-name hit changed the compact label")
	assert_eq(str(hit["full_name"]), "Bukayo Saka", "a player row lost its full name")
	assert_true(bool(hit["matched_full_name"]), "a full-name-only hit was not attributed")
	assert_true(str(hit["f_hay"]).contains("bukayo"), "the full name was not in the haystack")


func test_full_name_matching_ranks_and_attributes_only_better_matches() -> void:
	var saka := "01f6c74d-0a2a-5c42-b21e-2d08e0d17267"
	var exact := _player_hit(
		EntitySearch.run("Bukayo Saka", EntitySearch.PLAYER, EntitySearch.CAP), saka)
	assert_false(exact.is_empty(), "an exact full-name query missed the player")
	assert_eq(int(exact["band"]), EntitySearch.BAND_EXACT, "an exact full-name hit is not exact")
	assert_true(bool(exact["matched_full_name"]), "an exact full-name hit was not attributed")
	var compact := _player_hit(
		EntitySearch.run("B. Saka", EntitySearch.PLAYER, EntitySearch.CAP), saka)
	assert_false(compact.is_empty(), "a compact-name query missed the player")
	assert_false(bool(compact["matched_full_name"]),
		"a compact-name hit claimed full-name attribution")
	var mid := _player_hit(EntitySearch.run("Saka", EntitySearch.PLAYER, EntitySearch.CAP), saka)
	assert_false(mid.is_empty(), "a shared-token query missed the player")
	assert_false(bool(mid["matched_full_name"]),
		"equal-band full and compact hits claimed full-name attribution")


func test_players_search_rows_carry_full_name_and_matched_flag() -> void:
	var rows := EntitySearch.players("bukayo")
	assert_false(rows.is_empty(), "player search found nobody by full name")
	var first: Dictionary = rows[0]
	assert_eq(str(first["name"]), "B. Saka", "the player search changed the compact name")
	assert_eq(str(first["full_name"]), "Bukayo Saka", "the player search lost the full name")
	assert_true(bool(first["matched_full_name"]), "the player search lost its full-name flag")
	var compact := EntitySearch.players("B. Saka")
	assert_false(compact.is_empty(), "compact player search found nobody")
	assert_false(bool((compact[0] as Dictionary)["matched_full_name"]),
		"a compact player hit claimed full-name attribution")


func test_full_name_band_helpers_cover_field_band() -> void:
	assert_eq(EntitySearchText.field_band("", "bukayo"), EntitySearchText.BAND_NONE,
		"an empty field query banded")
	assert_eq(EntitySearchText.field_band("b", ""), EntitySearchText.BAND_NONE,
		"an empty field banded")
	assert_eq(EntitySearchText.field_band("bukayo", "bukayo"), EntitySearchText.BAND_EXACT,
		"an exact field is not band 0")
	assert_eq(EntitySearchText.field_band("b", "bukayo"), EntitySearchText.BAND_PREFIX,
		"a field prefix is not band 1")
	assert_eq(EntitySearchText.field_band("kayo", "bukayo"), EntitySearchText.BAND_ANY,
		"a mid-field hit is not band 3")
	assert_eq(EntitySearchText.field_band("z", "bukayo"), EntitySearchText.BAND_NONE,
		"a field miss is not none")
	assert_eq(EntitySearch.band_of("Bukayo", "B. Saka", "ARS", "RW", "Bukayo Saka"),
		EntitySearch.BAND_PREFIX, "band_of ignored the full name")
	assert_eq(EntitySearch.band_prefold("bukayo", "b. saka", "", "", "bukayo saka"),
		EntitySearch.BAND_PREFIX, "band_prefold ignored the full name")
	assert_eq(EntitySearch.band_hay("bukayo", "b. saka rw bukayo saka", "b. saka", "", "rw",
		"bukayo saka"), EntitySearch.BAND_PREFIX, "band_hay ignored the full name")


func test_an_unmigrated_player_table_without_full_name_still_indexes() -> void:
	var folder := TestScratch.new_dir("search_legacy_seed")
	var path := folder.path_join("legacy.sqlite")
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.close()
	assert_true(PLDatabase.open_path(path), "the legacy database did not open")
	assert_true(PLDatabase.execute(
		"CREATE TABLE player (id TEXT PRIMARY KEY, name TEXT, club_id TEXT, pos TEXT);"),
		"the legacy player table was not created")
	PLDatabase.execute(
		"INSERT INTO player (id, name, club_id, pos) VALUES ('p1', 'B. Saka', 'ENG-ARS1', 'RW');")
	var rows: Array = []
	EntitySearchIndex.player_rows(rows, {"ENG-ARS1": "ARS"})
	assert_eq(rows.size(), 1, "a legacy player row was not indexed")
	assert_eq(str(rows[0]["full_name"]), "B. Saka",
		"a missing full_name column did not fall back to name")
	assert_eq(str(rows[0]["label"]), "B. Saka", "a legacy row changed the compact label")
	assert_eq(str(rows[0]["f_full_name"]), "b. saka", "a legacy row lost its folded fallback")
	assert_eq(str(rows[0]["f_hay"]), "b. saka ars rw",
		"the haystack repeated the fallback name")
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	EntitySearch.invalidate()
	TestScratch.clear(folder)
