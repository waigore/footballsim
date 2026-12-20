extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_turkey_cup_ux")
var CACHE_DIR := TestScratch.dir("cache_test_turkey_cup_ux")
const SEED := 1883

var opened: Array = []


func before_all() -> void:
	MarketWindows.reset()
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	MarketWindows.reset()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh() -> LeagueSeason:
	var current := MarketSandbox.open_cached("Turkey Cup UX", SEED, ["TSL", "TL1"], true,
		[], false, false)
	assert_not_null(current, "the Turkey cup UX season was not created")
	opened.append(current)
	return current


func _club_of(competition_id: String, offset: int = 0) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id LIMIT 1 OFFSET ?;",
		[competition_id, offset]).get("id", ""))


func test_the_super_kupa_sheet_and_turkiye_kupasi_bracket_are_readable() -> void:
	var current := _fresh()
	var tsk := LeagueCupView.cup(current, "TSK", "SF")
	var rounds: Array = tsk.get("rounds", [])
	assert_false(rounds.is_empty(), "the Super Kupa sheet has no rounds")
	var ties: Array = []
	for row in rounds:
		if str((row as Dictionary).get("id", "")) == "SF":
			ties = (row as Dictionary).get("ties", [])
	assert_eq(ties.size(), 2, "the Super Kupa semi-finals are not two ties")
	assert_eq(str((ties[0] as Dictionary).get("venue", "")), "Konya Büyükşehir Stadium",
		"the first Super Kupa semi-final lost its venue")
	assert_eq(str((ties[1] as Dictionary).get("venue", "")), "Gaziantep Stadium",
		"the second Super Kupa semi-final lost its venue")
	var note := WikiCup.draw_note("TSK", "SF")
	assert_true(note.contains("Konya Büyükşehir Stadium".to_upper())
		and note.contains("Gaziantep Stadium".to_upper()),
		"the Super Kupa draw note hid a neutral venue: %s" % note)
	var tk := LeagueCupView.cup(current, "TK", "R1")
	var tk_rounds: Array = tk.get("rounds", [])
	assert_eq(tk_rounds.size(), 7, "the Turkiye Kupasi bracket is not seven rounds")
	assert_eq(((tk_rounds[0] as Dictionary).get("ties", []) as Array).size(), 8,
		"the Turkiye Kupasi first round is not eight ties")
