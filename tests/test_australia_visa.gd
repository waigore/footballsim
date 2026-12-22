extends GdToolsTest


const SEED := 2606
const DATE := "2026-08-20"

var SAVE_DIR := TestScratch.dir("saves_test_australia_visa")
var CACHE_DIR := TestScratch.dir("cache_test_australia_visa")
var opened: Array = []


func before_all() -> void:
	MarketConstraints.assert_on_breach = false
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
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _open() -> void:
	var season = MarketSandbox.open_cached("Australia Visa", SEED, ["ALM"], true, [], false, true)
	assert_not_null(season, "the A-League save was not created")
	opened.append(season)


func _club(country: String) -> String:
	return str(PLDatabase.row("SELECT id FROM club WHERE competition_id = 'ALM' AND stub = 0 "
		+ "AND country = ? ORDER BY id;", [country]).get("id", ""))


func _make_list(club_id: String, locals: int, visas: int, young_visas: int) -> void:
	PLDatabase.execute(
		"DELETE FROM player_registration WHERE club_id = ? AND competition_id = 'ALM';", [club_id])
	var total := locals + visas
	var ids: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id <> '' AND id NOT IN "
			+ "(SELECT player_id FROM player_registration WHERE competition_id = 'ALM') "
			+ "ORDER BY id LIMIT ?;", [total]):
		ids.append(str(row["id"]))
	assert_eq(ids.size(), total, "the seed ran out of players for the A-League list")
	var rows: Array = []
	for i in range(total):
		var pid := str(ids[i])
		var visa := i >= locals
		var young := visa and i >= total - young_visas
		PLDatabase.execute(
			"UPDATE player SET nationality = ?, age = ?, date_of_birth = ?, pos = ?, "
			+ "homegrown_club_id = '', ovr = ? WHERE id = ?;",
			["Brazil" if visa else "Australia", 18 if young else 25,
				"2008-01-01" if young else "2001-01-01", "GK" if i < 2 else "CB", 60 + i, pid])
		rows.append([pid, "ALM", club_id, "permanent", "registered", "", "", 0, 0, "", "AUS",
			"ok", ""])
	PLDatabase.insert_many("player_registration",
		["player_id", "competition_id", "club_id", "kind", "state", "reason", "deal_id",
		"season_index", "u21_exempt", "homegrown_club_id", "association", "permit_state",
		"permit_reason"], rows, "REPLACE")


func _visa_unlisted(club_id: String, young: bool) -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player_registration r JOIN player p ON p.id = r.player_id "
		+ "WHERE r.club_id = ? AND r.competition_id = 'ALM' AND r.state = 'unlisted' "
		+ "AND p.nationality = 'Brazil' AND p.age " + ("< 20;" if young else ">= 20;"),
		[club_id]).get("n", 0))


func test_the_local_rule_follows_the_club_country() -> void:
	_open()
	var aus := MarketAustralia.locals_of(_club("AUS"))
	var nzl := MarketAustralia.locals_of(_club("NZL"))
	assert_false(MarketAustralia.is_visa("Australia", aus), "an Australian is a visa player")
	assert_true(MarketAustralia.is_visa("New Zealand", aus),
		"a New Zealander is local at an Australian club")
	assert_false(MarketAustralia.is_visa("New Zealand", nzl),
		"a New Zealander is a visa player at a New Zealand club")
	assert_false(MarketAustralia.is_visa("Australia", nzl),
		"an Australian is a visa player at a New Zealand club")
	assert_true(MarketAustralia.is_visa("Brazil", nzl), "a Brazilian is local in New Zealand")
	assert_true(MarketAustralia.is_u20({"age": 19}), "a nineteen-year-old is not under 20")
	assert_false(MarketAustralia.is_u20({"age": 20}), "a twenty-year-old reads under 20")
	assert_eq([MarketAustralia.visa_cap("ALM"), MarketAustralia.visa_u20_cap("ALM"),
		MarketAustralia.roster_min("ALM")], [5, 2, 18], "the A-League caps are not 5, 2 and 18")
	assert_false(MarketAustralia.applies("PL"), "the visa rules leaked into England")
	assert_false(MarketEligibility.homegrown_applies("AUS"),
		"the European homegrown floor applies in Australia")


func test_a_sixth_visa_or_third_young_visa_player_breaches_the_list() -> void:
	_open()
	var club := _club("AUS")
	_make_list(club, 15, 6, 3)
	var counts := MarketRegistration.tally(club, "ALM")
	assert_eq([int(counts["visa"]), int(counts["visa_u20"]), int(counts["slots"])], [6, 3, 21],
		"the tally does not count every visa player and every under-21 in the roster")
	var reasons := MarketEligibility.breaches("ALM", "AUS", counts)
	assert_in(MarketAustralia.VISA, reasons, "six visa players did not breach the cap")
	assert_in(MarketAustralia.VISA_U20, reasons, "three young visa players did not breach")
	assert_eq(MarketRegistration.state_of(club, "ALM"), MarketRegistration.PROVISIONAL,
		"an over-cap A-League list did not read provisional")
	_make_list(club, 18, 5, 2)
	var full := MarketRegistration.tally(club, "ALM")
	assert_eq(MarketEligibility.admits("ALM", "AUS", full,
		{"club_id": club, "nationality": "Brazil", "age": 25}),
		["list_full", MarketAustralia.VISA], "a sixth visa signing on a full list was admitted")
	assert_in("list_full", MarketEligibility.admits("ALM", "AUS", full,
		{"club_id": club, "nationality": "Australia", "age": 18, "exempt": true}),
		"an under-21 took a twenty-fourth roster place")


func test_repair_sheds_the_young_visa_excess_first_and_keeps_eighteen() -> void:
	_open()
	var club := _club("NZL")
	_make_list(club, 13, 7, 3)
	var repaired := MarketRepair.repair(club, "ALM", DATE)
	assert_true(bool(repaired.get("ok", false)), "the over-cap list could not be repaired")
	assert_eq(int(repaired.get("shed", 0)), 2, "repair did not shed exactly two visa players")
	assert_eq(_visa_unlisted(club, true), 1, "repair did not shed one young visa player first")
	assert_eq(_visa_unlisted(club, false), 1, "repair did not shed one senior visa player")
	var after := MarketRegistration.tally(club, "ALM")
	assert_eq([int(after["visa"]), int(after["visa_u20"]), int(after["keepers"])], [5, 2, 2],
		"the repaired list is not five visa, two young visa and two keepers")
	assert_eq(MarketRegistration.state_of(club, "ALM"), MarketRegistration.REGISTERED,
		"the repaired list did not read registered")
	for breach in ConstraintListing._national_quotas():
		assert_ne(str((breach as Dictionary)["id"]), "C-ELIG-19",
			"an A-League list breaches C-ELIG-19: %s" % str((breach as Dictionary)["detail"]))


func test_comply_repairs_an_over_cap_a_league_list() -> void:
	_open()
	var club := _club("NZL")
	_make_list(club, 13, 7, 3)
	assert_true(MarketAustralia.comply(["PL", "ALM"], DATE) >= 2,
		"the A-League sweep did not shed the over-cap visa players")
	assert_eq(MarketRegistration.state_of(club, "ALM"), MarketRegistration.REGISTERED,
		"the swept list did not read registered")


func test_a_list_under_eighteen_reads_short() -> void:
	_open()
	var club := _club("AUS")
	_make_list(club, 15, 2, 0)
	assert_in(MarketAustralia.ROSTER_MIN, MarketEligibility.breaches("ALM", "AUS",
		MarketRegistration.tally(club, "ALM")), "a seventeen-man list met the roster floor")
	assert_eq(MarketRegistration.state_of(club, "ALM"), MarketRegistration.SHORT,
		"a seventeen-man list did not read short")
	assert_in("C-ELIG-19", ConstraintListing.ids(), "the visa predicate is not in the oracle")
