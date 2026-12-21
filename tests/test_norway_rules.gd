extends GdToolsTest


const SEED := 1909
const DATE := "2026-08-20"

var SAVE_DIR := TestScratch.dir("saves_test_norway_rules")
var CACHE_DIR := TestScratch.dir("cache_test_norway_rules")
var opened: Array = []
var season = null


func before_all() -> void:
	MarketConstraints.assert_on_breach = false
	MarketWindows.reset()
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	MarketConstraints.assert_on_breach = true
	for item in opened:
		item.close()
	opened.clear()
	season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	MarketWindows.reset()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _open():
	season = MarketSandbox.open_cached("Norway Rules", SEED, ["ELS", "OBO"], true, [], false,
		true)
	assert_not_null(season, "the Norwegian pair save was not created")
	opened.append(season)
	return season


func _clubs(competition_id: String, count: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id, name FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id LIMIT ?;",
			[competition_id, count]):
		out.append({"id": str(row["id"]), "name": str(row["name"])})
	return out


func test_the_nm_cupen_puts_every_club_into_the_first_round() -> void:
	_open()
	var rows := LeagueCupPoolRows.for_country("Norway", 0, {}, {})
	assert_eq(rows.size(), 64, "the NM Cupen field is not sixty-four clubs")
	var sources := {}
	var clubs := {}
	for raw in rows:
		var row: Dictionary = raw
		assert_eq(str(row["comp"]), "NMC", "a Norwegian pool row left the NM Cupen")
		assert_eq(str(row["role"]), "R1", "a club skipped the first round")
		sources[str(row["source"])] = int(sources.get(str(row["source"]), 0)) + 1
		clubs[str(row["club"])] = true
	assert_eq(clubs.size(), 64, "a club entered the NM Cupen twice")
	assert_eq(int(sources.get("ELITESERIEN", 0)), 16, "not every Eliteserien club entered")
	assert_eq(int(sources.get("OBOS-LIGAEN", 0)), 16, "not every OBOS-ligaen club entered")
	assert_eq(int(sources.get("STUB SLOT", 0)), 32, "the stub slots do not fill the field")
	var rebuilt := LeagueCupPools.rebuild(season, 0, {}, {})
	assert_in("Norway", rebuilt.get("countries", []),
		"the pool rebuild skipped Norway without an archived table")
	assert_eq((rebuilt.get("entries", {}) as Dictionary).get("NMC", {}).size(), 64,
		"the rebuilt NM Cupen does not hold sixty-four entrants")


func _fixture(id: String, home: String, away: String, hg: int, ag: int) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "home_club_id, away_club_id, home_goals, away_goals, status, stage, result_kind) "
		+ "VALUES (?, 'ELS', 1, '2026-05-01', ?, ?, ?, ?, 'played', '', '');",
		[id, home, away, hg, ag])


func _ids(rows: Array) -> Array:
	var out: Array = []
	for raw in rows:
		out.append(str((raw as Dictionary).get("club_id", "")))
	return out


func test_nff_order_reads_goal_difference_and_goals_before_head_to_head() -> void:
	_open()
	var pair := _clubs("ELS", 2)
	var a := str(pair[0]["id"])
	var b := str(pair[1]["id"])
	var rules := {"h2h_tiebreak": true, "gd_gf_before_h2h": true}
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'ELS';")
	_fixture("nor-h2h-1", a, b, 1, 0)
	_fixture("nor-h2h-2", b, a, 0, 0)
	var by_gd: Array = [
		{"club_id": b, "club_name": str(pair[1]["name"]), "points": 12, "gf": 5, "ga": 5},
		{"club_id": a, "club_name": str(pair[0]["name"]), "points": 12, "gf": 4, "ga": 6},
	]
	assert_eq(_ids(TffHeadToHead.sort_table("ELS", by_gd.duplicate(), rules)), [b, a],
		"head-to-head jumped ahead of overall goal difference")
	assert_eq(_ids(TffHeadToHead.sort_table("ELS", by_gd.duplicate(), {"h2h_tiebreak": true})),
		[a, b], "the plain head-to-head order changed")
	var level: Array = [
		{"club_id": b, "club_name": str(pair[1]["name"]), "points": 12, "gf": 5, "ga": 5},
		{"club_id": a, "club_name": str(pair[0]["name"]), "points": 12, "gf": 5, "ga": 5},
	]
	assert_eq(_ids(TffHeadToHead.sort_table("ELS", level.duplicate(), rules)), [a, b],
		"head-to-head did not settle a tie on points, goal difference and goals")
	PLDatabase.execute("DELETE FROM league_fixture WHERE id = 'nor-h2h-2';")
	var names: Array = [str(pair[0]["name"]), str(pair[1]["name"])]
	names.sort()
	var first := a if names[0] == str(pair[0]["name"]) else b
	assert_eq(str(_ids(TffHeadToHead.sort_table("ELS", level.duplicate(), rules))[0]), first,
		"an unfinished head-to-head did not fall back to the club name")
	assert_eq(CompetitionProjectionRules.tiebreakers("ELS", {}),
		CompetitionProjectionRules.TIEBREAKERS_NORWAY, "the projection lost the NFF order")
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'ELS';")


func _make_list(club_id: String, locals: int, non_locals: int) -> void:
	PLDatabase.execute(
		"DELETE FROM player_registration WHERE club_id = ? AND competition_id = 'ELS';", [club_id])
	var total := locals + non_locals
	var ids: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id <> '' AND id NOT IN "
			+ "(SELECT player_id FROM player_registration WHERE competition_id = 'ELS') "
			+ "ORDER BY id LIMIT ?;", [total]):
		ids.append(str(row["id"]))
	assert_eq(ids.size(), total, "the seed ran out of players for the Norwegian list")
	var rows: Array = []
	for i in range(total):
		var pid := str(ids[i])
		var local := i < locals
		PLDatabase.execute(
			"UPDATE player SET nationality = ?, age = 25, date_of_birth = '2001-01-01', "
			+ "pos = ?, homegrown_club_id = ? WHERE id = ?;",
			["Norway" if local else "Brazil", "GK" if i < 2 else "CB",
				club_id if local else "", pid])
		rows.append([pid, "ELS", club_id, "permanent", "registered", "", "", 0, 0,
			club_id if local else "", "NOR", "ok", ""])
	PLDatabase.insert_many("player_registration",
		["player_id", "competition_id", "club_id", "kind", "state", "reason", "deal_id",
		"season_index", "u21_exempt", "homegrown_club_id", "association", "permit_state",
		"permit_reason"], rows, "REPLACE")


func test_a_norwegian_trained_player_counts_as_local() -> void:
	_open()
	var clubs := _clubs("ELS", 1)
	var club := str(clubs[0]["id"])
	var other := str(_clubs("OBO", 1)[0]["id"])
	assert_true(MarketNorway.is_local({"nationality": "Norway"}, club, "NOR"),
		"a Norwegian national is not local")
	assert_true(MarketNorway.is_local({"nationality": "Brazil", "homegrown_club_id": other},
		club, "NOR"), "a player trained at another Norwegian club is not local")
	assert_false(MarketNorway.is_local({"nationality": "Brazil"}, club, "NOR"),
		"an untrained foreigner reads local")
	assert_eq(MarketNorway.non_local_cap("ELS"), 9, "the Eliteserien cap is not nine")
	assert_eq(MarketNorway.non_local_cap("PL"), -1, "the cap leaked into England")
	assert_false(MarketEligibility.homegrown_applies("NOR"),
		"the generic homegrown floor still applies in Norway")


func test_the_tenth_non_local_player_breaches_the_nff_cap() -> void:
	_open()
	var club := str(_clubs("ELS", 1)[0]["id"])
	_make_list(club, 14, 10)
	var counts := MarketRegistration.tally(club, "ELS")
	assert_eq(str(counts["association_code"]), "NOR", "the club does not read as Norwegian")
	assert_eq(int(counts["non_local"]), 10, "the probe list is not over the cap")
	assert_in("non_local_cap", MarketEligibility.breaches("ELS", "NOR", counts),
		"ten non-local players did not breach the cap")
	assert_eq(MarketRegistration.state_of(club, "ELS"), MarketRegistration.PROVISIONAL,
		"an over-cap list did not read provisional")
	var at_cap := counts.duplicate()
	at_cap["non_local"] = 9
	at_cap["slots"] = 23
	assert_in("non_local_cap", MarketEligibility.admits("ELS", "NOR", at_cap,
		{"club_id": club, "nationality": "Brazil", "age": 27}),
		"a tenth non-local signing was admitted")
	assert_false(MarketEligibility.admits("ELS", "NOR", at_cap,
		{"club_id": club, "nationality": "Norway", "age": 27}).has("non_local_cap"),
		"a Norwegian signing tripped the non-local cap")


func test_repair_sheds_only_the_non_local_excess() -> void:
	_open()
	var club := str(_clubs("ELS", 1)[0]["id"])
	_make_list(club, 14, 11)
	var repaired := MarketRepair.repair(club, "ELS", DATE)
	assert_true(bool(repaired.get("ok", false)), "the over-cap list could not be repaired")
	assert_eq(int(repaired.get("shed", 0)), 2, "repair did not shed the two excess players")
	var after := MarketRegistration.tally(club, "ELS")
	assert_eq(int(after["non_local"]), 9, "the non-local cap did not settle")
	assert_eq(int(after["keepers"]), 2, "repair broke the two-keeper floor")
	assert_eq(MarketRegistration.state_of(club, "ELS"), MarketRegistration.REGISTERED,
		"the repaired list did not read registered")
	var local_unlisted := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player_registration r JOIN player p ON p.id = r.player_id "
		+ "WHERE r.club_id = ? AND r.competition_id = 'ELS' AND r.state = 'unlisted' "
		+ "AND p.nationality = 'Norway';", [club]).get("n", 0))
	assert_eq(local_unlisted, 0, "repair left a Norwegian player unlisted")
	assert_in("C-ELIG-18", ConstraintListing.ids(), "the NFF predicate is not in the oracle")
	var held: Array = []
	for breach in ConstraintListing._national_quotas():
		var row: Dictionary = breach
		if str(row["id"]) == "C-ELIG-18" and str(row["detail"]).begins_with(club):
			held.append(row)
	assert_eq(held.size(), 0, "the repaired club still breaches C-ELIG-18")
