extends GdToolsTest


const SAVE_DIR := "saves_japan_cups"
const CACHE_DIR := "cache_japan_cups"
const SNAP := "_jpn_cups.sqlite"
const JAPAN := ["J1L", "J2L"]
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
	var base = LeagueSeasonBoot.create("_jpn_cups_base", "generated", "", 2285, JAPAN, true,
		["Japan"])
	assert_not_null(base, "the Japanese cup save was not created")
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
	assert_true(pristine_ready, "the Japanese cup pristine was never snapped")
	var season = TestSeasonMint.restore(save_path, name, SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _seed_archive() -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for competition_id in JAPAN:
		var pos := 0
		for row in PLDatabase.rows("SELECT id, name FROM club WHERE competition_id = ? "
				+ "AND stub = 0 ORDER BY id;", [competition_id]):
			pos += 1
			PLDatabase.execute(
				"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
				+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
				[PLAYED, competition_id, str(row["id"]), str(row["name"]), pos, 100 - pos])
	PLDatabase.transaction("COMMIT;")


func _count(rows: Array, cup: String) -> Dictionary:
	var out := {}
	var seen := {}
	for raw in rows:
		var row: Dictionary = raw
		if str(row["comp"]) != cup:
			continue
		assert_false(seen.has(str(row["club"])), "%s enters %s twice" % [row["club"], cup])
		seen[str(row["club"])] = true
		var key := "%s %s" % [str(row["role"]), str(row["source"])]
		out[key] = int(out.get(key, 0)) + 1
	return out


func _entrants(competition_id: String, round_id: String) -> int:
	return int(PLDatabase.row("SELECT COUNT(*) AS n FROM competition_member WHERE "
		+ "competition_id = ? AND member_kind = 'club' AND role = ?;",
		[competition_id, round_id]).get("n", 0))


func _ties(competition_id: String, round_id: String) -> int:
	return int(PLDatabase.row("SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? "
		+ "AND stage = ?;", [competition_id, round_id]).get("n", 0))


func test_a_japanese_save_draws_both_cups_in_round_one() -> void:
	var season = _fresh("active")
	var active := LeagueCupActive.ids(season.save)
	assert_true(active.has("EMPC"), "the Emperor's Cup is not active")
	assert_true(active.has("LEVC"), "the Levain Cup is not active")
	assert_eq(_ties("EMPC", "R1"), 32, "the Emperor's Cup first round is not 32 ties")
	assert_eq(_ties("LEVC", "R1"), 28, "the Levain Cup first round is not 28 ties")


func test_the_pools_seat_sixty_four_and_sixty_clubs() -> void:
	var rows := LeagueCupPoolRows.for_country("Japan", PLAYED, {}, {})
	assert_eq(_count(rows, "EMPC"), {"R1 STUB SLOT": 24, "R1 J1 LEAGUE": 20, "R1 J2 LEAGUE": 20})
	var table := LeagueCupPoolRows.places(PLAYED, "J1L")
	assert_eq(_count(rows, "LEVC"), {"R2 J1 1ST": 1, "R2 J1 2ND": 1, "R2 J1 3RD": 1,
		"R2 J1 4TH": 1, "R1 J1 LEAGUE": 16, "R1 J2 LEAGUE": 20, "R1 J3 STUB SLOT": 20})
	var byes: Array = rows.filter(func(r): return str(r["comp"]) == "LEVC" and str(r["role"]) == "R2")
	assert_eq(byes.map(func(r): return str(r["club"])), table.slice(0, 4),
		"the byes are not last season's J1 top four")
	assert_eq(LeagueCupPoolJapan.stubs(3).size(), 20, "the Levain Cup lost its J3 sides")


func test_afc_entrants_take_the_byes_best_finish_first() -> void:
	var table := LeagueCupPoolRows.places(PLAYED, "J1L")
	var top := LeagueCupPoolRows._tier("J1L", PLAYED)
	assert_eq(LeagueCupPoolJapan.byes(PLAYED, top, [table[9], table[2]]),
		[table[2], table[9], table[0], table[1]], "AFC entrants were not seated first")
	var rows := LeagueCupPoolJapan.rows(PLAYED, [table[9]])
	var bye: Array = rows.filter(func(r): return str(r["club"]) == str(table[9]) \
		and str(r["comp"]) == "LEVC")
	assert_eq(str(bye[0]["source"]), "AFC ENTRANT")
	assert_eq(LeagueCupPoolJapan.place(0), "J1 LEAGUE")
	assert_eq(LeagueCupPoolJapan.place(11), "J1 11TH")


func test_the_lower_side_hosts_and_the_pools_rebuild_cleanly() -> void:
	var season = _fresh("rebuild")
	var j1 := str(LeagueCupPoolRows.places(PLAYED, "J1L")[0])
	var j2 := str(LeagueCupPoolRows.places(PLAYED, "J2L")[0])
	assert_eq(str(CupHosting.host_order("EMPC", "R1", j1, j2)[0]), j2, "J1 hosted J2")
	var out := CountryCupPools.rebuild(season, "Japan", PLAYED, {}, {})
	assert_true(bool(out.get("ok", false)), "Japan did not rebuild")
	assert_eq(int(out.get("written", 0)), 124, "the two Japanese fields are not 64 + 60")
	assert_eq(_entrants("LEVC", "R2"), 4)
	assert_eq(_entrants("EMPC", "R1"), 64)
	for breach in GeometryCupScopes.cup_breaches():
		var detail := str((breach as Dictionary).get("detail", ""))
		assert_false(detail.contains("EMPC") or detail.contains("LEVC"), detail)


func test_both_cups_play_down_to_one_winner() -> void:
	var season = _fresh("finals")
	for cup in ["EMPC", "LEVC"]:
		var guard := 0
		while LeagueCupState.winner(cup) == "" and guard < 20:
			guard += 1
			var rows := PLDatabase.rows("SELECT * FROM league_fixture WHERE competition_id = ? "
				+ "AND status <> 'played' ORDER BY kickoff, id;", [cup])
			if rows.is_empty():
				break
			var day := str(rows[0]["kickoff"])
			for fx in rows:
				if str(fx["kickoff"]) == day:
					TestSeasonMint._force_special(season, fx)
			PLDatabase.invalidate_caches()
		assert_ne(LeagueCupState.winner(cup), "", "%s never crowned a winner" % cup)
		assert_eq(int(PLDatabase.row("SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = ? "
			+ "AND round_id = 'F' AND winner_club_id <> '';", [cup]).get("n", 0)), 1)
	assert_eq(_ties("LEVC", "QF"), 4, "the Levain quarter-finals are not single legs")
	assert_eq(_ties("LEVC", "SF"), 2, "the Levain semi-finals are not single legs")

