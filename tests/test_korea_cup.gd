extends GdToolsTest


const SAVE_DIR := "saves_korea_cup"
const CACHE_DIR := "cache_korea_cup"
const SNAP := "_kor_cup.sqlite"
const KOREA := ["KL1", "KL2"]
const PLAYED := 0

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
	var base = TestCupMint.create("_kor_cup_base", "generated", "", 2292,
		["PL"] + KOREA, true, ["South Korea"])
	assert_not_null(base, "the Korean cup save was not created")
	_seed_archive()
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
	assert_true(pristine_ready, "the Korean cup pristine was never snapped")
	var season = TestSeasonMint.restore(save_path, name, SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _seed_archive() -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for competition_id in KOREA:
		var pos := 0
		for row in PLDatabase.rows("SELECT id, name FROM club WHERE competition_id = ? "
				+ "AND stub = 0 ORDER BY id DESC;", [competition_id]):
			pos += 1
			PLDatabase.execute(
				"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
				+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
				[PLAYED, competition_id, str(row["id"]), str(row["name"]), pos, 100 - pos])
	PLDatabase.transaction("COMMIT;")


func _count(rows: Array) -> Dictionary:
	var out := {}
	var seen := {}
	for raw in rows:
		var row: Dictionary = raw
		assert_eq(str(row["comp"]), LeagueCupPoolKorea.CUP, "a Korean row named another cup")
		assert_false(seen.has(str(row["club"])), "%s enters the Korea Cup twice" % row["club"])
		seen[str(row["club"])] = true
		var key := "%s %s" % [str(row["role"]), str(row["source"])]
		out[key] = int(out.get(key, 0)) + 1
	return out


func _entrants(round_id: String) -> int:
	return int(PLDatabase.row("SELECT COUNT(*) AS n FROM competition_member WHERE "
		+ "competition_id = 'KORC' AND member_kind = 'club' AND role = ?;",
		[round_id]).get("n", 0))


func _ties(round_id: String) -> Array:
	return PLDatabase.rows("SELECT kickoff FROM league_fixture WHERE competition_id = 'KORC' "
		+ "AND stage = ?;", [round_id])


func test_a_korean_save_draws_the_korea_cup_on_the_korean_cycle() -> void:
	var season = _fresh("active")
	assert_true(LeagueCupActive.ids(season.save).has("KORC"), "the Korea Cup is not active")
	assert_eq(SeasonHemisphere.cups(season, SeasonHemisphere.KOREA), ["KORC"],
		"the Korea Cup does not ride the Korean cycle")
	var first := _ties("R1")
	assert_eq(first.size(), 18, "the Korea Cup first round is not eighteen ties")
	for row in first:
		assert_true(str(row["kickoff"]).begins_with("2026-03"), "round one is not in March")


func test_the_pool_staggers_sixty_two_clubs_over_four_rounds() -> void:
	var rows := LeagueCupPoolRows.for_country("South Korea", PLAYED, {}, {})
	assert_eq(_count(rows), {"R1 STUB SLOT": 36, "R2 K LEAGUE 2": 14, "R3 K LEAGUE 1": 8,
		"R16 K LEAGUE 1 TOP 4": 4}, "the Korea Cup field is not staggered 36/14/8/4")
	var table := LeagueCupPoolRows.places(PLAYED, "KL1")
	var late: Array = rows.filter(func(r): return str(r["role"]) == "R16")
	assert_eq(late.map(func(r): return str(r["club"])), table.slice(0, 4),
		"the round of 16 entrants are not last season's top four")
	var top := LeagueCupPoolRows._tier("KL1", PLAYED)
	var promoted := str(top[top.size() - 1])
	assert_eq(LeagueCupPoolKorea.late_entrants(PLAYED, [promoted, table[5]]),
		[table[5], promoted], "the late entrants did not follow last season's order")
	assert_eq(LeagueCupPoolKorea.late_entrants(PLAYED, ["KOR-NEW"]), ["KOR-NEW"],
		"a club missing from last season's table was not seated")


func test_the_pool_rebuilds_cleanly_and_passes_the_cup_geometry() -> void:
	var season = _fresh("rebuild")
	var out := CountryCupPools.rebuild(season, "South Korea", PLAYED, {}, {})
	assert_true(bool(out.get("ok", false)), "South Korea did not rebuild")
	assert_eq(int(out.get("written", 0)), 62, "the Korea Cup field is not sixty-two")
	assert_eq([_entrants("R1"), _entrants("R2"), _entrants("R3"), _entrants("R16")],
		[36, 14, 8, 4], "the rebuilt rounds lost entrants")
	for breach in GeometryCupScopes.cup_breaches():
		assert_false(str((breach as Dictionary).get("detail", "")).contains("KORC"),
			str((breach as Dictionary).get("detail", "")))

