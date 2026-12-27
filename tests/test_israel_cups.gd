extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_israel_cups")
var CACHE_DIR := TestScratch.dir("cache_test_israel_cups")
const SEED := 2570
const PAIR := ["IPL", "IL2"]
const SNAP := "_israel_cups.sqlite"

var season = null
var _restores := 0


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	TestIsraelCupMint.invalidate()
	season = TestIsraelCupMint.create("Israel Cups", SEED, PAIR, true, ["Israel"], false)
	assert_not_null(season, "the Israeli cup save was not created")
	TestSeasonMint.snapshot(season, SAVE_DIR, SNAP)


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	TestIsraelCupMint.invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _fresh() -> void:
	_restores += 1
	season = TestSeasonMint.restore(SAVE_DIR, "israel-cups-%d" % _restores, SNAP, season)
	assert_not_null(season, "the Israeli cup save did not restore")
	TestIsraelCupMint.bind_save(season.save)
	TestIsraelCupMint.invalidate()


func _ids(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


func _seed_archive(index: int) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for competition_id in PAIR:
		var pos := 0
		for row in PLDatabase.rows(
				"SELECT id, name FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
				[competition_id]):
			pos += 1
			PLDatabase.execute(
				"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
				+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
				[index, competition_id, str(row["id"]), str(row["name"]), pos, 100 - pos])
	PLDatabase.transaction("COMMIT;")


func test_the_israel_state_cup_pool_is_sixty_four_and_the_super_cup_pairs() -> void:
	_fresh()
	_seed_archive(0)
	assert_eq(str(LeagueCupPools.TOP.get("Israel", "")), "IPL",
		"the Israel State Cup pool does not read Ligat Ha'Al")
	var active := LeagueCupActive.ids(season.save)
	assert_true(active.has("ISC"), "an Israeli save did not activate the Israel State Cup")
	assert_true(active.has("ISSC"), "an Israeli save did not activate the Israel Super Cup")
	var ipl := _ids("IPL")
	assert_true(bool(LeagueCupPools.rebuild(season, 0, {}, {}).get("ok", false)),
		"the Israel State Cup pool did not rebuild")
	var reading := LeagueCupPools.reading(season.save, "ISC")
	assert_eq(reading.size(), 64, "the Israel State Cup pool is not sixty-four")
	var sources := {}
	for key in reading.keys():
		var row: Dictionary = reading[key]
		assert_eq(str(row.get("round", "")), "R1", "an ISC entrant skipped round one")
		sources[str(row.get("source", ""))] = int(
			sources.get(str(row.get("source", "")), 0)) + 1
	assert_eq(sources, {"LIGAT HA'AL": 14, "LIGA LEUMIT": 16, "STUB SLOT": 34},
		"the ISC pool is not 14 IPL + 16 IL2 + 34 stubs")
	assert_true(TestIsraelCupMint.cup_is_neutral("ISC", "F"),
		"the Israel State Cup final is not neutral")
	assert_true(TestIsraelCupMint.cup_venue("ISC", "F").contains("Teddy Stadium"),
		"the Israel State Cup final left Teddy Stadium")
	assert_eq(str(TestIsraelCupMint.cup_round_rule("ISC", "R1").get("host", "")), "lower",
		"the Israel State Cup first round does not host the lower club")
	assert_eq(str(TestIsraelCupMint.cup_round_rule("ISSC", "F").get("host", "")), "champion",
		"the Israel Super Cup does not host at the champion's ground")
	var field := TestIsraelCupMint.members("ISC", "R1")
	assert_eq(field.size(), 64, "the rebuilt Israel State Cup field is not sixty-four")
	var super_rows := LeagueCupPools.reading(season.save, "ISSC")
	assert_eq(super_rows.size(), 2, "the Israel Super Cup pool is not two clubs")
	assert_eq(str((super_rows[str(ipl[0])] as Dictionary).get("source", "")), "IPL 1ST",
		"the Israel Super Cup does not take the IPL champion")
	assert_eq(str((super_rows[str(ipl[1])] as Dictionary).get("source", "")),
		"ISC OFF · IPL 2ND", "an off State Cup did not fall back to the IPL runner-up")
	assert_true(bool(LeagueCupPools.rebuild(season, 0, {"ISC": str(ipl[4])}, {}).get(
		"ok", false)), "the Israel State Cup pool did not rebuild with a winner")
	super_rows = LeagueCupPools.reading(season.save, "ISSC")
	assert_true(super_rows.has(str(ipl[4])), "the ISC winner missed the Israel Super Cup")
	assert_eq(str((super_rows[str(ipl[4])] as Dictionary).get("source", "")), "ISC WINNER",
		"the ISC winner lost its Super Cup source")
	assert_true(bool(LeagueCupPools.rebuild(season, 0, {"ISC": str(ipl[0])}, {}).get(
		"ok", false)), "the Israel State Cup pool did not rebuild on a double")
	super_rows = LeagueCupPools.reading(season.save, "ISSC")
	assert_true(super_rows.has(str(ipl[1])), "a double did not fall back to the IPL runner-up")
	assert_eq(str((super_rows[str(ipl[1])] as Dictionary).get("source", "")),
		"DOUBLE · IPL 2ND", "the double fallback lost its source")
