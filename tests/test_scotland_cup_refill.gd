extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_scotland_cup_refill")
var CACHE_DIR := TestScratch.dir("cache_test_scotland_cup_refill")
const SEED := 9393
const SCOTTISH := ["SPL", "SCH"]

var season = null


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = TestCupMint.create("Scottish Cup Refill", "generated", "fixture_days", SEED,
		SCOTTISH, true, ["Scotland"])
	_seed_archive()


func _seed_archive() -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for cid in SCOTTISH:
		var pos := 0
		for club_id in PLRepository.shared().club_ids(cid):
			pos += 1
			PLDatabase.execute(
				"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
				+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
				[0, cid, str(club_id),
				 str(PLRepository.shared().club(str(club_id)).get("name", "")), pos, 100 - pos])
	PLDatabase.transaction("COMMIT;")


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func test_the_second_season_pool_refills() -> void:
	var rows := LeagueCupPoolRows.for_country("Scotland", 0, {}, {})
	var roles := {}
	var mixes := {}
	var seen := {}
	for row in rows:
		var key := "%s:%s" % [str(row["comp"]), str(row["role"])]
		roles[key] = int(roles.get(key, 0)) + 1
		var club := str(row["club"])
		var own := str(PLDatabase.row(
			"SELECT competition_id FROM club WHERE id = ?;", [club]).get("competition_id", ""))
		var mix: Dictionary = mixes.get(key, {})
		mix[own] = int(mix.get(own, 0)) + 1
		mixes[key] = mix
		var unique := "%s:%s" % [str(row["comp"]), club]
		assert_false(seen.has(unique), "%s enters %s twice" % [club, str(row["comp"])])
		seen[unique] = true
	assert_eq(int(roles.get("SCUP:R1", 0)), 40, "the refill's opening round is not forty")
	assert_eq(int(roles.get("SCUP:R32", 0)), 12, "the refill's round of 32 is not twelve")
	assert_eq(int(roles.get("SLC:R1", 0)), 22, "the refill's League Cup is not twenty-two")
	assert_eq(int(roles.get("SLC:R16", 0)), 5, "the refill's byes are not five")
	assert_eq(mixes.get("SCUP:R1", {}), {"SCUP": 10, "SCH": 10, "SL1": 10, "SL2": 10},
		"the refill's opening round is not the four agreed tiers")
	assert_eq(mixes.get("SCUP:R32", {}), {"SPL": 12},
		"the refill's round of 32 is not the twelve Premiership clubs")
	assert_eq(mixes.get("SLC:R1", {}), {"SL1": 5, "SCH": 10, "SPL": 7},
		"the refill's League Cup is not the agreed real-club mix")
	assert_eq(mixes.get("SLC:R16", {}), {"SPL": 5},
		"the refill's byes are not five Premiership clubs")
