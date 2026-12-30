extends GdToolsTest


const SEED := 2606
const DATE := "2026-08-20"
const FUZZ_ITERATIONS := 12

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


func _make_list(club_id: String, locals: int, visas: int, young_visas: int) -> Array:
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
	for pid in ids:
		_wage(str(pid), 1000)
	return ids


func _wage(player_id: String, weekly: int) -> void:
	PLDatabase.execute("UPDATE player_contract SET wage = ? WHERE player_id = ? AND status = 'active';",
		[weekly, player_id])
	if MarketContracts.active_of_player(player_id).is_empty():
		PLDatabase.execute(
			"INSERT INTO player_contract (player_id, club_id, season_index, start_date, end_date, "
			+ "wage, signing_bonus, agent_fee, release_clause, option_years, status, deal_id, "
			+ "declined) VALUES (?, '', 0, '2026-07-01', '2028-06-30', ?, 0, 0, 0, 0, 'active', "
			+ "'', 0);", [player_id, weekly])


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


func test_the_salary_cap_nets_one_marquee_and_honours_a_god_pin() -> void:
	_open()
	var club := _club("AUS")
	var ids := _make_list(club, 18, 2, 0)
	var star := str(ids[5])
	var second := str(ids[6])
	_wage(star, 20000)
	assert_eq([MarketSalaryCap.cap("ALM"), MarketSalaryCap.marquees("ALM")], [1500000, 1],
		"the A-League cap is not £1.5m with one marquee")
	assert_eq(MarketSalaryCap.marquee_of(club, "ALM"), star, "the top earner is not the marquee")
	assert_eq(MarketSalaryCap.headroom(club, "ALM"), 1500000 - 19 * 52000,
		"the cap counts the marquee or misses a registered wage")
	assert_eq(MarketRegistration.state_of(club, "ALM"), MarketRegistration.REGISTERED,
		"a list under the cap did not read registered")
	_wage(second, 15000)
	assert_in(MarketSalaryCap.SALARY, MarketEligibility.breaches("ALM", "AUS",
		MarketRegistration.tally(club, "ALM")), "a list over the cap did not breach")
	assert_eq(MarketRegistration.state_of(club, "ALM"), MarketRegistration.PROVISIONAL,
		"an over-cap list did not read provisional")
	assert_true(MarketSalaryCap.pin(club, second), "the god could not pin the marquee")
	assert_eq(MarketSalaryCap.marquee_of(club, "ALM"), second, "the pinned marquee did not hold")
	assert_eq(MarketSalaryCap.headroom(club, "ALM"), 1500000 - 18 * 52000 - 1040000,
		"the pinned marquee did not leave the top earner inside the cap")
	assert_false(MarketSalaryCap.pin(club, "nobody"), "an unregistered player took the marquee")
	assert_true(MarketSalaryCap.pin(club, ""), "the pin did not clear")
	assert_eq(MarketSalaryCap.marquee_of(club, "ALM"), star, "the marquee did not revert to auto")
	assert_false(MarketSalaryCap.applies("PL"), "the salary cap leaked into England")
	assert_eq(MarketSalaryCap.headroom(club, "PL"), 0, "England reads cap headroom")


func test_an_over_cap_signing_is_refused_registration_not_the_deal() -> void:
	_open()
	var club := _club("AUS")
	var ids := _make_list(club, 17, 0, 0)
	_wage(str(ids[5]), 20000)
	var outsider := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id <> ? AND id NOT IN (SELECT player_id FROM "
		+ "player_registration WHERE competition_id = 'ALM') ORDER BY id LIMIT 1;",
		[club]).get("id", ""))
	PLDatabase.execute("UPDATE player SET nationality = 'Australia', age = 26 WHERE id = ?;",
		[outsider])
	_wage(outsider, 18000)
	var verdict := MarketRegistrationGate.admit(outsider, club, "ALM")
	assert_eq(str(verdict.get("code", "")), MarketSalaryCap.SALARY,
		"an over-cap signing was not held at the salary cap")
	_wage(outsider, 1000)
	assert_true(bool(MarketRegistrationGate.admit(outsider, club, "ALM").get("ok", false)),
		"a cheap local could not register under the cap")


func test_repair_sheds_the_highest_non_marquee_wage_after_the_visa_cures() -> void:
	_open()
	var club := _club("NZL")
	var ids := _make_list(club, 18, 2, 0)
	_wage(str(ids[5]), 20000)
	_wage(str(ids[6]), 15000)
	_wage(str(ids[7]), 12000)
	var repaired := MarketRepair.repair(club, "ALM", DATE)
	assert_true(bool(repaired.get("ok", false)), "the over-cap list could not be repaired")
	assert_eq(int(repaired.get("shed", 0)), 2, "repair did not shed exactly two earners")
	var unlisted: Array = []
	for row in PLDatabase.rows("SELECT player_id FROM player_registration WHERE club_id = ? "
			+ "AND competition_id = 'ALM' AND state = 'unlisted' ORDER BY player_id;", [club]):
		unlisted.append(str(row["player_id"]))
	var expected := [str(ids[6]), str(ids[7])]
	expected.sort()
	assert_eq(unlisted, expected, "repair did not shed the two top non-marquee earners")
	assert_eq(MarketRegistration.state_of(club, "ALM"), MarketRegistration.REGISTERED,
		"the repaired list did not read registered")
	assert_eq(MarketAustralia.priority({"nationality": "Brazil", "age": 18},
		[MarketAustralia.VISA_U20, MarketAustralia.VISA, MarketSalaryCap.SALARY], ["AUS"]), 3,
		"a young visa player is not shed before the salary cure")
	for breach in ConstraintListing._national_quotas():
		assert_ne(str((breach as Dictionary)["id"]), "C-ELIG-20",
			"an A-League list breaches C-ELIG-20: %s" % str((breach as Dictionary)["detail"]))


func test_a_persistent_cap_breach_books_six_points_at_settle() -> void:
	_open()
	var season: LeagueSeason = opened[opened.size() - 1]
	var club := _club("AUS")
	var ids := _make_list(club, 18, 2, 0)
	_wage(str(ids[5]), 20000)
	_wage(str(ids[6]), 15000)
	assert_true(MarketSalaryCap.persists(club, "ALM"), "the over-cap list did not persist")
	var booked := MarketFFPSanctions.settle(season.save, DATE)
	assert_gt(int(booked.get("booked", 0)), 0, "the settle booked no salary-cap penalty")
	var pending := MarketFFPSanctions.pending(club, "ALM", season.save.season_index() + 1)
	assert_eq([int(pending.get("points", 0)), str(pending.get("reason", ""))],
		[6, MarketSalaryCap.SALARY], "the breach did not book a six-point salary_cap row")
	for breach in ConstraintFfp._rows():
		assert_false(str((breach as Dictionary)["detail"]).begins_with(club),
			"the salary-cap row breaks an FFP predicate: %s" % str((breach as Dictionary)["detail"]))


func test_seeded_clubs_open_under_the_cap_and_the_ai_respects_it() -> void:
	_open()
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'ALM' AND stub = 0;"):
		assert_true(MarketSalaryCap.headroom(str(row["id"]), "ALM") >= 0,
			"%s opens over the salary cap" % str(row["id"]))
	var fitted := MarketSalaryCap.fit("ALM", {"a": 40000, "b": 30000, "c": 20000})
	assert_eq(int(fitted["a"]), 40000, "the bootstrap marquee wage was scaled")
	assert_true((int(fitted["b"]) + int(fitted["c"])) * 52 <= 1500000,
		"the bootstrap left the non-marquee wages over the cap")
	assert_eq(MarketSalaryCap.fit("PL", {"a": 40000}), {"a": 40000}, "England wages were capped")
	var club := _club("AUS")
	var ids := _make_list(club, 16, 5, 0)
	var room := MarketAustralia.room_of(club)
	assert_false(MarketAustralia.admissible(room, "x1", {"nationality": "Brazil", "age": 25,
		"ovr": 90}, 1000), "the AI chased a sixth visa player")
	assert_true(MarketAustralia.admissible(room, "x2", {"nationality": "Australia", "age": 25,
		"ovr": 50}, 1000), "the AI skipped a cheap local")
	assert_false(MarketAustralia.admissible(room, "x3", {"nationality": "Australia", "age": 25,
		"ovr": 50}, 40000), "the AI paid marquee money for a squad player")
	assert_true(MarketAustralia.admissible(room, "x4", {"nationality": "Australia", "age": 25,
		"ovr": 99}, 40000), "the AI passed on a marquee-grade upgrade")
	assert_eq(MarketAustralia.room_of(str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id;").get("id", ""))), {},
		"an English club reads Australian room")
	assert_eq(ids.size(), 21, "the list was not built")


func test_seeded_lists_repair_inside_the_visa_and_salary_caps() -> void:
	_open()
	var rng := RandomNumberGenerator.new()
	for iteration in range(FUZZ_ITERATIONS):
		rng.seed = SEED + iteration
		var note := "seed %d" % (SEED + iteration)
		var club := _club("NZL" if iteration % 2 == 1 else "AUS")
		var locals := rng.randi_range(16, 18)
		var visas := rng.randi_range(2, 23 - locals)
		var ids := _make_list(club, locals, visas, rng.randi_range(0, mini(visas, 4)))
		for i in rng.randi_range(0, 3):
			_wage(str(ids[rng.randi_range(2, ids.size() - 1)]), rng.randi_range(8, 20) * 1000)
		assert_true(bool(MarketRepair.repair(club, "ALM", DATE).get("ok", false)),
			"%s: the list could not be repaired" % note)
		var after := MarketRegistration.tally(club, "ALM")
		assert_true(int(after["visa"]) <= 5 and int(after["visa_u20"]) <= 2,
			"%s: the repaired list holds %d visa and %d young visa players"
			% [note, int(after["visa"]), int(after["visa_u20"])])
		assert_gte(int(after["keepers"]), 2, "%s: repair shed a keeper below two" % note)
		assert_gte(MarketSalaryCap.headroom(club, "ALM"), 0, "%s: the list sits over the cap" % note)
		assert_eq(MarketRegistration.state_of(club, "ALM"), MarketRegistration.REGISTERED,
			"%s: the repaired list did not read registered" % note)
		for breach in ConstraintListing._national_quotas():
			assert_false(["C-ELIG-19", "C-ELIG-20"].has(str((breach as Dictionary)["id"])),
				"%s: %s" % [note, str((breach as Dictionary)["detail"])])


class PageStub:
	extends RefCounted
	signal changed(what: String)
	var state: Object = self
	var pages := 0


func test_the_club_page_reads_the_cap_and_offers_a_marquee_door() -> void:
	_open()
	var club := _club("AUS")
	var ids := _make_list(club, 18, 2, 0)
	var star := str(ids[5])
	var second := str(ids[6])
	_wage(star, 20000)
	var registration := WikiRegistration.summary(club)
	assert_eq([int(registration["visa"]), int(registration["visa_cap"]),
		int(registration["roster_min"])], [2, 5, 18], "the club page lost the visa readout")
	assert_eq(WikiRegistration.australia_lines(registration), [],
		"a comfortable Australian roster printed an attention row")
	assert_eq(WikiRegistration.australia_lines({"visa_cap": -1}, {}), [],
		"Australian lines leaked into another league")
	var doors := WikiPlayerContract.registration_blocks(second, club)
	assert_true(JSON.stringify(doors).contains("marquee:%s:%s" % [club, second]),
		"a registered player has no SET MARQUEE door")
	assert_true(JSON.stringify(WikiPlayerContract.registration_blocks(star, club))
		.contains("OUTSIDE THE SALARY CAP"), "the marquee is not noted on his page")
	var stub := PageStub.new()
	stub.changed.connect(func(_what: String) -> void: stub.pages += 1)
	WikiDoors.marquee(stub, "")
	assert_eq(stub.pages, 0, "an empty door refreshed the page")
	WikiDoors.marquee(stub, "%s:%s" % [club, second])
	assert_eq(MarketSalaryCap.marquee_of(club, "ALM"), second, "the door did not pin the marquee")
	assert_eq(stub.pages, 1, "the page did not refresh after the pin")
	assert_eq(MarketDealCopy.reason(MarketSalaryCap.SALARY), "OVER THE SALARY CAP",
		"the salary cap reason has no copy")


func test_the_australian_summary_prints_used_over_min_only_when_tight() -> void:
	_open()
	var club := _club("AUS")
	_make_list(club, 18, 0, 0)
	var lines := WikiRegistration.australia_lines(WikiRegistration.summary(club))
	assert_eq(lines, [["ROSTER MIN", "18 / MIN 18 · AT LEAST 2 GOALKEEPERS", false]],
		"the tight roster floor row is wrong")
	_make_list(club, 17, 4, 0)
	lines = WikiRegistration.australia_lines(WikiRegistration.summary(club))
	assert_eq(lines, [["VISA", "4 / MAX 5 · U20 0 / MAX 2", false]],
		"the tight visa row is wrong")


func test_the_australian_salary_cap_shows_at_ninety_percent_and_over() -> void:
	_open()
	var club := _club("AUS")
	var ids := _make_list(club, 18, 2, 0)
	for pid in ids:
		_wage(str(pid), 1400)
	var lines := WikiRegistration.australia_lines(WikiRegistration.summary(club))
	assert_eq(lines.size(), 1, "the tight salary cap row is missing")
	var tight := lines[0] as Array
	assert_eq(str(tight[0]), "SALARY CAP", "the Australian salary row moved")
	assert_eq(str(tight[1]), "%s / MAX %s" % [
		MarketCurrency.format(1383200, "AUD"), MarketCurrency.format(1500000, "AUD")],
		"the tight salary cap value is wrong")
	assert_false(bool(tight[2]), "a legal salary cap printed emphasized")
	for pid in ids:
		_wage(str(pid), 1600)
	lines = WikiRegistration.australia_lines(WikiRegistration.summary(club))
	assert_true(str((lines[0] as Array)[1]).ends_with(" · OVER LIMIT"),
		"the over salary cap lost its suffix")
	assert_true(bool((lines[0] as Array)[2]), "the over salary cap lost its emphasis")
