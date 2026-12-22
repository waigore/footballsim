extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_poland_seed")

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR

func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _comp_rules(cid: String) -> Dictionary:
	var row := PLDatabase.row("SELECT rules FROM competition WHERE id = ?;", [cid])
	var rules: Variant = JSON.parse_string(str(row.get("rules", "{}")))
	return rules if rules is Dictionary else {}


func _kind(cid: String) -> String:
	return str(_comp_rules(cid).get("kind", "league"))


func _club(club_id: String) -> Dictionary:
	return PLDatabase.row("SELECT * FROM club WHERE id = ?;", [club_id])


func _club_ids(cid: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? AND stub = 0;", [cid]):
		out.append(str(row["id"]))
	return out


func _members(cid: String, role: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? AND role = ?;",
			[cid, role]):
		out.append(str(row["member_id"]))
	return out


func test_the_seed_ships_the_polish_pair() -> void:
	assert_eq(_club_ids("EKS").size(), 18, "Ekstraklasa is not eighteen clubs")
	assert_eq(_club_ids("PL1").size(), 18, "I liga is not eighteen clubs")
	var eks := _comp_rules("EKS")
	assert_eq(int(eks["clubs"]), 18, "Ekstraklasa rules changed size")
	assert_eq(int(eks["matchdays"]), 34, "Ekstraklasa is not 34 matchdays")
	assert_eq(int(eks["relegation_places"]), 3, "Ekstraklasa drops three directly")
	assert_true(bool(eks.get("h2h_tiebreak", false)), "Ekstraklasa lost the head-to-head tiebreak")
	var pl1 := LeagueRulesTemplates.template("PL1")
	assert_eq(int(pl1["clubs"]), 18, "I liga rules changed size")
	assert_eq(int(pl1["matchdays"]), 34, "I liga rules changed matchdays")
	assert_eq(int(pl1["promotion_places"]), 2, "I liga promotes two directly")
	assert_eq(int(pl1["promotion_playoff_places"]), 4, "I liga playoff band is not four")
	assert_eq(int(pl1["floor_places"]), 3, "I liga closed floor is not three")
	assert_eq(str(pl1["playoff_format"]), "poland_pl1", "I liga playoff format moved")
	assert_true(bool(pl1.get("h2h_tiebreak", false)), "I liga lost the head-to-head tiebreak")
	for cid in ["EKS", "PL1"]:
		for club_id in _club_ids(cid):
			assert_eq(str(_club(str(club_id)).get("reserve_of", "")), "",
				"%s must not ship reserve B-teams" % cid)
	var fixtures := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM fixture WHERE competition_id = 'EKS';")
	assert_eq(int(fixtures["n"]), 306, "Ekstraklasa did not seed 306 fixtures")


func test_the_seed_ships_puchar_polski_and_superpuchar() -> void:
	assert_eq(_kind("PP"), "cup", "Puchar Polski is not a cup")
	var rules := _comp_rules("PP")
	var rounds: Array = rules.get("rounds", [])
	var want := ["R1", "R32", "R16", "QF", "SF", "F"]
	assert_eq(rounds.size(), want.size(), "Puchar Polski is not six rounds")
	for i in range(want.size()):
		var round: Dictionary = rounds[i]
		assert_eq(str(round["id"]), str(want[i]), "Puchar Polski round order moved")
		assert_eq(int(round.get("legs", 0)), 1, "a Puchar Polski round is not single leg")
	var final: Dictionary = rounds[rounds.size() - 1]
	assert_eq(str(final.get("host", "")), "neutral", "Puchar Polski final is not neutral")
	assert_eq(str(final.get("venue", "")), "PGE Narodowy", "Puchar Polski final moved venue")
	var semi: Dictionary = rounds[rounds.size() - 2]
	assert_eq(str(semi.get("host", "")), "lower", "the lower tier no longer hosts the semis")
	var europe: Dictionary = rules.get("europe", {})
	assert_eq(str(europe.get("competition", "")), "UEL", "the cup winner does not enter the UEL")
	assert_eq(str(europe.get("round", "")), "Q3MP", "the cup winner does not enter UEL Q3")

	assert_eq(_kind("SPP"), "supercup", "Superpuchar Polski is not a supercup")
	var spp_rules := _comp_rules("SPP")
	var spp_rounds: Array = spp_rules.get("rounds", [])
	assert_eq(spp_rounds.size(), 1, "Superpuchar Polski is not a single final")
	var spp_final: Dictionary = spp_rounds[0]
	assert_false(bool(spp_final.get("extra_time", true)),
		"Superpuchar Polski must go straight to penalties after 90 minutes")
	assert_eq(str(spp_final.get("host", "")), "champion",
		"Superpuchar Polski must be played at the champion's ground")
	var spp_members := _members("SPP", "F")
	assert_eq(spp_members.size(), 2, "Superpuchar Polski does not have two entrants")
	var ids: Array = []
	for row in PLDatabase.rows("SELECT id FROM competition WHERE country = 'Poland' ORDER BY id;"):
		ids.append(str(row["id"]))
	assert_eq(ids, ["EKS", "PL1", "PP", "SPP"], "Poland competitions do not match EKS/PL1/PP/SPP")


func test_every_puchar_polski_entrant_enters_round_one_once() -> void:
	var r1 := _members("PP", "R1")
	assert_eq(r1.size(), 64, "round one is not sixty-four clubs")
	assert_eq(int((_comp_rules("PP").get("entrants", {}) as Dictionary).get("R1", 0)), 64,
		"the cup seed does not put all sixty-four in round one")
	var by_tier := {"EKS": 0, "PL1": 0, "PP": 0}
	var seen := {}
	for club_id in r1:
		assert_false(seen.has(club_id), "%s enters the cup twice" % club_id)
		seen[club_id] = true
		var club := _club(str(club_id))
		var tier := str(club.get("competition_id", ""))
		by_tier[tier] = int(by_tier.get(tier, 0)) + 1
	assert_eq(by_tier, {"EKS": 18, "PL1": 18, "PP": 28},
		"the field is not 18 EKS + 18 PL1 + 28 II/III liga clubs")


func test_poland_ships_live_real_uefa_entrants_and_keeps_reserve_stubs() -> void:
	var expected := {
		"Lech Poznań": ["UCL", "Q2CH"], "Górnik Zabrze": ["UCL", "Q2LP"],
		"Jagiellonia Białystok": ["UEL", "Q3MP"],
		"Raków Częstochowa": ["UECL", "Q2MP"], "GKS Katowice": ["UECL", "Q2MP"],
	}
	var seen := 0
	for row in PLDatabase.rows(
			"SELECT c.name, c.stub, c.competition_id AS league, m.competition_id, m.role "
			+ "FROM competition_member m JOIN club c ON c.id = m.member_id WHERE c.country = 'POL' "
			+ "AND m.competition_id IN ('UCL','UEL','UECL') AND m.role NOT LIKE 'drop:%';"):
		seen += 1
		var name := str(row["name"])
		assert_eq(int(row["stub"]), 0, "a Polish UEFA entrant is still a stub")
		assert_eq(str(row["league"]), "EKS", "%s does not play in Ekstraklasa" % name)
		assert_true(expected.has(name), "unexpected Polish UEFA entrant %s" % name)
		assert_eq([str(row["competition_id"]), str(row["role"])], expected.get(name, []),
			"%s enters the wrong slot" % name)
	assert_eq(seen, 5, "Poland does not enter five UEFA clubs")
	var reserves := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE id LIKE 'POL-POLR%' AND stub = 1;")
	assert_gte(int(reserves["n"]), 4, "Poland lost its POL-POLR* reserve stubs")


func test_every_polish_competition_has_its_market_row() -> void:
	var rules := MarketRules.rules()
	var revenue: Dictionary = rules.get("revenue", {})
	var prize: Dictionary = rules.get("prize", {})
	for cid in ["EKS", "PL1"]:
		assert_true((revenue.get("multiplier", {}) as Dictionary).has(cid),
			"%s has no revenue multiplier" % cid)
		assert_true((revenue.get("ticket_price", {}) as Dictionary).has(cid),
			"%s has no ticket price" % cid)
		assert_true((prize.get("pool", {}) as Dictionary).has(cid), "%s has no prize pool" % cid)
	assert_eq(float((revenue.get("multiplier", {}) as Dictionary).get("EKS", 0.0)), 2.0,
		"Ekstraklasa revenue multiplier moved")
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("PL1", 0)), 3000000,
		"I liga prize pool moved")
	assert_true((prize.get("cup", {}) as Dictionary).has("PP"), "PP has no cup prize")
	assert_true((prize.get("supercup", {}) as Dictionary).has("SPP"), "SPP has no supercup prize")
