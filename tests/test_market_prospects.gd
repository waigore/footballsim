extends GdToolsTest

const DATE := "2026-08-20"

var opened: Array = []


func before_all() -> void:
	TestClubLinksFixture.open("market_prospects_2256")


func after_all() -> void:
	MarketProspects.reset()
	MarketRules._rules = {}
	TestClubLinksFixture.close_all(opened)


func _fresh(name: String):
	var season := TestClubLinksFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	MarketProspects.reset()
	MarketTick.invalidate()
	MarketShortlist.reset()
	return season


func _club(competition_id: String, offset: int = 0) -> String:
	return str(PLDatabase.row(
		"SELECT c.id FROM club c WHERE c.competition_id = ? AND c.stub = 0 AND EXISTS "
		+ "(SELECT 1 FROM player p WHERE p.club_id = c.id) ORDER BY c.id LIMIT 1 OFFSET ?;",
		[competition_id, offset]).get("id", ""))


func _prospect_at(club_id: String, potential: int, age: int = 19) -> String:
	var player_id := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY ovr, id LIMIT 1;",
		[club_id]).get("id", ""))
	PLDatabase.execute("UPDATE player SET age = ? WHERE id = ?;", [age, player_id])
	PLDatabase.execute("INSERT OR REPLACE INTO player_development (player_id, potential, "
		+ "peak_age, curve_seed, base_ovr) VALUES (?, ?, 27.0, 1, 60);", [player_id, potential])
	return player_id


func test_top_flights_and_bridge_tiers_hunt_prospects() -> void:
	_fresh("prospect_buyers")
	assert_true(MarketProspects.eligible_buyer(_club("PL")), "a Premier League club is out")
	assert_true(MarketProspects.eligible_buyer(_club("LP1")), "a Portuguese top club is out")
	assert_true(MarketProspects.eligible_buyer(_club("LL2")), "Spain's second tier is a bridge")
	assert_false(MarketProspects.eligible_buyer(_club("CH")), "the Championship hunts prospects")
	assert_false(MarketProspects.eligible_buyer(_club("BSA")), "a Brazilian club hunts prospects")
	assert_false(MarketProspects.eligible_buyer(""), "a blank club hunts prospects")
	var hunts := 0
	var buyer := _club("PL")
	for i in range(200):
		if MarketProspects.wants(buyer, 9, "day-%d" % i):
			hunts += 1
	assert_true(hunts > 20 and hunts < 90, "the prospect share drifted: %d of 200" % hunts)
	assert_false(MarketProspects.wants(_club("BSA"), 9, DATE), "a feeder took the track")


func test_links_outweigh_corridors_and_corridors_outweigh_the_rest() -> void:
	assert_eq(MarketProspects.weight_of("BRA", "POR", ClubLinks.AFFILIATION), 3.0, "affiliation")
	assert_eq(MarketProspects.weight_of("BRA", "POR", ClubLinks.PACT), 2.0, "scouting pact")
	assert_eq(MarketProspects.weight_of("BRA", "POR", ""), 1.5, "the BRA → POR corridor")
	assert_eq(MarketProspects.weight_of("ARG", "AUT", ""), 1.5, "the ARG → AUT corridor")
	assert_eq(MarketProspects.weight_of("BRA", "AUT", ""), 1.0, "BRA → AUT is not a corridor")
	assert_eq(MarketProspects.weight_of("GER", "ENG", ""), 1.0, "a European move took a weight")
	assert_false(MarketProspects.corridor("POR", "BRA"), "a corridor runs backwards")


func test_the_shortlist_ranks_linked_then_corridor_prospects() -> void:
	_fresh("prospect_rank")
	PLDatabase.execute("DELETE FROM club_link;")
	var buyer := _club("PL")
	var feeder := _club("BSA")
	var corridor := _club("APD")
	var plain := _club("BL")
	assert_true(feeder != "" and corridor != "" and plain != "", "the fixture lost a nation")
	ClubLinks.forge(buyer, feeder, ClubLinks.AFFILIATION, {}, DATE)
	var linked_id := _prospect_at(feeder, 99)
	var corridor_id := _prospect_at(corridor, 99)
	var plain_id := _prospect_at(plain, 99)
	var too_old := _prospect_at(_club("BSA", 1), 99, 24)
	var own := _prospect_at(buyer, 99)
	MarketProspects.reset()
	var ids := MarketProspects.candidates(DATE, buyer, 60, 9)
	assert_eq(str(ids[0]), linked_id, "the linked feeder's prospect did not lead")
	assert_true(ids.find(corridor_id) >= 0, "the corridor prospect was missed")
	assert_true(ids.find(plain_id) < 0 or ids.find(corridor_id) < ids.find(plain_id),
		"the corridor did not outrank an unweighted prospect")
	assert_false(ids.has(too_old), "an over-age player made the prospect list")
	assert_false(ids.has(own), "the buyer shortlisted its own prospect")
	assert_lte(ids.size(), MarketRules.count("ai", "shortlist_cap", 50), "the cap leaked")
	assert_eq(MarketProspects.candidates(DATE, buyer, 60, 9), ids, "the list is not deterministic")
	assert_eq(MarketProspects.candidates("", buyer, 60, 9), [], "a blank day listed prospects")


func test_a_prospect_attempt_goes_after_the_linked_feeder() -> void:
	var season = _fresh("prospect_attempt")
	PLDatabase.execute("DELETE FROM club_link;")
	var buyer := _club("PL")
	var feeder := _club("BSA")
	ClubLinks.forge(buyer, feeder, ClubLinks.AFFILIATION, {}, DATE)
	var target := _prospect_at(feeder, 99)
	PLDatabase.execute("UPDATE club_finance SET cash = 900000000 WHERE club_id = ?;", [buyer])
	MarketNeeds.forget(buyer)
	MarketProspects.reset()
	var pipeline: Dictionary = MarketRules.section("pipeline")
	pipeline["prospect_share"] = 1.0
	var verdict := MarketAi._attempt(season.save, DATE, buyer, 9)
	pipeline["prospect_share"] = 0.25
	assert_false(verdict.is_empty(), "the prospect attempt did nothing")
	var touched := int(PLDatabase.row(
		"SELECT (SELECT COUNT(*) FROM deal WHERE player_id = ?) + (SELECT COUNT(*) FROM "
		+ "market_war WHERE player_id = ?) AS n;", [target, target]).get("n", 0))
	assert_gt(touched, 0, "the attempt did not chase the linked prospect: %s" % JSON.stringify(
		verdict))
