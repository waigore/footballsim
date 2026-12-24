extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_repository_doors")
var SAVE_DIR := TestScratch.dir("saves_test_repository_doors")


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	PLDatabase.invalidate_caches()


func after_all() -> void:
	LeagueSave.close()
	TestScratch.clear(SAVE_DIR)
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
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


func test_entity_label_country_uses_the_door() -> void:
	var club_id := str(_pl_clubs()[0])
	assert_eq(EntityLabel.club_country(club_id), PLRepository.shared().club_country(club_id),
		"EntityLabel reads its own country cache")


func test_clubs_by_ids_matches_single() -> void:
	var ids := _pl_clubs().slice(0, 8)
	var batch := PLRepository.shared().clubs_by_ids(ids)
	for raw in ids:
		var club_id := str(raw)
		var single := PLRepository.shared().club(club_id)
		var grouped: Dictionary = batch.get(club_id, {})
		assert_eq(grouped.keys().size(), single.keys().size(), "%s batch shape differs" % club_id)
		for key in single:
			assert_eq(str(grouped.get(key)), str(single.get(key)),
				"%s field %s differs" % [club_id, key])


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


func test_bound_meta_and_doors_read_the_save_only() -> void:
	var save := LeagueSaveBoot.create("Bound Doors", LeagueRules.defaults(), 2476, ["PL"])
	assert_not_null(save, "the bound save was not created: %s" % LeagueSave.last_error)
	LeagueSave.current = save
	PLDatabase.execute(
		"INSERT OR IGNORE INTO league_table (club_id, competition_id, season_index) "
		+ "SELECT id, competition_id, 0 FROM club WHERE competition_id = 'PL';")
	PLRepository.shared().invalidate()
	var repo := PLRepository.shared()
	var meta := repo.meta()
	for key in ["season_label", "current_date", "season_index", "name", "seed", "created_at"]:
		assert_true(meta.has(key), "the bound meta door lost %s" % key)
	for key in ["snapshot_date", "source", "ratings_source"]:
		assert_false(meta.has(key), "the bound meta door exposed %s" % key)
	assert_eq(repo.table("PL").size(), 20, "the bound table door lost the live league")
	assert_eq(repo.table("LL"), [], "the bound table door fell back to table_row")
	assert_eq(repo.leaders(6, "goals", "LL"), [],
		"the bound leaders door fell back to season_stat")
	assert_eq(repo.fixtures("", 8, "LL"), [], "the bound fixtures door fell back to fixture")
	assert_eq(repo.upcoming("", 6, "LL"), [], "the bound upcoming door fell back to fixture")
	var ll_club := str(repo.club_ids("LL")[0])
	assert_true((repo.club(ll_club)["table"] as Dictionary).is_empty(),
		"the bound club door fell back to table_row")
	var bulk := repo.clubs_by_ids([ll_club])
	assert_true(((bulk[ll_club] as Dictionary)["table"] as Dictionary).is_empty(),
		"the bound bulk club door fell back to table_row")
	assert_true(PositionRace.series(ll_club).is_empty(),
		"the bound position race fell back to fixture")
	LeagueSave.close()


func test_simulated_valuation_form_moves_only_after_sim_appearances() -> void:
	var save := LeagueSaveBoot.create("Valuation Doors", LeagueRules.defaults(), 2476, ["PL"])
	assert_not_null(save, "the valuation save was not created: %s" % LeagueSave.last_error)
	LeagueSave.current = save
	var repo := PLRepository.shared()
	var club_id := "ENG-MUN1"
	var player_id := str(repo.squad(club_id)[0]["id"])
	var before_player := repo.player(player_id)
	assert_true((before_player["season"] as Dictionary).is_empty(),
		"a pre-season player shows a real-world season line")
	assert_true((before_player["career"] as Dictionary).is_empty(),
		"a pre-season player shows a real-world career line")
	var pos := str(before_player["pos"])
	assert_eq(MarketValuation.form_mult(before_player["season"], pos), 1.0,
		"a player with no simulated appearances has a moved form multiplier")
	assert_ne(MarketValuation.form_mult({"apps": 4, "goals": 8, "assists": 4}, pos), 1.0,
		"the form multiplier ignored the apps key")
	var contract := {"end_date": "2027-06-30"}
	var day := "2026-08-15"
	var worth_before := MarketValuation.value(before_player, contract, day)
	PLDatabase.execute(
		"INSERT INTO league_player_stat (player_id, competition_id, club_id, season_index, "
		+ "apps, goals, assists, yellow, red) VALUES (?, 'PL', ?, 0, 4, 8, 4, 1, 0);",
		[player_id, club_id])
	repo.invalidate()
	var after_player := repo.player(player_id)
	var line: Dictionary = after_player["season"]
	assert_eq(int(line.get("matches", -1)), 4, "the season line lost its matches")
	assert_eq(int(line.get("apps", -1)), 4, "the season line lost its apps")
	assert_eq(int(line.get("goals", -1)), 8, "the season line lost its goals")
	assert_eq(int(line.get("yellow", -1)), 1, "the season line lost its cards")
	assert_eq(str(line.get("season_label", "")), save.season_label(),
		"the season line lost its label")
	assert_eq(int((after_player["career"] as Dictionary).get("matches", -1)), 4,
		"the career line lost the live season")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_season_archive (season_index, player_id, player_name, "
		+ "competition_id, club_id, apps, goals, assists, yellow, red) "
		+ "VALUES (0, ?, 'Archived', 'PL', ?, 2, 1, 0, 0, 0);", [player_id, club_id])
	repo.invalidate()
	var archived := repo.player(player_id)
	assert_eq(int((archived["career"] as Dictionary).get("matches", -1)), 6,
		"the career line did not add the archived season")
	assert_eq(int((archived["season"] as Dictionary).get("matches", -1)), 4,
		"the season line picked up an archived row")
	var worth_after := MarketValuation.value(archived, contract, day)
	assert_gt(worth_after, worth_before, "simulated form did not move the player's value")
	assert_ne(MarketValuation.form_mult(archived["season"], pos), 1.0,
		"simulated form left the multiplier neutral")
	LeagueSave.close()

