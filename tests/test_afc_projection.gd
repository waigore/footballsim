extends GdToolsTest


const SAVE_DIR := "saves_afc_projection"
const CACHE_DIR := "cache_afc_projection"
const SNAP := "_afc_projection.sqlite"

var pristine_ready := false
var opened: Array = []
var save_path := ""


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var base := TestAfcMint.create("_afc_projection_base", 2295)
	assert_not_null(base, "the AFC pristine was not created")
	TestSeasonMint.snapshot(base, save_path, SNAP)
	base.close()
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func _fresh(name: String):
	assert_true(pristine_ready, "the AFC pristine was never snapped")
	var season := TestSeasonMint.restore(save_path, name, SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_live_japan_bands_follow_the_afc_access() -> void:
	var season = _fresh("afc_proj_japan")
	var afc: Dictionary = season.save.rules_for("J1L").get("afc", {})
	assert_eq(int(afc.get("ACLE", 0)), 4, "J1 does not show four ACLE places")
	assert_eq(int(afc.get("ACLE PS", 0)), 1, "J1 does not show one ACLE PS place")
	assert_false(afc.has("ACLE PO"), "the display-only play-off band survived")
	assert_eq(CompetitionProjectionAfcLive.sync_bands(season.save), 0, "the bands resynced")
	var rows := _rows("J1L")
	var entries := CompetitionProjectionJapan.entries(season, rows)
	assert_eq(entries.size(), 6, "J1 does not project 4 + 1 + 1 places")
	assert_eq(_pick(entries, rows, 0), "ACLE LS", "J1 1st is not ACLE")
	assert_eq(_pick(entries, rows, 3), "ACLE LS", "J1 4th is not ACLE")
	assert_eq(_pick(entries, rows, 4), "ACLE PS", "J1 5th is not ACLE PS")
	assert_eq(_pick(entries, rows, 5), "ACL2 GS", "a cup-off ACL2 place did not pass to 6th")
	assert_eq(str((entries[_id(rows, 0)] as Dictionary)["reason"]), "J1 1ST",
		"the J1 reason drifted")
	var notes := CompetitionProjectionJapan.notes(season, rows)
	assert_eq(str(notes[0]), "FEEDS AFC 2027/28", "J1 2026/27 does not feed AFC 2027/28")
	assert_false(notes.has(CompetitionProjectionAsia.DISPLAY), "the display-only note survived")


func test_a_finished_final_seats_the_next_holder() -> void:
	var season = _fresh("afc_proj_holder")
	var rows := _rows("J1L")
	season.save.put_meta(LeagueAfcDraw.WINNER_META % "ACLE", _id(rows, 9))
	var entries := CompetitionProjectionJapan.entries(season, rows)
	assert_eq(_pick(entries, rows, 9), "ACLE LS", "the ACLE winner was not projected into LS")
	assert_eq(str((entries[_id(rows, 9)] as Dictionary)["reason"]), "ACLE HOLDER",
		"the holder reason is missing")
	assert_eq(_pick(entries, rows, 3), "ACLE PS", "J1 4th did not move down to PS")
	assert_false(entries.has(_id(rows, 5)), "J1 6th kept a place after the holder moved in")


func test_korea_and_australia_project_live_places() -> void:
	var season = _fresh("afc_proj_others")
	var korea := _rows("KL1")
	var picks := CompetitionProjectionKorea.entries(season, korea)
	assert_eq(_pick(picks, korea, 2), "ACLE LS", "K League 1 3rd is not ACLE")
	assert_eq(_pick(picks, korea, 3), "ACLE PS", "K League 1 4th is not ACLE PS")
	assert_eq(_pick(picks, korea, 4), "ACL2 GS", "K League 1 5th is not ACL2")
	assert_true(str(CompetitionProjectionKorea.notes(season, korea)[0]).begins_with("FEEDS AFC"),
		"the Korean note does not name the AFC season")
	var ladder: Array = [_row("NZL-AKL1", 1), _row("AUS-SYD1", 2), _row("NZL-WEL1", 3),
		_row("AUS-PER1", 4), _row("AUS-BRI1", 5)]
	var aus := CompetitionProjectionAfc.entries(season, ladder)
	assert_eq(aus.size(), 3, "Australia does not project 1 + 1 + 1 places")
	assert_false(aus.has("NZL-AKL1") or aus.has("NZL-WEL1"), "a New Zealand club was projected")
	assert_eq(str((aus["AUS-SYD1"] as Dictionary)["round"]), "LS", "the top Australian is not LS")
	assert_eq(str((aus["AUS-PER1"] as Dictionary)["round"]), "PS", "the next Australian is not PS")
	var notes := CompetitionProjectionAfc.notes(season, ladder)
	assert_true(str(notes[0]).begins_with("FEEDS AFC"), "the A-League note is not live")
	assert_true(" ".join(PackedStringArray(notes)).contains("INELIGIBLE"),
		"the New Zealand note was lost")


func test_live_bands_survive_a_reload() -> void:
	var season = _fresh("afc_proj_reload")
	var stored: Variant = JSON.parse_string(str(PLDatabase.row(
		"SELECT afc FROM league_rules WHERE competition_id = 'J1L';").get("afc", "")))
	assert_true(stored is Dictionary and int((stored as Dictionary).get("ACLE", 0)) == 4,
		"the live bands were not saved with the rules")
	season.save.reload()
	var afc: Dictionary = season.save.rules_for("J1L").get("afc", {})
	assert_eq(int(afc.get("ACLE", 0)), 4, "a reload dropped the live ACLE places")
	assert_eq(int(afc.get("ACLE PS", 0)), 1, "a reload dropped the live ACLE PS place")
	assert_false(afc.has("ACLE PO"), "a reload restored the display-only play-off band")
	var state := LeagueSeasonState.build(season).get("rules_by", {})
	var rebuilt: Dictionary = (state.get("J1L", {}) as Dictionary).get("afc", {})
	assert_eq(int(rebuilt.get("ACLE", 0)), 4, "the table state rebuilt stale J1 bands")
	assert_false(rebuilt.has("ACLE PO"), "the table state rebuilt the old J1 band key")


func test_afc_off_keeps_the_display_only_bands() -> void:
	var season = _fresh("afc_proj_off")
	season.save.put_meta("afc", "off")
	var rows := _rows("J1L")
	assert_false(CompetitionProjectionAfcLive.runs(season), "an off save projected live places")
	assert_eq(CompetitionProjectionAfcLive.sync_bands(season.save), 0, "an off save synced bands")
	assert_true(CompetitionProjectionJapan.notes(season, rows).has(CompetitionProjectionAsia.DISPLAY),
		"an off save lost the display-only note")
	assert_eq(LeagueCupPoolJapan.afc_entrants(), [], "an off save gave Levain AFC byes")


func test_levain_byes_go_to_the_japanese_afc_entrants() -> void:
	_fresh("afc_proj_levain")
	var entrants := LeagueCupPoolJapan.afc_entrants()
	assert_eq(entrants, ["JPN-KAS1", "JPN-KOB1", "JPN-KSW1", "JPN-KYO1", "JPN-GAM1", "JPN-MAC1"],
		"the Levain byes did not read the Japanese AFC field")
	var top := ["JPN-MAC1", "JPN-KYO1", "JPN-KAS1", "JPN-XXX1", "JPN-GAM1", "JPN-KOB1"]
	assert_eq(LeagueCupPoolJapan.byes(-1, top, entrants).size(), 4, "Levain did not give four byes")
	assert_eq(CompetitionProjectionAfcLive.feeds(_fresh("afc_proj_feeds"), "KL1").left(9),
		"FEEDS AFC", "an unknown league did not name a season")


func _rows(league: String) -> Array:
	var out: Array = []
	var at := 0
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? ORDER BY id;",
			[league]):
		at += 1
		out.append(_row(str(row["id"]), at))
	return out


func _row(club: String, position: int) -> Dictionary:
	return {"club_id": club, "position": position, "club_name": club}


func _id(rows: Array, at: int) -> String:
	return str((rows[at] as Dictionary)["club_id"])


func _pick(entries: Dictionary, rows: Array, at: int) -> String:
	var pick: Dictionary = entries.get(_id(rows, at), {})
	return "%s %s" % [str(pick.get("comp", "")), str(pick.get("round", ""))]
