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


func test_turkey_cup_surfaces_name_the_field_and_venue_and_refill_pools() -> void:
	var current := _fresh()
	assert_eq(LeagueCupPools.TOP.get("Turkey", ""), "TSL",
		"the cup pool map lost Turkey")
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
	var tsl_ids: Array = []
	for row in PLDatabase.rows(
			"SELECT id, name FROM club WHERE competition_id = 'TSL' AND stub = 0 "
			+ "ORDER BY id LIMIT 4;"):
		tsl_ids.append([str(row["id"]), str(row["name"])])
	assert_eq(tsl_ids.size(), 4, "the Super Lig has too few clubs for the archive")
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for i in range(tsl_ids.size()):
		var pair: Array = tsl_ids[i]
		PLDatabase.execute(
			"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
			+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
			[0, "TSL", str(pair[0]), str(pair[1]), i + 1, 90 - i])
	PLDatabase.transaction("COMMIT;")
	var winners := {"TK": _club_of("TL1")}
	var runners := {"TK": _club_of("TL1", 1)}
	var rebuilt := LeagueCupPools.rebuild(current, 0, winners, runners)
	assert_true(bool(rebuilt.get("ok", false)), "the Turkey cup pools did not rebuild")
	assert_true((rebuilt.get("countries", []) as Array).has("Turkey"),
		"the cup pool rebuild skipped Turkey")
	var entries := LeagueCupPools.reading(current.save, "TSK")
	assert_eq(entries.size(), 4, "the rebuilt Super Kupa field is not four clubs")
	var line := LeagueCupPools.field_line(current.save, "TSK")
	assert_true(line.begins_with("FIELD"), "the Super Kupa page carries no field line")
	assert_true(line.contains("TSL 1ST"), "the field line does not name the champion")
	assert_true(line.contains("TK WINNER"), "the field line does not name the cup winner")
	assert_eq(str(LeagueCupView.cup(current, "TSK", "SF").get("field", "")), line,
		"the Super Kupa view drops the field line")
	var counts := {}
	for row in PLDatabase.rows(
			"SELECT competition_id, role, COUNT(*) AS n FROM competition_member "
			+ "WHERE competition_id IN ('TK', 'TSK') GROUP BY competition_id, role;"):
		counts["%s:%s" % [str(row["competition_id"]), str(row["role"])]] = int(row["n"])
	assert_eq(int(counts.get("TK:R1", 0)), 16, "the rebuild lost a cup stub round")
	assert_eq(int(counts.get("TK:R2", 0)), 20, "the rebuild lost a 1. Lig cup round")
	assert_eq(int(counts.get("TK:R32", 0)), 18, "the rebuild lost a Super Lig cup round")
	assert_eq(int(counts.get("TSK:SF", 0)), 4, "the rebuild lost the Super Kupa field")

