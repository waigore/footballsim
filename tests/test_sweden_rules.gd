extends GdToolsTest


const SEED := 2365
const DATE := "2026-08-20"
const LEAGUES := ["ASV", "SUP"]

var SAVE_DIR := TestScratch.dir("saves_test_sweden_rules")
var CACHE_DIR := TestScratch.dir("cache_test_sweden_rules")
var opened: Array = []
var season = null


func before_all() -> void:
	TestSwedenSquadProbe.market_guard(false)
	TestSwedenMint.set_uefa_guard(false)
	TestSwedenSquadProbe.windows_reset()
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var base = TestSwedenSquadProbe.boot_season("_swe_rules_base", SEED, LEAGUES,
		["Sweden"])
	assert_not_null(base, "the Swedish base season was not created: %s"
		% TestSwedenSquadProbe.last_error())
	TestSeasonMint.snapshot(base, SAVE_DIR, "_swe_rules.sqlite")
	base.close()
	var mixed = TestSwedenMint.rollover_fixture("_swe_cycle_base", 2365,
		["PL", "ASV", "SUP"], true)
	assert_not_null(mixed, "the Sweden and England cycle fixture was not created")
	TestSeasonMint.snapshot(mixed, SAVE_DIR, "_swe_cycle.sqlite")
	mixed.close()


func after_all() -> void:
	TestSwedenSquadProbe.market_guard(true)
	TestSwedenMint.set_uefa_guard(true)
	for item in opened:
		item.close()
	opened.clear()
	season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	TestSwedenSquadProbe.windows_reset()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(PLDatabase.cache_dir)


func _open():
	season = TestSeasonMint.restore(SAVE_DIR, "swe_rules_%d" % opened.size(),
		"_swe_rules.sqlite")
	assert_not_null(season, "the Swedish season was not restored")
	opened.append(season)
	return season


func _clubs(competition_id: String, count: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id, name FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id LIMIT ?;",
			[competition_id, count]):
		out.append({"id": str(row["id"]), "name": str(row["name"])})
	return out


func _ids(rows: Array) -> Array:
	var out: Array = []
	for raw in rows:
		out.append(str((raw as Dictionary).get("club_id", "")))
	return out


func _fixture(id: String, home: String, away: String, hg: int, ag: int) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "home_club_id, away_club_id, home_goals, away_goals, status, stage, result_kind) "
		+ "VALUES (?, 'ASV', 1, '2026-05-01', ?, ?, ?, ?, 'played', '', '');",
		[id, home, away, hg, ag])


func test_the_svenska_cupen_puts_every_club_into_the_first_round() -> void:
	_open()
	var rows := TestSwedenProbe.cup_rows("Sweden", 0)
	assert_eq(rows.size(), 64, "the Svenska Cupen field is not sixty-four clubs")
	var sources := {}
	var clubs := {}
	for raw in rows:
		var row: Dictionary = raw
		assert_eq(str(row["comp"]), "SVC", "a Swedish pool row left the Svenska Cupen")
		assert_eq(str(row["role"]), "R1", "a club skipped the first round")
		sources[str(row["source"])] = int(sources.get(str(row["source"]), 0)) + 1
		clubs[str(row["club"])] = true
	assert_eq(clubs.size(), 64, "a club entered the Svenska Cupen twice")
	assert_eq(int(sources.get("ALLSVENSKAN", 0)), 16, "not every Allsvenskan club entered")
	assert_eq(int(sources.get("SUPERETTAN", 0)), 16, "not every Superettan club entered")
	assert_eq(int(sources.get("STUB SLOT", 0)), 32, "the stub slots do not fill the field")
	var rebuilt := TestSwedenProbe.cup_rebuild(season, 0)
	assert_in("Sweden", rebuilt.get("countries", []),
		"the pool rebuild skipped Sweden without an archived table")
	assert_eq((rebuilt.get("entries", {}) as Dictionary).get("SVC", {}).size(), 64,
		"the rebuilt Svenska Cupen does not hold sixty-four entrants")


func test_svff_order_reads_goal_difference_and_goals_before_head_to_head() -> void:
	_open()
	var pair := _clubs("ASV", 2)
	var a := str(pair[0]["id"])
	var b := str(pair[1]["id"])
	var rules := {"h2h_tiebreak": true, "gd_gf_before_h2h": true}
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'ASV';")
	_fixture("swe-h2h-1", a, b, 1, 0)
	_fixture("swe-h2h-2", b, a, 0, 0)
	var by_gd: Array = [
		{"club_id": b, "club_name": str(pair[1]["name"]), "points": 12, "gf": 6, "ga": 5},
		{"club_id": a, "club_name": str(pair[0]["name"]), "points": 12, "gf": 5, "ga": 6},
	]
	assert_eq(_ids(TestSwedenProbe.tff_sort("ASV", by_gd.duplicate(), rules)), [b, a],
		"head-to-head jumped ahead of overall goal difference")
	var level: Array = [
		{"club_id": b, "club_name": str(pair[1]["name"]), "points": 12, "gf": 5, "ga": 5},
		{"club_id": a, "club_name": str(pair[0]["name"]), "points": 12, "gf": 5, "ga": 5},
	]
	assert_eq(_ids(TestSwedenProbe.tff_sort("ASV", level.duplicate(), rules)), [a, b],
		"head-to-head did not settle a tie on points, goal difference and goals")
	assert_eq(TestSwedenProbe.tiebreakers_pick("ASV", {}),
		TestSwedenProbe.tiebreakers_sweden(), "the projection lost the SvFF order")
	var notes := TestSwedenProbe.projection_notes("SUP", season.save.rules_for("SUP"))
	assert_in("SVFF · GOAL DIFFERENCE AND GOALS FOR BEFORE HEAD-TO-HEAD", notes,
		"the SvFF order note is missing")
	assert_in("CALENDAR-YEAR SEASON · APRIL TO NOVEMBER · ROLLS IN DECEMBER", notes,
		"the calendar-year note is missing")
	assert_in("SUPERETTAN · 3RD V 4TH PRELIMINARY → ALLSVENSKAN 14TH FINAL "
		+ "· BOTH TWO-LEGGED", notes, "the two-stage play-off note is missing")
	assert_eq(TestSwedenProbe.projection_entry_label(season.save.rules_for("SUP")),
		"TWO-STAGE PLAY-OFF", "the play-off entry label moved")
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'ASV';")


func test_the_svff_market_oracle_reads_every_club_rule() -> void:
	_open()
	var club := str(_clubs("ASV", 1)[0]["id"])
	var other := str(_clubs("SUP", 1)[0]["id"])
	assert_true(MarketSweden.applies("ASV", ""), "a Swedish competition needs no club id")
	assert_false(MarketSweden.applies("PL", ""), "a non-Swedish competition applied")
	assert_false(MarketSweden.applies("ASV", "SWE-NOPE"), "a missing club read SvFF")
	assert_false(MarketSweden.applies("ASV", "SWE-STK1"), "a stub club read SvFF")
	assert_eq(MarketSweden.min_pct("PL"), -1, "a non-Swedish competition holds a percentage")
	assert_eq(MarketSweden.non_homegrown_cap("PL"), -1, "a non-Swedish competition holds a cap")
	assert_eq(MarketSweden.min_homegrown(0, "ASV"), 0, "an empty sheet needs a majority")
	assert_eq(MarketSweden.min_homegrown(5, "PL"), 0, "a non-Swedish sheet needs a majority")
	assert_eq(MarketSweden.xi_cap("ASV"), 5, "the Allsvenskan XI cap moved")
	assert_eq(MarketSweden.xi_cap("PL"), -1, "a non-Swedish XI holds a cap")
	assert_eq(MarketSweden.allowed_non_homegrown(0, "ASV"), -1,
		"an empty sheet gained an allowance")
	assert_eq(MarketSweden.allowed_non_homegrown(11, "PL"), -1,
		"a non-Swedish sheet gained an allowance")
	assert_eq(MarketSweden.allowed_non_homegrown(20, "ASV", 10), 9,
		"the twenty-player ceiling moved")
	assert_eq(MarketSweden.allowed_for_home(2, "ASV"), 5,
		"the seven-player floor did not give way")
	assert_eq(MarketSweden.allowed_for_home(11, "ASV"), 9, "the home allowance passed the cap")
	assert_eq(MarketSweden.allowed_for_home(2, "PL"), -1,
		"a non-Swedish home allowance stayed open")
	assert_eq(MarketSweden.selection_cap("ASV", 11), 5, "the full selection cap moved")
	assert_eq(MarketSweden.selection_cap("ASV", 0), 7, "the thin selection cap moved")
	assert_eq(MarketSweden.selection_cap("PL", 0), -1,
		"a non-Swedish selection cap stayed open")
	var home_ids := MarketSweden.homegrown_ids(club)
	assert_true(not home_ids.is_empty(), "an Allsvenskan club holds no homegrown players")
	var away_ids := MarketSweden.non_homegrown_ids(club)
	for id in away_ids.keys():
		assert_false(home_ids.has(str(id)), "a non-homegrown id sits among homegrown ids")
	var player_row := PLDatabase.row(
		"SELECT id, nationality, homegrown_club_id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;",
		[club])
	var player_id := str(player_row.get("id", ""))
	assert_true(player_id != "", "an Allsvenskan club holds no players")
	var by_db := MarketSweden.is_homegrown({"id": player_id}, club)
	assert_eq(by_db, MarketSweden.is_homegrown(player_row, club),
		"the player lookup disagreed with the association rule")
	assert_false(MarketSweden.is_homegrown({"id": "SWE-NOPE"}, club),
		"a missing player read homegrown")
	var raw_sheet := {"club_id": club, "competition_id": "ASV",
		"named": ["Sweden", "Sweden", "Sweden", "Sweden", "Sweden",
			"Brazil", "Brazil", "Brazil", "Brazil", "Brazil", "Brazil"]}
	assert_eq(MarketSweden.squad_breaches(raw_sheet).size(), 1,
		"a raw-name squad passed the SvFF rule")
	assert_eq(MarketSweden.breaches({MarketSweden.CTX_KEY: [raw_sheet, "skip"]}).size(), 1,
		"the oracle context did not check the named squad")
	assert_eq(MarketSweden.breaches({MarketSweden.CTX_KEY: "skip"}).size(), 0,
		"a malformed oracle context added a breach")
	assert_false(MarketSweden.is_homegrown({"nationality": "Norway"}, other),
		"a foreign national read homegrown")



func _sheet(club_id: String, competition_id: String, home: int, foreign: int,
		home_fit: int = -1) -> Dictionary:
	var named: Array = []
	for i in range(home):
		named.append({"id": "h%d" % i, "homegrown": true, "position": "CM"})
	for i in range(foreign):
		named.append({"id": "f%d" % i, "homegrown": false, "position": "ST"})
	var out := {"club_id": club_id, "competition_id": competition_id, "named": named,
		"home_fit": home_fit if home_fit >= 0 else home}
	return out


func test_the_svff_homegrown_rule_is_read_from_the_data() -> void:
	_open()
	var club := str(_clubs("ASV", 1)[0]["id"])
	var other := str(_clubs("SUP", 1)[0]["id"])
	assert_eq(MarketSweden.rule_breaches(), [], "the SvFF law drifted from the data")
	assert_in(MarketSweden.ID, TestSwedenSquadProbe.listing_ids(),
		"C-ELIG-23 is not in the listing oracle")
	assert_eq(MarketSweden.min_pct("ASV"), 50, "Allsvenskan lost the 50% rule")
	assert_eq(MarketSweden.min_pct("SUP"), 50, "Superettan lost the 50% rule")
	assert_eq(MarketSweden.min_pct("SVC"), 50, "the Svenska Cupen lost the 50% rule")
	assert_eq(MarketSweden.min_pct("PL"), -1, "the rule leaked into England")
	assert_eq(MarketSweden.non_homegrown_cap("ASV"), 9, "Allsvenskan lost the nine cap")
	assert_eq(MarketSweden.min_homegrown(11, "ASV"), 6, "an odd squad does not need a strict majority")
	assert_eq(MarketSweden.min_homegrown(20, "ASV"), 10, "a twenty-player squad does not need half")
	assert_eq(MarketSweden.allowed_non_homegrown(11, "ASV", 11), 5,
		"a full Allsvenskan XI may not name five non-homegrown players")
	assert_eq(MarketSweden.allowed_non_homegrown(11, "ASV", 0), 7,
		"the seven-player floor does not give way")
	assert_eq(MarketSweden.allowed_non_homegrown(11, "ASV", 2), 5,
		"the floor gave way before it was needed")
	assert_true(MarketSweden.applies("ASV", club), "an Allsvenskan club does not read the rule")
	assert_true(MarketSweden.applies("SUP", other), "a Superettan club does not read the rule")
	assert_true(MarketSweden.applies("SVC", club), "an Allsvenskan club lost the cup rule")
	assert_false(MarketSweden.applies("ASV", "SWE-STK1"), "a cup stub reads the rule")
	assert_false(MarketSweden.applies("PL", club), "an English fixture reads the SvFF rule")
	assert_true(MarketSweden.is_homegrown({"nationality": "Sweden"}, club),
		"a Swedish national is not homegrown")
	assert_true(MarketSweden.is_homegrown({"nationality": "Brazil",
		"homegrown_club_id": other}, club), "a player trained at another Swedish club is not homegrown")
	assert_false(MarketSweden.is_homegrown({"nationality": "Brazil"}, club),
		"an untrained foreigner reads homegrown")
	assert_eq(MarketSweden.squad_breaches(_sheet(club, "ASV", 6, 5)), [],
		"five non-homegrown in an XI broke Allsvenskan")
	assert_eq(MarketSweden.squad_breaches(_sheet(club, "ASV", 5, 6)).size(), 1,
		"six non-homegrown in an XI passed Allsvenskan")
	assert_eq(MarketSweden.squad_breaches(_sheet(club, "ASV", 10, 10)).size(), 1,
		"ten non-homegrown in a twenty-player squad passed Allsvenskan")
	assert_eq(MarketSweden.squad_breaches(_sheet(club, "ASV", 11, 9, 11)), [],
		"nine non-homegrown in a twenty-player squad broke Allsvenskan")
	var fake_sheet := _sheet(club, "ASV", 0, 7, 0)
	assert_eq(MarketSweden.squad_breaches(fake_sheet), [],
		"the seven-player floor did not let a seven-man sheet stand")
	assert_eq(MarketSweden.squad_breaches(_sheet("SWE-STK1", "SVC", 0, 11, 0)), [],
		"a Svenska Cupen stub sheet was capped")


func _pool(rng: RandomNumberGenerator, club_id: String) -> Array:
	var out: Array = []
	var home := rng.randi_range(0, 16)
	for i in range(20):
		out.append({"id": "p%d" % i, "ovr": rng.randi_range(48, 90),
			"position": "CM", "homegrown": i < home})
	return out


func test_seeded_matchday_sheets_never_pass_the_svff_rule() -> void:
	_open()
	var club := str(_clubs("ASV", 1)[0]["id"])
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for trial in range(200):
		var pool := _pool(rng, club)
		var home_total := 0
		for raw in pool:
			if bool((raw as Dictionary).get("homegrown", false)):
				home_total += 1
		var kept := TestSwedenSquadProbe.lineup_limited(pool, "ASV",
			MarketSweden.ASSOCIATION, club)
		for raw in pool:
			var player: Dictionary = raw
			if bool(player.get("homegrown", false)):
				assert_true(kept.has(player),
					"trial %d dropped a homegrown player" % trial)
		var sheet := {"club_id": club, "competition_id": "ASV", "named": kept,
			"home_fit": home_total}
		assert_eq(MarketSweden.squad_breaches(sheet), [],
			"trial %d named past the SvFF rule" % trial)
		var foreign := pool.filter(func(row: Dictionary) -> bool:
			return not bool(row.get("homegrown", false)))
		foreign.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["ovr"]) != int(b["ovr"]):
				return int(a["ovr"]) > int(b["ovr"])
			return str(a["id"]) < str(b["id"]))
		var ceiling := MarketSweden.selection_cap("ASV", home_total)
		for row in foreign.slice(0, ceiling):
			assert_true(kept.has(row), "trial %d barred a top-rated non-homegrown" % trial)


func test_the_matchday_bench_keeps_the_svff_rule() -> void:
	_open()
	var club := str(_clubs("ASV", 1)[0]["id"])
	var other := str(_clubs("ASV", 2)[1]["id"])
	var rules := TestSwedenSquadProbe.bench_rules_for("ASV", "", 1, true, {},
		{"id": "swe-bench", "home_club_id": club, "away_club_id": other})
	assert_true((rules.get("sweden_matchday", {}) as Dictionary).has(club),
		"the bench rules lost the Svff matchday map")
	var team := TestSwedenSquadProbe.team_of(club)
	var non_hg := MarketSweden.non_homegrown_ids(club)
	var home_fit := 0
	for row in (team.get("starters", []) as Array) + (team.get("bench", []) as Array):
		if row is Dictionary and not non_hg.has(str((row as Dictionary).get("id", ""))):
			home_fit += 1
	var named: Array = TestSwedenSquadProbe.named_bench(club, team, rules).get("named", [])
	var sheet: Array = (team.get("starters", []) as Array).duplicate()
	sheet.append_array(named)
	var non := 0
	for row in sheet:
		if non_hg.has(str((row as Dictionary).get("id", ""))):
			non += 1
	assert_lte(non, MarketSweden.allowed_non_homegrown(sheet.size(), "ASV", home_fit),
		"the picked matchday squad named too many non-homegrown players")
	assert_gte(sheet.size() - non, MarketSweden.min_homegrown(sheet.size(), "ASV"),
		"the picked matchday squad named too few homegrown players")
	var synthetic := {"starters": [], "bench": []}
	var non_map := {}
	for i in range(11):
		var sid := "s%d" % i
		synthetic["starters"].append({"id": sid, "ovr": 70})
		if i < 5:
			non_map[sid] = true
	for i in range(9):
		var bid := "b%d" % i
		(synthetic["bench"] as Array).append({"id": bid, "ovr": 60 + i})
		non_map[bid] = true
	var bench_rules := {"named": 9, "competition_id": "ASV", "bench_blocked": {},
		"sweden_matchday": {club: {"non_homegrown": non_map, "min_pct": 50, "cap": 9}}}
	var kept: Array = TestSwedenSquadProbe.named_bench(club, synthetic, bench_rules).get("named", [])
	var named_non := 0
	for row in (synthetic["starters"] as Array) + kept:
		if non_map.has(str((row as Dictionary).get("id", ""))):
			named_non += 1
	var total := 11 + kept.size()
	assert_lte(named_non, MarketSweden.allowed_non_homegrown(total, "ASV", 6),
		"the bench named past the SvFF cap")
	assert_gte(total - named_non, MarketSweden.min_homegrown(total, "ASV"),
		"the bench named too few homegrown players")
	assert_eq(kept.size(), 1, "the bench dropped a legal non-homegrown substitute")
	var legal := {"starters": [], "bench": []}
	var legal_non := {}
	for i in range(11):
		var sid := "ls%d" % i
		(legal["starters"] as Array).append({"id": sid, "ovr": 70})
		if i >= 6:
			legal_non[sid] = true
	for i in range(9):
		var bid := "lb%d" % i
		(legal["bench"] as Array).append({"id": bid, "ovr": 60 + i})
		if i >= 5:
			legal_non[bid] = true
	var legal_rules := {"named": 9, "competition_id": "ASV", "bench_blocked": {},
		"sweden_matchday": {club: {"non_homegrown": legal_non, "min_pct": 50, "cap": 9}}}
	var legal_kept: Array = TestSwedenSquadProbe.named_bench(club, legal,
		legal_rules).get("named", [])
	assert_eq(legal_kept.size(), 9, "a legal Svff matchday sheet lost substitutes")
	for row in legal["bench"]:
		assert_true(legal_kept.has(row), "a legal Svff substitute was dropped from the bench")


func test_the_svff_lineup_and_bench_rules_report_breaches() -> void:
	_open()
	var club := str(_clubs("ASV", 1)[0]["id"])
	var home_sheet: Array = _sheet(club, "ASV", 6, 5)["named"]
	var heavy_sheet: Array = _sheet(club, "ASV", 5, 6)["named"]
	assert_eq(TestSwedenSquadProbe.sheet_breaches("ASV", MarketSweden.ASSOCIATION,
		home_sheet, home_sheet, {}, club), [], "a legal XI breached the SvFF rule")
	var blocked := {"h5": true}
	var extra_pool: Array = home_sheet.duplicate()
	extra_pool.append({"id": ""})
	assert_eq(TestSwedenSquadProbe.sheet_breaches("ASV", MarketSweden.ASSOCIATION,
		heavy_sheet, extra_pool, blocked, club).size(), 1,
		"a heavy XI passed the SvFF rule")
	assert_eq(TestSwedenSquadProbe.lineup_cap("ASV", MarketSweden.ASSOCIATION, club),
		MarketSweden.xi_cap("ASV"), "the SvFF lineup cap left the market rule")
	var home_ids := MarketSweden.homegrown_ids(club)
	var away_ids := MarketSweden.non_homegrown_ids(club)
	var real_pool: Array = []
	for id in home_ids.keys():
		real_pool.append({"id": str(id), "ovr": 55, "position": "CM"})
	for id in away_ids.keys():
		real_pool.append({"id": str(id), "ovr": 65, "position": "ST"})
	assert_true(not TestSwedenSquadProbe.lineup_limited(real_pool, "ASV",
		MarketSweden.ASSOCIATION, club).is_empty(),
		"an all-database Swedish pool emptied")
	var real_xi: Array = real_pool.slice(0, mini(11, real_pool.size()))
	TestSwedenSquadProbe.sheet_breaches("ASV", MarketSweden.ASSOCIATION,
		real_xi, real_pool, {}, club)
	var synthetic := {"starters": [{"id": "s0", "ovr": 70}], "bench": [{"id": "b0", "ovr": 60}]}
	var bad_rules := {"named": 9, "competition_id": "ASV", "bench_blocked": {},
		"sweden_matchday": {club: "bad"}}
	assert_eq(TestSwedenSquadProbe.named_bench(club, synthetic, bad_rules).get("named", []).size(),
		1, "a malformed Svff bench spec changed the bench")
	var filtered_rules := {"named": 9, "competition_id": "ASV",
		"bench_blocked": {club: ["b0"]},
		"sweden_matchday": {club: {"non_homegrown": {"s0": true, "b0": true},
			"min_pct": 50, "cap": 9}}}
	var two := {"starters": [{"id": "s0", "ovr": 70}, {"id": "s1", "ovr": 70}],
		"bench": [{"id": "b0", "ovr": 60}, {"id": "b1", "ovr": 60}]}
	assert_eq(TestSwedenSquadProbe.named_bench(club, two, filtered_rules).get("named", []).size(),
		1, "a blocked bench player stayed on the Svff bench")


func test_a_swedish_season_plays_clean() -> void:
	_open()
	var guard := 0
	while _played() < 16 and guard < 60:
		season.advance()
		guard += 1
	assert_true(_played() >= 16, "the Swedish leagues did not play")
	for breach in TestSwedenSquadProbe.lineup_breaches():
		assert_ne(str((breach as Dictionary).get("id", "")), "C-LINEUP-13",
			"a played Swedish XI passed its homegrown cap: %s" % str(breach))
	assert_false(_ids(MarketSweden.breaches()).has(MarketSweden.ID),
		"the clean Swedish world reports C-ELIG-23")


func _played() -> int:
	return int(PLDatabase.row("SELECT COUNT(*) AS n FROM league_fixture WHERE status = 'played' "
		+ "AND competition_id IN ('ASV', 'SUP');").get("n", 0))


func _finish_leagues(target) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE competition_id IN ('ASV', 'SUP') AND status <> 'played';"):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var hg := 3 if home < away else 1
		var ag := 1 if home < away else 3
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [hg, ag, str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	target.record.standings.recompute()


func test_the_sweden_playoff_is_read_from_its_rules() -> void:
	var fixture_season = TestSwedenMint.rollover_fixture("_swe_ladder", 2365,
		["ASV", "SUP"])
	assert_not_null(fixture_season, "the Sweden ladder season was not created")
	var rules: Dictionary = fixture_season.save.rules_for("SUP")
	assert_true(TestSwedenProbe.ladder_format(rules),
		"the Sweden play-off format is not recognised")
	assert_eq(TestSwedenProbe.ladder_id(), "sweden_playoff", "the play-off id moved")
	assert_eq(TestSwedenProbe.bracket_for(TestSwedenProbe.ladder_id()), "ladder",
		"the Sweden play-off is not routed to the shared ladder")
	assert_false(TestSwedenProbe.ladder_runs(fixture_season, "ASV",
		TestSwedenProbe.ladder_id()), "the ladder accepted Allsvenskan")
	assert_eq(TestSwedenProbe.ladder_breaches(["ASV", "SUP"]), [],
		"the shipped Swedish pyramid breached the ladder geometry")
	assert_eq(GeometrySwedenScopes.ladder_breaches(["ASV", "SUP"]), [],
		"the shipped Swedish play-off breached C-GEOM-31")
	PLDatabase.execute(
		"UPDATE league_rules SET matchdays = 29 WHERE competition_id = 'ASV';")
	assert_eq(GeometrySwedenScopes.ladder_breaches(["ASV", "SUP"]).size(), 1,
		"a drifted Allsvenskan did not breach C-GEOM-31")
	PLDatabase.execute(
		"UPDATE league_rules SET matchdays = 30 WHERE competition_id = 'ASV';")
	fixture_season.close()


func test_the_two_stage_ladder_feeds_a_two_leg_final_hosted_second_by_allsvenskan() -> void:
	var fixture_season = TestSwedenMint.rollover_fixture("_swe_ladder_play", 2365,
		["ASV", "SUP"])
	assert_not_null(fixture_season, "the Sweden ladder season was not created")
	_finish_leagues(fixture_season)
	var sup_table: Array = fixture_season.record.standings.table("SUP")
	var asv_table: Array = fixture_season.record.standings.table("ASV")
	var bracket: Dictionary = TestSwedenProbe.ladder_scoped(fixture_season,
		["ASV", "SUP"], "SUP", fixture_season.save.rules_for("SUP"))
	var rounds: Array = bracket.get("rounds", [])
	var names: Array = []
	for row in rounds:
		names.append(str((row as Dictionary)["name"]))
	assert_eq(names, ["PRELIMINARY ROUND", "FINAL"], "the Sweden play-off shape moved")
	var first: Dictionary = ((rounds[0] as Dictionary)["ties"] as Array)[0]
	var first_legs: Array = first.get("legs", [])
	assert_eq(first_legs.size(), 2, "the preliminary round is not two legs")
	assert_eq(str((first_legs[0] as Dictionary)["home"]),
		str((sup_table[3] as Dictionary)["club_id"]), "the 4th does not host leg one")
	assert_eq(str((first_legs[1] as Dictionary)["home"]),
		str((sup_table[2] as Dictionary)["club_id"]), "the 3rd does not host leg two")
	var final: Dictionary = ((rounds[1] as Dictionary)["ties"] as Array)[0]
	var legs: Array = final.get("legs", [])
	assert_eq(legs.size(), 2, "the final is not two legs")
	var fourteenth := str((asv_table[13] as Dictionary)["club_id"])
	assert_eq(str((legs[1] as Dictionary)["home"]), fourteenth,
		"Allsvenskan's 14th does not host the second leg")
	assert_ne(str((legs[0] as Dictionary)["home"]), fourteenth,
		"the Superettan side does not host the first leg")
	var winner := str(bracket.get("winner_club_id", ""))
	if winner == fourteenth:
		assert_eq(str(bracket.get("promoted_club_id", "")), "",
			"a surviving 14th still promoted a club")
		assert_eq(str(bracket.get("relegated_club_id", "")), "",
			"a surviving 14th still relegated a club")
	else:
		assert_eq(str(bracket.get("promoted_club_id", "")), winner,
			"the Superettan winner was not promoted")
		assert_eq(str(bracket.get("relegated_club_id", "")), fourteenth,
			"a beaten 14th was not relegated")
	fixture_season.close()


func test_the_sweden_ladder_is_skipped_when_superettan_is_inactive() -> void:
	var lone = TestSwedenMint.rollover_fixture("_swe_ladder_lone", 2366, ["ASV"])
	assert_not_null(lone, "the Allsvenskan-only season was not created")
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE competition_id = 'ASV' AND status <> 'played';"):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var hg := 3 if home < away else 1
		var ag := 1 if home < away else 3
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [hg, ag, str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	lone.record.standings.recompute()
	assert_eq(TestSwedenProbe.ladder_build(lone, "SUP", lone.save.rules_for("SUP")), {},
		"the ladder built without Superettan")
	assert_eq(TestSwedenProbe.playoffs_build(lone, "SUP"), {},
		"the play-off bracket built without Superettan")
	var outcomes := TestSwedenProbe.projection_outcomes(lone, "ASV",
		lone.save.rules_for("ASV"), lone.record.standings.table("ASV"))
	var last: Dictionary = outcomes[outcomes.size() - 1]
	assert_true(str(last.get("label", "")).contains("LINKED TIER INACTIVE"),
		"an Allsvenskan-only save does not read the linked tier inactive")
	lone.close()
	assert_eq(TestSwedenProbe.ladder_breaches(["ASV"]), [],
		"the Allsvenskan-only pyramid breached the ladder geometry")
	assert_eq(GeometrySwedenScopes.ladder_breaches(["ASV"]), [],
		"the Allsvenskan-only save breached C-GEOM-31")


func _cycle_season(name: String):
	var fixture = TestSeasonMint.restore(SAVE_DIR, name, "_swe_cycle.sqlite")
	assert_not_null(fixture, "the Swedish cycle season %s was not restored" % name)
	opened.append(fixture)
	return fixture


func _clubs_in(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


func _entry_of(entries: Dictionary, club_id: String) -> Dictionary:
	for cid in entries.keys():
		var rows: Dictionary = entries[cid]
		if rows.has(club_id):
			var row: Dictionary = rows[club_id]
			var out := row.duplicate()
			out["comp"] = str(cid)
			return out
	return {}


func test_each_competition_names_its_cycle() -> void:
	assert_eq(TestSwedenMint.hemisphere("ASV"), TestSwedenMint.hemisphere_sweden(),
		"Allsvenskan is not calendar-year")
	assert_eq(TestSwedenMint.hemisphere("SUP"), TestSwedenMint.hemisphere_sweden(),
		"Superettan is not calendar-year")
	assert_eq(TestSwedenMint.cup_cycle("SVC"), TestSwedenMint.hemisphere_europe(),
		"the Svenska Cupen must stay on the August-May cycle")
	assert_eq(TestSwedenMint.hemisphere("ELS"), TestSwedenMint.hemisphere_norway(),
		"Eliteserien left the Norwegian cycle")
	assert_eq(TestSwedenMint.hemisphere("PL"), TestSwedenMint.hemisphere_europe(),
		"the Premier League left Europe")
	var fixture = _cycle_season("swe_two_cycles")
	assert_true(TestSwedenMint.multi_cycle(fixture), "the save is not two-cycle")
	assert_eq(TestSwedenMint.cycles(fixture),
		[TestSwedenMint.hemisphere_europe(), TestSwedenMint.hemisphere_sweden()],
		"the cycle list is wrong")
	assert_eq(TestSwedenMint.competitions(fixture, TestSwedenMint.hemisphere_europe()),
		["PL"], "the European cycle lost the Premier League")
	assert_eq(TestSwedenMint.competitions(fixture, TestSwedenMint.hemisphere_sweden()),
		["ASV", "SUP"], "the calendar-year pair is wrong")
	var label := TestSwedenMint.label_of(fixture.save,
		TestSwedenMint.hemisphere_sweden())
	assert_eq(label.length(), 4, "the calendar-year label is not a year: %s" % label)
	assert_eq(label, str(fixture.save.rules_for("ASV").get("season_start", "")).left(4),
		"the calendar-year label does not read Allsvenskan's year")
	assert_eq(TestSwedenMint.finished_cycle(fixture), "",
		"a cycle finished before a ball was kicked")
	assert_false(TestSwedenMint.cycle_over(fixture), "the clock stopped on an open save")


func test_the_december_rollover_moves_sweden_and_keeps_europe() -> void:
	var fixture = _cycle_season("swe_roll")
	_finish_leagues(fixture)
	assert_eq(TestSwedenMint.finished_cycle(fixture), TestSwedenMint.hemisphere_sweden(),
		"the finished calendar-year pair did not end its cycle")
	assert_true(TestSwedenMint.cycle_over(fixture), "the clock does not stop on a finished cycle")
	var played_label := TestSwedenMint.label_of(fixture.save,
		TestSwedenMint.hemisphere_sweden())
	var last_kickoff := str(PLDatabase.row(
		"SELECT MAX(kickoff) AS d FROM league_fixture WHERE competition_id = 'ASV';").get("d", ""))
	var europe_open: int = fixture.record.fixtures.unplayed("PL")
	var clock := str(fixture.save.current_date())
	var asv_table: Array = fixture.record.standings.table("ASV")
	var sup_table: Array = fixture.record.standings.table("SUP")
	var champion := str((sup_table[0] as Dictionary)["club_id"])
	var last := str((asv_table[15] as Dictionary)["club_id"])
	var champion_asv := str((asv_table[0] as Dictionary)["club_id"])
	TestSeasonMint.snapshot(fixture, SAVE_DIR, "_swe_finished.sqlite")
	fixture.close()
	opened.erase(fixture)
	var first = TestSeasonMint.restore(SAVE_DIR, "swe_loaded_a", "_swe_finished.sqlite")
	assert_not_null(first, "the finished snapshot was not restored")
	opened.append(first)
	var one := TestSwedenMint.rollover(first)
	assert_true(bool(one.get("ok", false)), "the calendar-year rollover failed: %s" % one)
	var one_label := str(one.get("season_label", ""))
	var one_fixtures := int(one.get("fixtures", 0))
	var one_date := str(first.save.current_date())
	assert_eq(str(one.get("hemisphere", "")), TestSwedenMint.hemisphere_sweden(),
		"the wrong cycle rolled")
	assert_eq(one_label, str(int(played_label) + 1),
		"the calendar-year label did not move on one year")
	assert_eq(one_fixtures, 2, "the rollover did not rebuild both leagues")
	assert_eq(TestSwedenMint.index_of(first.save, TestSwedenMint.hemisphere_sweden()), 1,
		"the calendar-year index did not advance")
	assert_eq(TestSwedenMint.index_of(first.save, TestSwedenMint.hemisphere_europe()), 0,
		"Europe's index moved with the calendar-year pair")
	assert_eq(first.record.fixtures.unplayed("PL"), europe_open,
		"the December rollover touched the August-May season")
	assert_eq(first.record.fixtures.unplayed("ASV"), 240, "Allsvenskan did not reopen in full")
	var first_kickoff := str(PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE competition_id = 'ASV';").get("d", ""))
	assert_true(first_kickoff > last_kickoff,
		"next year's Allsvenskan does not start after this one")
	assert_true(str(first.save.current_date()) >= clock, "the clock moved backward")
	assert_eq(first.save.status(), "in_progress", "the save did not reopen after the cycle rolled")
	assert_eq(_clubs_in("ASV").size(), 16, "Allsvenskan is no longer sixteen clubs")
	assert_eq(_clubs_in("SUP").size(), 16, "Superettan is no longer sixteen clubs")
	assert_true(_clubs_in("ASV").has(champion), "Superettan's champion was not promoted")
	assert_true(_clubs_in("SUP").has(last), "Allsvenskan's bottom club was not relegated")
	assert_false(TestSwedenMint.europe_live(first.save, "ASV"),
		"next year's Allsvenskan still feeds this June's projection")
	var archived := TestSwedenMint.europe_archived("ASV")
	assert_eq(archived.size(), 16, "the finished Allsvenskan was not archived")
	assert_eq(str((archived[0] as Dictionary)["club_id"]), champion_asv,
		"the archive does not lead with the champion")
	var projected := TestSwedenMint.association_places(first, "SWE")
	var expected: Array = []
	for row in archived:
		expected.append(str((row as Dictionary)["club_id"]))
	assert_eq(projected, expected, "the projection and the rollover read different tables")
	var winner := str(_clubs_in("SUP")[0])
	var regen := TestSwedenMint.europe_entries(first, 0, {"SVC": winner})
	assert_true(bool(regen.get("ok", false)), "the June entry list was not rebuilt")
	assert_false((regen.get("carried", []) as Array).has("SWE"),
		"Sweden carried its entrants despite a finished Allsvenskan")
	var entries: Dictionary = regen.get("entries", {})
	var top := _entry_of(entries, champion_asv)
	assert_eq(str(top.get("source", "")), "ASV 1ST", "the Allsvenskan champion did not enter")
	assert_eq(str(top.get("comp", "")), "UCL", "the Allsvenskan champion is not in the Champions League")
	assert_eq(str(top.get("association", "")), "SWE", "the champion entered for another nation")
	var cup := _entry_of(entries, winner)
	assert_eq(str(cup.get("source", "")), "SVENSKA CUPEN WINNER", "the Svenska Cupen winner did not enter")
	assert_eq(str(cup.get("comp", "")), "UEL", "the Svenska Cupen slot is not in the Europa League")
	var second := _entry_of(entries,
		str((archived[1] as Dictionary)["club_id"]))
	assert_eq(str(second.get("source", "")), "ASV 2ND", "the Allsvenskan runner-up did not enter")
	assert_eq(str(second.get("comp", "")), "UECL", "the runner-up is not in the Conference League")
	var reloaded = TestSeasonMint.restore(SAVE_DIR, "swe_loaded_b", "_swe_finished.sqlite")
	assert_not_null(reloaded, "the finished snapshot was not restored twice")
	opened.append(reloaded)
	var two := TestSwedenMint.rollover(reloaded)
	assert_true(bool(two.get("ok", false)), "the reloaded rollover failed")
	assert_eq(str(two.get("season_label", "")), one_label,
		"the reloaded rollover moved the label differently")
	assert_eq(int(two.get("fixtures", 0)), one_fixtures,
		"the reloaded rollover rebuilt a different fixture count")
	assert_eq(str(reloaded.save.current_date()), one_date, "the reloaded clock drifted")
