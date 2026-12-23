extends GdToolsTest


const SAVE_DIR := "saves_korea_podium"
const CACHE_DIR := "cache_korea_podium"
const KOREA := ["KL1", "KL2"]
const PLAYOFF := {
	"ladder": {"pairs": [[4, 5], [3, "W1"]], "legs": 1, "level_after_90": "higher"},
	"cross_tier": {"ties": [[11, 2], [10, "LADDER"]], "legs": 2, "away_goals": false,
		"extra_time": true, "penalties": true, "foreign_cap": 4},
}

var season = null
var save_path := ""


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeason.create("_kor_podium", "generated", "", 2289, KOREA, true,
		["South Korea"])


func after_all() -> void:
	if season != null:
		season.close()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func test_the_k1_podium_section_lists_asian_places() -> void:
	assert_not_null(season, "the Korean podium save was not created")
	var asia: Array = LeagueSeasonSummary._section(season, "KL1").get("asia", [])
	var reasons: Array = asia.map(func(row): return str((row as Dictionary)["reason"]))
	assert_eq(reasons.count("ACLE LS"), 2, "K1 did not list two ACLE league-stage places")
	assert_eq(reasons.count("ACLE PS"), 1, "K1 did not list the ACLE preliminary place")
	assert_false(LeagueSeasonSummary._section(season, "KL2").has("asia"), "K2 listed Asia")


func test_the_k2_podium_lists_the_ladder_and_cross_tier_ties() -> void:
	var ladder := {"label": "PLAY-OFF 2", "home_name": "Chungnam Asan", "home_position": 3,
		"home_goals": 1, "away_goals": 1, "away_name": "Suwon Samsung Bluewings",
		"away_position": 5, "decided_by": KoreaPlayoff.LEVEL, "winner_club": "Chungnam Asan"}
	var cross := {"label": "PROMOTION-RELEGATION 2", "home": "KOR-JEO1",
		"top_club_id": "KOR-JEO1", "home_name": "Jeonbuk Hyundai Motors", "home_position": 10,
		"home_goals": 4, "away_goals": 3, "away_name": "Chungnam Asan", "away_position": 3,
		"extra_time": true, "pens_home": -1, "winner_club": "Jeonbuk Hyundai Motors",
		"winner_club_id": "KOR-JEO1"}
	var note := {"rounds": [{"name": "PLAY-OFFS", "ties": [ladder]},
		{"name": "PROMOTION-RELEGATION", "ties": [cross]}]}
	var lines := LeaguePodiumModel.playoff_lines(note, {"playoff": PLAYOFF})
	assert_eq(lines.size(), 4, "the K2 podium lost a header or a tie")
	assert_true(str(lines[0]).begins_with("PLAY-OFFS · ONE LEG AT THE HIGHER SEED"))
	assert_true(str(lines[1]).ends_with("LEVEL → HIGHER SEED Chungnam Asan THROUGH"))
	assert_eq(lines[2], "PROMOTION-RELEGATION · 2 LEGS · NO AWAY GOALS · "
		+ "EXTRA TIME THEN PENALTIES · FOREIGN CAP 4 BOTH SIDES")
	assert_eq(lines[3], "PROMOTION-RELEGATION 2  Jeonbuk Hyundai Motors (K1 10) 4 – 3 "
		+ "Chungnam Asan (K2 3) AGG AET  · JEONBUK HYUNDAI MOTORS STAYS UP")
	cross["pens_home"] = 4
	cross["pens_away"] = 3
	cross["winner_club_id"] = "KOR-ASA1"
	cross["winner_club"] = "Chungnam Asan"
	assert_true(KoreaPodiumLines.cross_line(cross)
		.ends_with("AGG (4–3 PENS)  · CHUNGNAM ASAN GOES UP"), "the shoot-out winner is missing")
