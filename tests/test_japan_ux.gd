extends GdToolsTest


const SAVE_DIR := "saves_japan_ux"
const CACHE_DIR := "cache_japan_ux"
const SNAP := "_jpn_ux.sqlite"
const JAPAN := ["J1L", "J2L"]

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
	var base = LeagueSeason.create("_jpn_ux_base", "generated", "", 2284, JAPAN, true,
		["Japan"])
	assert_not_null(base, "the Japanese UX save was not created")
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
	assert_true(pristine_ready, "the Japanese UX pristine was never snapped")
	var season = TestSeasonMint.restore(save_path, name, SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_the_rules_notes_name_the_winter_break_and_no_extra_time() -> void:
	var season = _fresh("notes")
	var j1 := "\n".join(PackedStringArray(CompetitionProjectionDomestic.notes("J1L",
		season.save.rules_for("J1L"))))
	assert_true(j1.contains("WINTER BREAK · 20/DEC/2026 – 12/FEB/2027"),
		"the J1 winter break is missing: %s" % j1)
	var j2 := "\n".join(PackedStringArray(CompetitionProjectionDomestic.notes("J2L",
		season.save.rules_for("J2L"))))
	assert_true(j2.contains("NO EXTRA TIME OR PENALTIES"), "the J2 play-off lost its rule")
	assert_true(j2.contains("WINTER BREAK"), "the J2 winter break is missing")
	var notes := CompetitionProjectionJapan.rule_notes("J2L", season.save.rules_for("J2L"))
	assert_eq(notes.size(), 2, "the J2 rule notes did not keep both Japan lines")
	assert_eq(CompetitionProjectionJapan.rule_notes("PL", {}), [],
		"the Japan tiebreak leaked into England")


func test_the_j1_podium_section_lists_asian_places() -> void:
	var season = _fresh("asia")
	var asia: Array = LeagueSeasonSummary._section(season, "J1L").get("asia", [])
	assert_eq(asia.size(), 4, "J1 did not list three ACLE places and a play-off")
	var reasons: Array = asia.map(func(row): return str((row as Dictionary)["reason"]))
	assert_eq(reasons.count("ACLE LS"), 3)
	assert_eq(reasons.count("ACLE PS"), 1)
	assert_false(LeagueSeasonSummary._section(season, "J2L").has("asia"), "J2 listed Asia")


func test_the_levain_cup_lists_its_byes_and_the_emperors_cup_does_not() -> void:
	var season = _fresh("byes")
	var levain := LeagueCupView.byes_line(season.save, "LEVC")
	assert_true(levain.begins_with("4 BYES TO "), "the Levain byes are missing: %s" % levain)
	assert_eq(levain.split("  /  ").size(), 4, "the Levain byes are not four clubs")
	assert_eq(str(LeagueCupView.cup(season, "LEVC", "R1")["field"]), levain)
	assert_eq(LeagueCupView.byes_line(season.save, "EMPC"), "",
		"the Emperor's Cup listed a crowd of late entrants")
	assert_eq(LeagueCupView.byes_line(season.save, "NOPE"), "")
	var seeded := str(PLDatabase.row("SELECT member_id FROM competition_member WHERE "
		+ "competition_id = 'LEVC' AND member_kind = 'club' AND role = 'R2' "
		+ "ORDER BY member_id LIMIT 1;").get("member_id", ""))
	season.save.put_meta(LeagueCupPools.META, JSON.stringify({"season": 0,
		"entries": {"LEVC": {seeded: {"source": "J1 1ST"}}}}))
	season.save.reload()
	assert_true(LeagueCupView.byes_line(season.save, "LEVC").contains(" · J1 1ST"),
		"the Levain byes lost their source")
