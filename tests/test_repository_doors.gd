extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_repository_doors")


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	PLRepository.shared().invalidate()


func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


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
	PLRepository.shared().invalidate()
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
	PLRepository.shared().invalidate()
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


func test_batch_doors_accept_empty_input() -> void:
	assert_eq(PLRepository.shared().clubs_by_ids([]).size(), 0, "empty clubs batch is not empty")
	assert_eq(PLRepository.shared().club_names_by_ids([""]).size(), 0, "blank id produced a name")
	assert_eq(PLRepository.shared().player_names_by_ids([]).size(), 0, "empty player batch is not empty")
