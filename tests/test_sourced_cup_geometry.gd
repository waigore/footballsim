extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_sourced_cup_geometry")
var CACHE_DIR := TestScratch.dir("cache_test_sourced_cup_geometry")
const SEED := 2416
const CUP := "CSC"
const RULES := {"kind": "cup", "rounds": [{"id": "R1"}], "entrants": {"R1": 14},
	"entrant_sources": [
		{"round": "R1", "kind": "all_of_league", "competitions": ["SPL"]},
		{"round": "R1", "kind": "cup_winner", "competition": "SCUP",
			"fallback": {"competition": "SPL", "rank": 1}},
		{"round": "R1", "kind": "stub_pool", "nation": "AUT", "count": 1},
	]}

var season = null


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	season = TestAfcMint.create("Sourced Cup", SEED, ["SPL"], false)
	assert_not_null(season, "the sourced cup save was not created")
	PLDatabase.execute("INSERT OR REPLACE INTO competition (id, name, short_name, season_label, "
		+ "country, rules) VALUES (?, 'Custom Shield', 'CSC', '2026-27', 'Atlantis', ?);",
		[CUP, JSON.stringify(RULES)])
	PLDatabase.invalidate_caches()
	season.save.put_meta("cups", "on")


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func test_a_sourced_cup_is_active_and_pooled() -> void:
	assert_true(LeagueCupActive.sourced(season.save).has(CUP), "the sourced cup stayed dark")
	assert_true(LeagueCupActive.ids(season.save).has(CUP), "the active cups lost the sourced cup")
	var out := LeagueCupPools.rebuild(season, -1, {"SCUP": "outsider"}, {})
	assert_true(bool(out.get("ok", false)), "the pool rebuild failed")
	assert_false((out["entries"] as Dictionary).is_empty(), "the rebuild recorded no entries")
	assert_eq(LeagueMembership.members(CUP, "R1").size(), 14, "the pool is not fourteen")


func test_switched_off_cups_keep_the_sourced_cup_dark() -> void:
	season.save.put_meta("cups_off", "Atlantis")
	assert_false(LeagueCupActive.sourced(season.save).has(CUP), "a switched-off country stayed live")
	season.save.put_meta("cups_off", "")
	season.save.put_meta("cups", "off")
	assert_true(LeagueCupActive.sourced(season.save).is_empty(), "cups off still sourced a cup")
	season.save.put_meta("cups", "on")
