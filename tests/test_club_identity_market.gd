extends GdToolsTest


class _FakeInterest:
	func is_interested(_club_id: String) -> bool:
		return false


class _FakeInterestRecord:
	var interest := _FakeInterest.new()


class _FakeInterestSeason:
	var record := _FakeInterestRecord.new()


var CACHE_DIR := TestScratch.dir("cache_club_identity_market")


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _club_in(competition_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY name LIMIT 1;",
		[competition_id])
	assert_true(not row.is_empty(), "%s has no clubs" % competition_id)
	return str(row.get("id", ""))


func _club_identity(club_id: String) -> Dictionary:
	return PLDatabase.row(
		"SELECT id, name, short, abbr, country, competition_id, stub FROM club WHERE id = ?;",
		[club_id])


func _raw_row(club_id: String) -> Dictionary:
	return PLDatabase.row(
		"SELECT id, competition_id, country, stub, capacity FROM club WHERE id = ?;",
		[club_id])


func test_club_row_accessor_caches_the_raw_row() -> void:
	var club_id := _club_in("PL")
	var expected := _raw_row(club_id)
	PLRepositoryClubs.shared().club_row(club_id)
	PLDatabase.query_count = 0
	var row := PLRepositoryClubs.shared().club_row(club_id)
	for key in expected:
		assert_eq(str(row.get(key, "")), str(expected[key]), "club_row lost %s" % key)
	assert_eq(PLDatabase.query_count, 0, "a warm club row was re-queried")


func test_market_club_row_consumer_reuses_the_cached_row() -> void:
	var club_id := _club_in("PL")
	ClubLinks._club(club_id)
	PLDatabase.query_count = 0
	assert_eq(str(ClubLinks._club(club_id).get("id", "")), club_id,
		"ClubLinks read a different club id")
	assert_eq(PLDatabase.query_count, 0, "ClubLinks re-queried the club row")


func test_market_country_wrappers_reuse_the_cached_row() -> void:
	var club_id := _club_in("PL")
	var expected := MarketFFPMeasure.association_of(club_id)
	assert_true(expected != "", "the club has no association")
	PLDatabase.query_count = 0
	assert_eq(MarketFFPMeasure.association_of(club_id), expected,
		"MarketFFPMeasure read a different association")
	assert_eq(MarketLists._country_of(club_id), expected,
		"MarketLists read a different association")
	assert_eq(PLDatabase.query_count, 0, "a warm market club country was re-queried")


func test_league_and_projection_wrappers_reuse_the_cached_row() -> void:
	var club_id := _club_in("PL")
	var identity := _club_identity(club_id)
	ClubLinks._club(club_id)
	PLDatabase.query_count = 0
	var pot := LeagueEuropeDraws.pot([club_id])
	assert_eq(PLDatabase.query_count, 0, "LeagueEuropeDraws re-queried the club row")
	var entry: Dictionary = pot[0] if not pot.is_empty() else {}
	assert_eq(str(entry.get("name", "")), str(identity.get("name", "")),
		"LeagueEuropeDraws read a different name")
	assert_eq(str(entry.get("country", "")), str(identity.get("country", "")),
		"LeagueEuropeDraws read a different country")
	assert_eq(CompetitionProjectionAfc._is_stub(club_id), int(identity.get("stub", 0)) == 1,
		"CompetitionProjectionAfc read a different stub")
	assert_eq(CompetitionProjectionAfc._is_eligible(club_id),
		str(identity.get("country", "")) == CompetitionProjectionAfc.ELIGIBLE
			and int(identity.get("stub", 0)) != 1,
		"CompetitionProjectionAfc read a different eligibility")
	var aus_id := _club_in("ALM")
	var aus_row := _club_identity(aus_id)
	ClubLinks._club(aus_id)
	PLDatabase.query_count = 0
	assert_eq(CompetitionProjectionAfc._is_eligible(aus_id),
		str(aus_row.get("country", "")) == CompetitionProjectionAfc.ELIGIBLE
			and int(aus_row.get("stub", 0)) != 1,
		"CompetitionProjectionAfc read a different AUS eligibility")
	assert_true(ReserveBTeams.tier_of(aus_id) != "", "ReserveBTeams lost the competition")
	assert_eq(PLDatabase.query_count, 0, "a projection wrapper re-queried the club row")


func test_custom_club_slot_reuses_and_copies_the_cached_row() -> void:
	var club_id := _club_in("PL")
	ClubLinks._club(club_id)
	PLDatabase.query_count = 0
	var slot := CustomClubPlacement.club_slot(club_id)
	assert_eq(PLDatabase.query_count, 0, "CustomClubPlacement re-queried the club row")
	assert_eq(str(slot.get("id", "")), club_id, "ClubSlot read a different club")
	slot["competition_id"] = "MUTATED"
	assert_ne(str(ClubLinks._club(club_id).get("competition_id", "")),
		"MUTATED", "ClubSlot handed out the cached row itself")
	assert_true(CustomClubPlacement.club_slot("NO_SUCH_CLUB").is_empty(),
		"ClubSlot invented a club row")


func test_lineup_and_sweden_country_checks_reuse_the_cached_row() -> void:
	var club_id := _club_in("PL")
	ClubLinks._club(club_id)
	LeaguePyramidLinks.index()
	PLDatabase.query_count = 0
	var turkey_out := {}
	LineupEligibility._apply_turkey_cup(turkey_out, club_id, LineupEligibility.TURKEY_CUP, "R1")
	assert_true(turkey_out.is_empty(), "a non-Turkish club got Turkey cup ineligibility")
	assert_true(LineupConstraints._turkey_limits({"id": club_id}, "PL", "R1", [], [], {}, {}).is_empty(),
		"a non-Turkish club entered the Turkey limits")
	assert_false(MarketSweden.applies("ASV", club_id), "an English club read SvFF")
	assert_eq(PLDatabase.query_count, 0, "a country check re-queried the club row")


func test_ui_club_name_wrappers_reuse_the_cached_name_owner() -> void:
	var club_id := _club_in("PL")
	var name := str(_club_identity(club_id).get("name", ""))
	assert_true(name != "", "the club has no name")
	LeagueReason._club_name(club_id)
	PLDatabase.query_count = 0
	assert_eq(LeagueReason._club_name(club_id), name, "LeagueReason read a different name")
	assert_eq(LeaguePodiumModel._club_name(club_id), name.to_upper(),
		"LeaguePodiumModel read a different name")
	assert_eq(PLDatabase.query_count, 0, "a warm club name was re-queried")
	assert_eq(LeagueReason._club_name("NO_SUCH_CLUB"), "NO_SUCH_CLUB",
		"LeagueReason lost the id fallback")
	assert_eq(LeaguePodiumModel._club_name("NO_SUCH_CLUB"), "NO_SUCH_CLUB",
		"LeaguePodiumModel lost the id fallback")
	assert_eq(LeaguePodiumModel._club_name(""), "", "LeaguePodiumModel invented a blank name")


func test_reason_layer_paints_names_from_the_cached_name_owner() -> void:
	var club_id := _club_in("PL")
	var expected := str(_club_identity(club_id).get("name", "")).to_upper()
	LeagueReason._club_name(club_id)
	EntityLabel.club_flag(club_id)
	var layer := LeagueReasonLayer.new()
	PLDatabase.query_count = 0
	layer._paint_rows(Rect2(0.0, 0.0, 420.0, 120.0),
		[{"club_id": club_id, "text": "FORM"}, {"club_id": "", "text": ""}], [])
	assert_eq(PLDatabase.query_count, 0, "LeagueReasonLayer re-queried the club name")
	var painted := false
	for child in layer.get_children():
		if child is Label and (child as Label).text == expected:
			painted = true
	assert_true(painted, "LeagueReasonLayer did not paint the cached club name")
	layer.free()


func test_interest_hold_club_target_reuses_the_cached_row() -> void:
	var club_id := _club_in("PL")
	var identity := _club_identity(club_id)
	ClubLinks._club(club_id)
	var hold := InterestHold.new()
	hold.season_of = func(): return _FakeInterestSeason.new()
	PLDatabase.query_count = 0
	assert_true(hold.open(InterestNames.CLUB, club_id, Vector2(10.0, 10.0)),
		"InterestHold refused a club target")
	assert_eq(PLDatabase.query_count, 0, "InterestHold re-queried the club row")
	assert_eq(hold.menu.name, str(identity.get("name", "")), "InterestHold lost the club name")
	assert_eq(hold.menu.abbr, str(identity.get("abbr", "")), "InterestHold lost the club abbr")


func test_matchday_country_checks_reuse_the_cached_row() -> void:
	var club_id := _club_in("PL")
	ClubLinks._club(club_id)
	LeaguePyramidLinks.index()
	PLDatabase.query_count = 0
	var turkey := {}
	MatchBenchRules._turkey_matchday(turkey, TurkeyLineupLaw.TURKEY_CUP,
		{"home_club_id": club_id})
	assert_true(turkey.is_empty(), "a non-Turkish club got a Turkey matchday cap")
	assert_eq(PLDatabase.query_count, 0, "MatchBenchRules re-queried the club row")
	var non_eu := MatchBenchRules._matchday_non_eu({"home_club_id": club_id})
	assert_true(non_eu.has(club_id), "MatchBenchRules skipped the known club")


func test_filial_breaches_reads_senior_rows_through_the_cached_owner() -> void:
	var breaches := GeometryPyramidScopes.filial_breaches(["LL2"])
	assert_eq(breaches.size(), 0, "the seeded Spanish reserves broke the filial rule")


func test_club_shape_warms_the_row_cache() -> void:
	var club_id := _club_in("LL")
	PLRepositoryClubs.shared().club(club_id)
	PLDatabase.query_count = 0
	assert_eq(str(PLRepositoryClubs.shared().club_row(club_id).get("id", "")), club_id,
		"the club shape did not warm the row cache")
	assert_eq(PLDatabase.query_count, 0, "the shaped club re-queried its row")


func test_unknown_and_blank_ids_stay_empty() -> void:
	assert_true(PLRepositoryClubs.shared().club_row("NO_SUCH_CLUB").is_empty(),
		"an unknown club produced a row")
	assert_true(PLRepositoryClubs.shared().club_row("").is_empty(),
		"a blank club produced a row")
	assert_true(ClubLinks._club("NO_SUCH_CLUB").is_empty(),
		"ClubLinks invented a club row")
	assert_eq(MarketFFPMeasure.association_of("NO_SUCH_CLUB"), "",
		"an unknown club got an association")
	assert_eq(MarketFFPMeasure.association_of(""), "", "a blank club got an association")
	assert_eq(MarketLists._country_of("NO_SUCH_CLUB"), "",
		"an unknown club got a market country")
	assert_eq(MarketLists._country_of(""), "", "a blank club got a market country")


func test_invalidate_clears_the_club_row_cache() -> void:
	var club_id := _club_in("PL")
	PLRepositoryClubs.shared().club_row(club_id)
	PLRepositoryClubs.shared().invalidate()
	PLDatabase.query_count = 0
	PLRepositoryClubs.shared().club_row(club_id)
	assert_gt(PLDatabase.query_count, 0, "invalidate left the club row cache warm")
