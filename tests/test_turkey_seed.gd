extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_turkey_seed")


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR

func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _rules(cid: String) -> Dictionary:
	var rules: Variant = PLRepository.shared().competition(cid).get("rules", {})
	return rules if rules is Dictionary else {}


func _members(cid: String, role: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? AND role = ?;",
			[cid, role]):
		out.append(str(row["member_id"]))
	return out


func test_the_seed_ships_the_turkish_pair() -> void:
	assert_eq(PLRepository.shared().club_ids("TSL").size(), 18, "the Super Lig is not eighteen clubs")
	assert_eq(PLRepository.shared().club_ids("TL1").size(), 20, "1. Lig is not twenty clubs")
	assert_eq(LeagueTiers.chain("Turkey"), ["TSL", "TL1"], "the Turkish chain is wrong")
	assert_eq(LeagueTiers.above("TL1"), "TSL", "the tier above 1. Lig is wrong")
	assert_eq(LeagueTiers.below("TSL"), "TL1", "the tier below the Super Lig is wrong")
	var tsl := LeagueRules.template("TSL")
	assert_eq(int(tsl["clubs"]), 18, "the Super Lig rules changed size")
	assert_eq(int(tsl["matchdays"]), 34, "the Super Lig rules changed matchdays")
	assert_eq(int(tsl["relegation_places"]), 3, "the Super Lig drops three directly")
	assert_eq(int(tsl["promotion_places"]), 0, "the Super Lig promotes nobody")
	assert_true(bool(tsl.get("h2h_tiebreak", false)), "the Super Lig lost the head-to-head tiebreak")
	var tl1 := LeagueRules.template("TL1")
	assert_eq(int(tl1["clubs"]), 20, "1. Lig rules changed size")
	assert_eq(int(tl1["matchdays"]), 38, "1. Lig rules changed matchdays")
	assert_eq(int(tl1["promotion_places"]), 2, "1. Lig promotes two directly")
	assert_eq(int(tl1["promotion_playoff_places"]), 5, "1. Lig's play-off band is not five")
	assert_eq(int(tl1["floor_places"]), 4, "1. Lig's closed floor is not four")
	assert_eq(str(tl1["playoff_format"]), "turkey_playoff", "1. Lig's bracket changed")
	assert_true(bool(tl1.get("h2h_tiebreak", false)), "1. Lig lost the head-to-head tiebreak")


func test_the_seed_ships_the_turkish_cups() -> void:
	assert_true(PLCompetitions.exists("TK"), "the seed carries no Turkiye Kupasi")
	assert_true(PLCompetitions.exists("TSK"), "the seed carries no Super Kupa")
	assert_eq(PLRepository.shared().competition_kind("TK"), "cup", "the Turkiye Kupasi is not a cup")
	assert_eq(PLRepository.shared().competition_kind("TSK"), "supercup", "the Super Kupa is not a supercup")
	var rounds: Array = _rules("TK").get("rounds", [])
	assert_eq(rounds.size(), 7, "the Turkiye Kupasi is not seven rounds")
	var want := ["R1", "R2", "R32", "R16", "QF", "SF", "F"]
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), str(want[i]),
			"the Turkiye Kupasi round order moved")
	var final: Dictionary = rounds[rounds.size() - 1]
	assert_eq(str(final.get("host", "")), "neutral", "the Turkiye Kupasi final is not neutral")
	assert_eq(str(final.get("venue", "")), "Atatürk Olympic Stadium",
		"the Turkiye Kupasi final moved venue")
	var europe: Dictionary = _rules("TK").get("europe", {})
	assert_eq(str(europe.get("competition", "")), "UEL", "the cup winner does not enter the UEL")
	assert_eq(str(europe.get("round", "")), "PO", "the cup winner does not enter the play-off")


func test_the_super_cup_is_a_january_four_team_tournament() -> void:
	var rounds: Array = _rules("TSK").get("rounds", [])
	assert_eq(rounds.size(), 2, "the Super Kupa is not semi-finals and a final")
	assert_eq(str((rounds[0] as Dictionary)["id"]), "SF", "the Super Kupa has no semi-finals")
	assert_eq(int((rounds[0] as Dictionary)["ties"]), 2, "the Super Kupa is not two semi-finals")
	assert_eq(str((rounds[0] as Dictionary)["host"]), "neutral", "the Super Kupa semi-finals are not neutral")
	assert_eq(str((rounds[0] as Dictionary)["venue"]), "Konya Büyükşehir Stadium",
		"the Super Kupa semi-final venue moved")
	assert_eq(str((rounds[1] as Dictionary)["id"]), "F", "the Super Kupa has no final")
	assert_eq(str((rounds[1] as Dictionary)["venue"]), "Atatürk Olympic Stadium",
		"the Super Kupa final is not at the Ataturk Olympic Stadium")
	assert_true(str((rounds[0] as Dictionary)["date"]).begins_with("2027-01"),
		"the Super Kupa semi-finals are not in January")
	var entrants: Dictionary = _rules("TSK").get("entrants", {})
	assert_eq(int(entrants.get("SF", 0)), 4, "the Super Kupa is not a four-team field")
	var members := _members("TSK", "SF")
	assert_eq(members.size(), 4, "the Super Kupa field is not four clubs")
	for club_id in members:
		assert_eq(PLRepository.competition_of(str(club_id)), "TSL",
			"a Super Kupa prior is not a Super Lig club")


func test_the_cup_stagger_matches_the_agreed_field() -> void:
	assert_eq(_members("TK", "R1").size(), 16, "round one is not sixteen clubs")
	assert_eq(_members("TK", "R2").size(), 20, "round two is not twenty clubs")
	assert_eq(_members("TK", "R32").size(), 18, "the round of 32 is not eighteen clubs")
	var slots: Dictionary = _rules("TK").get("entrants", {})
	assert_eq(int(slots.get("R1", 0)), 16, "the cup seed does not stagger sixteen in round one")
	assert_eq(int(slots.get("R2", 0)), 20, "the cup seed does not stagger twenty in round two")
	assert_eq(int(slots.get("R32", 0)), 18, "the cup seed does not stagger eighteen in round 32")
	var seen := {}
	for role in ["R1", "R2", "R32"]:
		for club_id in _members("TK", str(role)):
			assert_false(seen.has(str(club_id)), "%s enters the cup twice" % club_id)
			seen[str(club_id)] = true


func test_turkey_ships_live_real_uefa_entrants() -> void:
	var expected := {"GAL": "UCL", "FEN": "UCL", "TRA": "UEL", "BJK": "UEL", "SBA": "UECL"}
	var seen := 0
	for row in PLDatabase.rows(
			"SELECT c.id, c.name, c.stub, m.competition_id FROM competition_member m "
			+ "JOIN club c ON c.id = m.member_id WHERE c.country = 'TUR' "
			+ "AND m.competition_id IN ('UCL','UEL','UECL') AND m.role NOT LIKE 'drop:%';"):
		seen += 1
		assert_eq(int(row["stub"]), 0, "a Turkish UEFA entrant is still a stub")
		var abbr := str(row["id"]).split("-")[1]
		var key := str(abbr).substr(0, 3)
		assert_true(expected.has(key), "unexpected Turkish UEFA entrant %s" % str(row["id"]))
		assert_eq(str(row["competition_id"]), str(expected[key]),
			"%s enters the wrong competition" % str(row["name"]))
	assert_eq(seen, 5, "Turkey does not enter five UEFA clubs")
	var stubs := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE c.country = 'TUR' AND c.stub = 1 "
		+ "AND m.competition_id IN ('UCL','UEL','UECL');")
	assert_eq(int(stubs["n"]), 0, "a Turkish UEFA stub entrant survived supersession")


func test_every_turkish_competition_has_its_market_row() -> void:
	var rules := MarketRules.rules()
	assert_true((rules.get("revenue", {}) as Dictionary).get("multiplier", {}).has("TSL"),
		"TSL has no revenue multiplier")
	assert_true((rules.get("revenue", {}) as Dictionary).get("ticket_price", {}).has("TSL"),
		"TSL has no ticket price")
	assert_true((rules.get("prize", {}) as Dictionary).get("pool", {}).has("TSL"),
		"TSL has no prize pool")
	assert_true((rules.get("revenue", {}) as Dictionary).get("multiplier", {}).has("TL1"),
		"TL1 has no revenue multiplier")
	assert_true((rules.get("revenue", {}) as Dictionary).get("ticket_price", {}).has("TL1"),
		"TL1 has no ticket price")
	assert_true((rules.get("prize", {}) as Dictionary).get("pool", {}).has("TL1"),
		"TL1 has no prize pool")
	assert_true((rules.get("prize", {}) as Dictionary).get("cup", {}).has("TK"),
		"TK has no cup prize")
	assert_true((rules.get("prize", {}) as Dictionary).get("supercup", {}).has("TSK"),
		"TSK has no supercup prize")
