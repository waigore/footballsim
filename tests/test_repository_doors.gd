extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_repository_doors")


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _pl_clubs() -> Array:
	return PLRepository.shared().club_ids("PL")


func _seed_manager() -> String:
	PLDatabase.execute(
		"CREATE TABLE IF NOT EXISTS manager (manager_id TEXT PRIMARY KEY, name TEXT);")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO manager (manager_id, name) VALUES (?, ?);",
		["M-DOORS", "Door Manager"])
	return "M-DOORS"


func test_db_epoch_bumps_on_reset() -> void:
	var before := PLDatabase.db_epoch
	PLDatabase.reset()
	assert_gt(PLDatabase.db_epoch, before, "reset did not bump db_epoch")


func test_manager_name_cache_hits_without_a_query() -> void:
	var manager_id := _seed_manager()
	PLRepository.shared().manager_name(manager_id)
	PLDatabase.query_count = 0
	assert_eq(PLRepository.shared().manager_name(manager_id), "Door Manager",
		"a warm manager name changed")
	assert_eq(PLDatabase.query_count, 0, "a warm manager name re-queried")


func test_invalidate_clears_the_manager_cache() -> void:
	var manager_id := _seed_manager()
	PLRepository.shared().manager_name(manager_id)
	PLDatabase.invalidate_caches()
	PLDatabase.query_count = 0
	PLRepository.shared().manager_name(manager_id)
	assert_gt(PLDatabase.query_count, 0, "invalidate left the manager cache warm")


func test_epoch_change_auto_invalidates() -> void:
	var club_id := str(_pl_clubs()[0])
	var first := PLRepository.shared().club_name(club_id)
	PLDatabase.db_epoch += 1
	PLDatabase.query_count = 0
	assert_eq(PLRepository.shared().club_name(club_id), first, "the club name changed across an epoch")
	assert_gt(PLDatabase.query_count, 0, "an epoch change left the cache warm")


func test_club_country_cache_hits_and_clears() -> void:
	var club_id := str(_pl_clubs()[0])
	PLRepository.shared().club_country(club_id)
	PLDatabase.query_count = 0
	PLRepository.shared().club_country(club_id)
	assert_eq(PLDatabase.query_count, 0, "a warm club country re-queried")
	PLDatabase.invalidate_caches()
	PLDatabase.query_count = 0
	PLRepository.shared().club_country(club_id)
	assert_gt(PLDatabase.query_count, 0, "invalidate left the country cache warm")


func test_club_abbr_cache_hits_and_clears() -> void:
	var club_id := str(_pl_clubs()[0])
	var expected := str(PLDatabase.row(
		"SELECT abbr FROM club WHERE id = ?;", [club_id]).get("abbr", ""))
	assert_true(expected != "", "the club has no abbr")
	PLRepository.shared().club_abbr(club_id)
	PLDatabase.query_count = 0
	assert_eq(PLRepository.shared().club_abbr(club_id), expected, "a warm club abbr changed")
	assert_eq(PLDatabase.query_count, 0, "a warm club abbr re-queried")
	PLDatabase.invalidate_caches()
	PLDatabase.query_count = 0
	PLRepository.shared().club_abbr(club_id)
	assert_gt(PLDatabase.query_count, 0, "invalidate left the abbr cache warm")
	assert_eq(PLRepository.shared().club_abbr("NO_SUCH_CLUB"), "", "an unknown club got an abbr")
	assert_eq(PLRepository.shared().club_abbr(""), "", "a blank club got an abbr")


func test_entity_label_country_uses_the_door() -> void:
	var club_id := str(_pl_clubs()[0])
	assert_eq(EntityLabel.club_country(club_id), PLRepository.shared().club_country(club_id),
		"EntityLabel reads its own country cache")


func test_clubs_by_ids_matches_single() -> void:
	var ids := _pl_clubs().slice(0, 8)
	PLDatabase.invalidate_caches()
	var batch := PLRepository.shared().clubs_by_ids(ids)
	PLDatabase.query_count = 0
	for raw in ids:
		var club_id := str(raw)
		var grouped: Dictionary = batch.get(club_id, {})
		assert_eq(PLRepository.shared().club_name(club_id), str(grouped.get("name", "")),
			"%s batch name differs" % club_id)
	assert_eq(PLDatabase.query_count, 0, "clubs_by_ids left the club name cache cold")
	for raw in ids:
		var club_id := str(raw)
		var single := PLRepository.shared().club(club_id)
		var grouped: Dictionary = batch.get(club_id, {})
		assert_eq(grouped.keys().size(), single.keys().size(), "%s batch shape differs" % club_id)
		for key in single:
			assert_eq(str(grouped.get(key)), str(single.get(key)),
				"%s field %s differs" % [club_id, key])


func test_clubs_by_ids_warms_the_row_and_abbr_cache() -> void:
	var ids := _pl_clubs().slice(0, 4)
	PLDatabase.invalidate_caches()
	var batch := PLRepository.shared().clubs_by_ids(ids)
	PLDatabase.query_count = 0
	for raw in ids:
		var club_id := str(raw)
		assert_eq(str(PLRepository.shared().club_row(club_id).get("id", "")), club_id,
			"%s batch did not warm the raw row" % club_id)
		assert_eq(PLRepository.shared().club_abbr(club_id),
			str((batch.get(club_id, {}) as Dictionary).get("abbr", "")),
			"%s batch abbr differs" % club_id)
	assert_eq(PLDatabase.query_count, 0, "clubs_by_ids left the row or abbr cache cold")


func test_batch_name_doors_match_single_and_handle_dupes() -> void:
	var ids := _pl_clubs().slice(0, 5)
	var dup := ids.duplicate()
	dup.append(ids[0])
	dup.append("NO_SUCH_CLUB")
	var countries := PLRepository.shared().club_countries_by_ids(dup)
	var names := PLRepository.shared().club_names_by_ids(dup)
	var comps := PLRepository.shared().competitions_of_clubs(dup)
	for raw in ids:
		var club_id := str(raw)
		assert_eq(str(countries.get(club_id, "")), PLRepository.shared().club_country(club_id),
			"%s country differs" % club_id)
		assert_eq(str(names.get(club_id, "")), PLRepository.shared().club_name(club_id),
			"%s name differs" % club_id)
		assert_eq(str(comps.get(club_id, "")), PLRepository.competition_of(club_id),
			"%s competition differs" % club_id)
	assert_eq(str(countries.get("NO_SUCH_CLUB", "")), "", "an unknown club got a country")
	assert_eq(str(names.get("NO_SUCH_CLUB", "")), "", "an unknown club got a name")


func test_player_and_manager_name_batches_match_single() -> void:
	var club_id := str(_pl_clubs()[0])
	var squad := PLRepository.shared().squad(club_id)
	var player_ids: Array = []
	for p in squad.slice(0, 5):
		player_ids.append(p["id"])
	var players := PLRepository.shared().player_names_by_ids(player_ids)
	for raw in player_ids:
		var player_id := str(raw)
		assert_eq(str(players.get(player_id, "")), PLRepository.shared().player_name(player_id),
			"%s player name differs" % player_id)
	var manager_id := _seed_manager()
	var managers := PLRepository.shared().manager_names_by_ids([manager_id, manager_id])
	assert_eq(str(managers.get(manager_id, "")), "Door Manager", "the manager batch differs")
	assert_eq(PLRepository.shared().manager_name(manager_id), "Door Manager",
		"the manager batch did not warm the single-id cache")


func _scratch_table() -> void:
	PLDatabase.execute(
		"CREATE TABLE IF NOT EXISTS batch_probe (id TEXT PRIMARY KEY, n INTEGER);")
	PLDatabase.execute("DELETE FROM batch_probe;")


func test_insert_many_writes_rows() -> void:
	_scratch_table()
	assert_true(PLDatabase.insert_many("batch_probe", ["id", "n"],
		[["a", 1], ["b", 2]]), "insert_many failed")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM batch_probe;").get("n", 0)), 2, "insert_many lost rows")


func test_insert_many_conflict_mode_replaces() -> void:
	_scratch_table()
	PLDatabase.insert_many("batch_probe", ["id", "n"], [["a", 1]])
	PLDatabase.insert_many("batch_probe", ["id", "n"], [["a", 9]], "REPLACE")
	assert_eq(int(PLDatabase.row(
		"SELECT n FROM batch_probe WHERE id = 'a';").get("n", 0)), 9,
		"insert_many did not replace the row")


func test_select_in_returns_matching_rows() -> void:
	_scratch_table()
	var rows: Array = []
	for i in range(3):
		rows.append(["k%d" % i, i])
	PLDatabase.insert_many("batch_probe", ["id", "n"], rows)
	var found := PLDatabase.select_in(
		"SELECT id, n FROM batch_probe WHERE", "id", ["k0", "k2", "nope"])
	assert_eq(found.size(), 2, "select_in missed or invented rows")


func test_update_many_applies_each_binding() -> void:
	_scratch_table()
	PLDatabase.insert_many("batch_probe", ["id", "n"], [["a", 1], ["b", 2]])
	assert_true(PLDatabase.update_many(
		"UPDATE batch_probe SET n = ? WHERE id = ?;", [[10, "a"], [20, "b"]]),
		"update_many failed")
	assert_eq(int(PLDatabase.row(
		"SELECT n FROM batch_probe WHERE id = 'a';").get("n", 0)), 10, "row a not updated")
	assert_eq(int(PLDatabase.row(
		"SELECT n FROM batch_probe WHERE id = 'b';").get("n", 0)), 20, "row b not updated")


func test_query_meter_records_the_delta() -> void:
	QueryMeter.reset()
	QueryMeter.begin("probe")
	PLDatabase.rows("SELECT 1;")
	PLDatabase.rows("SELECT 2;")
	assert_eq(QueryMeter.end("probe"), 2, "the meter missed a query")
	assert_eq(QueryMeter.measured("probe"), 2, "the meter did not store the surface")
	QueryMeter.reset()


func test_batch_doors_accept_empty_input() -> void:
	assert_eq(PLRepository.shared().clubs_by_ids([]).size(), 0, "empty clubs batch is not empty")
	assert_eq(PLRepository.shared().club_names_by_ids([""]).size(), 0, "blank id produced a name")
	assert_eq(PLRepository.shared().player_names_by_ids([]).size(), 0, "empty player batch is not empty")


func test_narrow_types_share_one_instance() -> void:
	assert_eq(PLRepositorySeason.shared(), PLRepositorySeason.shared(), "season shared changed")
	assert_eq(PLRepositoryNames.shared(), PLRepositoryNames.shared(), "names shared changed")
	assert_eq(PLRepositoryClubs.shared(), PLRepositoryClubs.shared(), "clubs shared changed")
	assert_eq(PLRepositoryDoors.shared(), PLRepositoryDoors.shared(), "doors shared changed")
	assert_eq(PLRepositoryPlayers.shared(), PLRepositoryPlayers.shared(), "players shared changed")
	assert_eq(PLRepositoryCatalogue.shared(), PLRepositoryCatalogue.shared(), "catalogue shared changed")


func test_narrow_names_cache_hits_and_clears() -> void:
	var club_id := str(_pl_clubs()[0])
	var name := PLRepositoryNames.shared().club_name(club_id)
	PLDatabase.query_count = 0
	assert_eq(PLRepositoryNames.shared().club_name(club_id), name,
		"a warm narrow club name changed")
	assert_eq(PLDatabase.query_count, 0, "a warm narrow club name re-queried")
	PLRepositoryNames.shared().invalidate()
	PLDatabase.query_count = 0
	PLRepositoryNames.shared().club_name(club_id)
	assert_gt(PLDatabase.query_count, 0, "narrow invalidate left the club name cache warm")


func test_narrow_clubs_invalidate_clears_inherited_names() -> void:
	var club_id := str(_pl_clubs()[0])
	PLRepositoryClubs.shared().club_name(club_id)
	PLDatabase.query_count = 0
	PLRepositoryClubs.shared().club_name(club_id)
	assert_eq(PLDatabase.query_count, 0, "a warm inherited club name re-queried")
	PLRepositoryClubs.shared().invalidate()
	PLDatabase.query_count = 0
	PLRepositoryClubs.shared().club_name(club_id)
	assert_gt(PLDatabase.query_count, 0, "a narrow clubs invalidate left the name cache warm")


func test_invalidate_caches_bumps_the_epoch_without_closing() -> void:
	var path := PLDatabase.current_path()
	var before := PLDatabase.db_epoch
	PLDatabase.invalidate_caches()
	assert_gt(PLDatabase.db_epoch, before, "invalidate_caches did not bump db_epoch")
	assert_eq(PLDatabase.current_path(), path, "invalidate_caches changed the open database")


func test_catalogue_continentals_fills_an_empty_cache() -> void:
	PLRepositoryCatalogue.shared().invalidate()
	PLDatabase.query_count = 0
	var rows := PLRepositoryCatalogue.shared().continentals()
	assert_true(rows is Array, "continentals did not return an array")
	assert_gt(PLDatabase.query_count, 0, "continentals did not rebuild the empty catalogue")


func test_player_full_name_doors_match_the_seed_and_cache() -> void:
	var player_id := str(PLDatabase.row(
		"SELECT id FROM player WHERE TRIM(full_name) <> '' ORDER BY id LIMIT 1;")["id"])
	var expected := str(PLDatabase.row(
		"SELECT full_name FROM player WHERE id = ?;", [player_id])["full_name"])
	PLRepositoryNames.shared().invalidate()
	assert_eq(PLRepositoryNames.shared().player_full_name(player_id), expected,
		"the full name door differs from the seed")
	PLDatabase.query_count = 0
	assert_eq(PLRepositoryNames.shared().player_full_name(player_id), expected,
		"a warm full name changed")
	assert_eq(PLDatabase.query_count, 0, "a warm full name re-queried")
	var batch := PLRepositoryNames.shared().player_full_names_by_ids([player_id, ""])
	assert_eq(str(batch.get(player_id, "")), expected, "the full-name batch differs")
	assert_eq(batch.size(), 1, "the full-name batch kept a blank id")
	assert_eq(PLRepositoryNames.shared().player_full_name(""), "", "a blank id produced a name")
	assert_eq(str(PLRepositoryPlayers.shared().player(player_id).get("full_name", "")), expected,
		"the player door lost its full name")
	PLRepositoryNames.shared().invalidate()
	PLDatabase.query_count = 0
	PLRepositoryNames.shared().player_full_name(player_id)
	assert_gt(PLDatabase.query_count, 0, "invalidate left the full-name cache warm")


func test_player_row_exposes_full_name_with_name_fallback() -> void:
	var row := {"id": "p1", "club_id": "c1", "name": "B. Saka", "full_name": "Bukayo Saka",
		"number": 7, "role": "RW", "pos": "RW", "ovr": 80, "pac": 80, "sho": 80,
		"pas": 80, "dri": 80, "def": 40, "phy": 60, "height": 175, "squad": "starter",
		"age": 24, "nationality": "England", "date_of_birth": "2001-09-05", "espn_id": "",
		"subs": "{}", "extras": "{}", "roster": "senior", "homegrown_club_id": "",
		"ratings_matched": 0}
	var out := PLRepositoryPlayers.shared()._player_row(row)
	assert_eq(str(out["full_name"]), "Bukayo Saka", "the player row lost full_name")
	row.erase("full_name")
	out = PLRepositoryPlayers.shared()._player_row(row)
	assert_eq(str(out["full_name"]), "B. Saka", "an absent full_name did not fall back to name")
	row["full_name"] = "   "
	out = PLRepositoryPlayers.shared()._player_row(row)
	assert_eq(str(out["full_name"]), "B. Saka", "a blank full_name did not fall back to name")


func test_team_payload_keeps_compact_names_without_full_names() -> void:
	var team := PLRepositoryPlayers.shared().team(str(_pl_clubs()[0]))
	var squad: Array = []
	squad.append_array(team.get("starters", []))
	squad.append_array(team.get("bench", []))
	assert_gt(squad.size(), 0, "the team payload carried no players")
	for raw in squad:
		assert_false((raw as Dictionary).has("full_name"),
			"the match team payload kept full_name")


func test_player_full_name_resolves_blanks_and_missing_columns() -> void:
	var folder := TestScratch.new_dir("repo_legacy_player")
	var path := folder.path_join("legacy.sqlite")
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.close()
	assert_true(PLDatabase.open_path(path), "the legacy database did not open")
	assert_true(PLDatabase.execute("CREATE TABLE player (id TEXT PRIMARY KEY, name TEXT);"),
		"the legacy player table was not created")
	PLDatabase.execute("INSERT INTO player (id, name) VALUES ('p1', 'B. Saka');")
	PLRepositoryNames.shared().invalidate()
	assert_eq(PLRepositoryNames.shared().player_full_name("p1"), "B. Saka",
		"a missing full_name column did not fall back to name")
	assert_eq(str(PLRepositoryNames.shared().player_full_names_by_ids(["p1"]).get("p1", "")),
		"B. Saka", "a missing full_name column did not fall back in a batch")
	PLDatabase.execute("ALTER TABLE player ADD COLUMN full_name TEXT NOT NULL DEFAULT '';")
	PLDatabase.execute("UPDATE player SET full_name = '   ' WHERE id = 'p1';")
	PLRepositoryNames.shared().invalidate()
	assert_eq(PLRepositoryNames.shared().player_full_name("p1"), "B. Saka",
		"a blank full_name did not fall back to name")
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	TestScratch.clear(folder)


