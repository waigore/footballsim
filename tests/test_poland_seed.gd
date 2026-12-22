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


func _member_names(cid: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
		"SELECT c.name FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE m.competition_id = ? ORDER BY c.name;", [cid]):
		out.append(str(row["name"]))
	return out


func _count(sql: String, params: Array = []) -> int:
	return int(PLDatabase.row(sql, params).get("n", 0))


func test_the_seed_ships_the_polish_pair() -> void:
	assert_eq(_club_ids("EKS").size(), 18, "Ekstraklasa is not eighteen clubs")
	assert_eq(_club_ids("PL1").size(), 18, "I liga is not eighteen clubs")
	var eks := _comp_rules("EKS")
	assert_eq(int(eks["clubs"]), 18, "the Ekstraklasa rules changed size")
	assert_eq(int(eks["matchdays"]), 34, "Ekstraklasa is not 34 matchdays")
	assert_eq(int(eks["relegation_places"]), 3, "Ekstraklasa does not drop three directly")
	assert_eq(int(eks.get("split_after", 0)), 0, "Ekstraklasa gained a split")
	assert_true(bool(eks.get("h2h_tiebreak", false)),
		"Ekstraklasa lost the head-to-head tiebreak")
	var pl1 := LeagueRulesTemplates.template("PL1")
	assert_eq(int(pl1["clubs"]), 18, "the I liga rules changed size")
	assert_eq(int(pl1["matchdays"]), 34, "I liga changed matchdays")
	assert_eq(int(pl1["promotion_places"]), 2, "I liga promotes two directly")
	assert_eq(int(pl1["promotion_playoff_places"]), 4, "I liga is not a four-club play-off")
	assert_eq(int(pl1["floor_places"]), 3, "I liga's closed floor is not three")
	assert_eq(str(pl1.get("playoff_format", "")), "polish_playoff",
		"I liga lost the Polish play-off format")
	assert_true(bool(pl1.get("h2h_tiebreak", false)), "I liga lost the head-to-head tiebreak")
	for cid in ["EKS", "PL1"]:
		var fixtures := _count(
			"SELECT COUNT(*) AS n FROM fixture WHERE competition_id = ?;", [cid])
		assert_eq(fixtures, 306, "%s did not seed a 34-matchday double round robin" % cid)


func test_ekstraklasa_squads_read_the_ratings_sheet() -> void:
	var matched := _count(
		"SELECT COUNT(DISTINCT c.id) AS n FROM club c JOIN player p ON p.club_id = c.id "
		+ "WHERE c.competition_id = 'EKS' AND p.ratings_matched = 1;")
	assert_eq(matched, 15, "fifteen Ekstraklasa clubs should read the ratings sheet")
	var klich := _count(
		"SELECT COUNT(*) AS n FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.name = 'Cracovia' AND p.name = 'M. Klich';")
	assert_eq(klich, 1, "Cracovia did not carry its sheet squad")
	var pl1_matched := _count(
		"SELECT COUNT(*) AS n FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = 'PL1' AND p.ratings_matched = 1;")
	assert_eq(pl1_matched, 0, "I liga squads should be synthesised")
	for cid in ["EKS", "PL1"]:
		var bad := _count(
			"SELECT COUNT(*) AS n FROM club c WHERE c.competition_id = ? AND ("
			+ "SELECT COUNT(*) FROM player p WHERE p.club_id = c.id AND p.squad = 'starter') != 11;",
			[cid])
		assert_eq(bad, 0, "%s clubs do not each ship eleven starters" % cid)


func test_the_seed_ships_the_puchar_polski_and_superpuchar() -> void:
	assert_eq(_kind("PP"), "cup", "the Puchar Polski is not a cup")
	var rules := _comp_rules("PP")
	var rounds: Array = rules.get("rounds", [])
	var want := ["R1", "R32", "R16", "QF", "SF", "F"]
	assert_eq(rounds.size(), want.size(), "the Puchar Polski is not six rounds")
	for i in range(want.size()):
		var round: Dictionary = rounds[i]
		assert_eq(str(round["id"]), str(want[i]), "the Puchar Polski round order moved")
		assert_eq(int(round.get("legs", 0)), 1, "a Puchar Polski round is not single leg")
	var final: Dictionary = rounds[rounds.size() - 1]
	assert_eq(str(final.get("host", "")), "neutral", "the Puchar Polski final is not neutral")
	assert_eq(str(final.get("venue", "")), "PGE Narodowy", "the Puchar Polski final moved venue")
	var semi: Dictionary = rounds[rounds.size() - 2]
	assert_eq(str(semi.get("host", "")), "lower", "the lower tier no longer hosts the semis")
	var europe: Dictionary = rules.get("europe", {})
	assert_eq(str(europe.get("competition", "")), "UEL", "the cup winner does not enter the UEL")
	assert_eq(str(europe.get("round", "")), "Q3MP", "the cup winner does not enter UEL Q3")
	assert_eq(_kind("SPP"), "supercup", "the Superpuchar Polski is not a supercup")
	var spp := _comp_rules("SPP")
	var spp_rounds: Array = spp.get("rounds", [])
	assert_eq(spp_rounds.size(), 1, "the Superpuchar Polski is not one match")
	assert_false(bool((spp_rounds[0] as Dictionary).get("extra_time", true)),
		"the Superpuchar Polski must go straight to penalties")
	assert_eq(str((spp_rounds[0] as Dictionary).get("host", "")), "draw",
		"the Superpuchar Polski host is not the champion's ground draw")
	assert_eq(_member_names("SPP"), ["Jagiellonia Białystok", "Lech Poznań"],
		"the Superpuchar Polski prior drifted")
	var ids: Array = []
	for row in PLDatabase.rows("SELECT id FROM competition WHERE country = 'Poland' ORDER BY id;"):
		ids.append(str(row["id"]))
	assert_eq(ids, ["EKS", "PL1", "PP", "SPP"], "Poland ships more than its four competitions")


func test_every_pp_entrant_enters_round_one_once() -> void:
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
		assert_eq(str(club.get("reserve_of", "")), "", "a reserve side entered the Puchar Polski")
		var tier := str(club.get("competition_id", ""))
		by_tier[tier] = int(by_tier.get(tier, 0)) + 1
	assert_eq(by_tier, {"EKS": 18, "PL1": 18, "PP": 28},
		"the field is not 18 Ekstraklasa + 18 I liga + 28 II/III liga clubs")


func test_poland_ships_live_real_uefa_entrants() -> void:
	var expected := {
		"Lech Poznań": ["UCL", "Q2CH"], "Górnik Zabrze": ["UCL", "Q2LP"],
		"Jagiellonia Białystok": ["UEL", "Q3MP"], "Raków Częstochowa": ["UECL", "Q2MP"],
		"GKS Katowice": ["UECL", "Q2MP"],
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
	var named_stubs := _count(
		"SELECT COUNT(*) AS n FROM club WHERE country = 'POL' AND stub = 1 "
		+ "AND competition_id IN ('UCL','UEL','UECL') AND name NOT LIKE 'Poland %';")
	assert_eq(named_stubs, 0, "a named Polish UEFA stub survived")
	var reserve := _count(
		"SELECT COUNT(*) AS n FROM club WHERE country = 'POL' AND stub = 1 "
		+ "AND competition_id IN ('UCL','UEL','UECL') AND name LIKE 'Poland %';")
	assert_gte(reserve, 4, "the four POL reserve stubs were not kept")
	var cup_slot := _count(
		"SELECT COUNT(*) AS n FROM uefa_access_rank WHERE rank = 15 AND competition_id = 'UEL' "
		+ "AND round_id = 'Q3MP' AND slot_kind = 'cup' AND slot_detail = 'PP';")
	assert_eq(cup_slot, 1, "rank 15 lost the UEL Q3 main-path cup slot")
	var rank_slots := _count("SELECT COUNT(*) AS n FROM uefa_access_rank WHERE rank = 15;")
	assert_eq(rank_slots, 5, "rank 15 is not five places")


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
		"the Ekstraklasa revenue multiplier moved")
	assert_eq(float((revenue.get("multiplier", {}) as Dictionary).get("PL1", 0.0)), 1.05,
		"I liga's revenue multiplier moved")
	assert_eq(int((revenue.get("ticket_price", {}) as Dictionary).get("EKS", 0)), 18,
		"the Ekstraklasa ticket price moved")
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("EKS", 0)), 19000000,
		"the Ekstraklasa prize pool moved")
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("PL1", 0)), 3000000,
		"I liga's prize pool moved")
	assert_true((prize.get("cup", {}) as Dictionary).has("PP"), "PP has no cup prize")
	assert_eq(int((prize.get("cup", {}) as Dictionary).get("PP", 0)), 2500000,
		"the Puchar Polski prize moved")
	assert_true((prize.get("supercup", {}) as Dictionary).has("SPP"), "SPP has no supercup prize")
	assert_eq(int((prize.get("supercup", {}) as Dictionary).get("SPP", 0)), 800000,
		"the Superpuchar Polski prize moved")
