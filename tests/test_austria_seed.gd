extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_austria_seed")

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


func test_the_seed_ships_the_austrian_pair() -> void:
	assert_eq(_club_ids("ABL").size(), 12, "the Bundesliga is not twelve clubs")
	assert_eq(_club_ids("AL2").size(), 16, "the 2. Liga is not sixteen clubs")
	var abl := _comp_rules("ABL")
	assert_eq(int(abl["clubs"]), 12, "the Bundesliga rules changed size")
	assert_eq(int(abl["matchdays"]), 32, "the Bundesliga is not 22 + 10 matchdays")
	assert_eq(int(abl["relegation_places"]), 1, "the Bundesliga drops one directly")
	assert_eq(int(abl["split_after"]), 22, "the Bundesliga lost its MD 22 split")
	assert_true(bool(abl.get("h2h_tiebreak", false)), "the Bundesliga lost the head-to-head tiebreak")
	var bands: Array = abl.get("split_bands", [])
	assert_eq(bands.size(), 2, "the Bundesliga split is not two bands")
	assert_eq(int(bands[0]), 6, "the Championship Group is not six")
	assert_eq(int(bands[1]), 6, "the Qualification Group is not six")
	var al2 := LeagueRulesTemplates.template("AL2")
	assert_eq(int(al2["clubs"]), 16, "the 2. Liga rules changed size")
	assert_eq(int(al2["matchdays"]), 30, "the 2. Liga rules changed matchdays")
	assert_eq(int(al2["promotion_places"]), 1, "the 2. Liga promotes one directly")
	assert_eq(int(al2["floor_places"]), 3, "the 2. Liga's closed floor is not three")
	assert_true(bool(al2.get("h2h_tiebreak", false)), "the 2. Liga lost the head-to-head tiebreak")
	var fixtures := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM fixture WHERE competition_id = 'ABL';")
	assert_eq(int(fixtures["n"]), 132, "the Bundesliga did not seed its 22-matchday regular season")


func test_the_two_liga_links_its_four_reserve_sides() -> void:
	var expected := {
		"FC Liefering": "Red Bull Salzburg", "Rapid Wien II": "Rapid Wien",
		"Sturm Graz II": "Sturm Graz", "Austria Wien II": "Austria Wien",
	}
	var seen := 0
	for club_id in _club_ids("AL2"):
		var club := _club(str(club_id))
		var senior := str(club.get("reserve_of", ""))
		if senior == "":
			continue
		seen += 1
		var name := str(club.get("name", ""))
		assert_true(expected.has(name), "unexpected reserve side %s" % name)
		var parent := _club(senior)
		assert_eq(str(parent.get("name", "")), str(expected.get(name, "")),
			"%s is linked to the wrong senior club" % name)
		assert_eq(str(parent.get("competition_id", "")), "ABL",
			"%s's senior club is not in the Bundesliga" % name)
	assert_eq(seen, 4, "the 2. Liga does not ship four reserve sides")


func test_the_seed_ships_the_ofb_cup_and_no_supercup() -> void:
	assert_eq(_kind("OFC"), "cup", "the ÖFB-Cup is not a cup")
	var rules := _comp_rules("OFC")
	var rounds: Array = rules.get("rounds", [])
	var want := ["R1", "R32", "R16", "QF", "SF", "F"]
	assert_eq(rounds.size(), want.size(), "the ÖFB-Cup is not six rounds")
	for i in range(want.size()):
		var round: Dictionary = rounds[i]
		assert_eq(str(round["id"]), str(want[i]), "the ÖFB-Cup round order moved")
		assert_eq(int(round.get("legs", 0)), 1, "an ÖFB-Cup round is not single leg")
	var final: Dictionary = rounds[rounds.size() - 1]
	assert_eq(str(final.get("host", "")), "neutral", "the ÖFB-Cup final is not neutral")
	assert_eq(str(final.get("venue", "")), "Wörthersee Stadion", "the ÖFB-Cup final moved venue")
	var semi: Dictionary = rounds[rounds.size() - 2]
	assert_eq(str(semi.get("host", "")), "lower", "the lower tier no longer hosts the semis")
	var europe: Dictionary = rules.get("europe", {})
	assert_eq(str(europe.get("competition", "")), "UEL", "the cup winner does not enter the UEL")
	assert_eq(str(europe.get("round", "")), "Q3MP", "the cup winner does not enter UEL Q3")
	var ids: Array = []
	for row in PLDatabase.rows("SELECT id FROM competition WHERE country = 'Austria' ORDER BY id;"):
		ids.append(str(row["id"]))
		assert_ne(_kind(str(row["id"])), "supercup",
			"Austria must not ship a Supercup")
	assert_eq(ids, ["ABL", "AL2", "OFC"], "Austria ships more than its two leagues and one cup")


func test_every_ofb_cup_entrant_enters_round_one_once() -> void:
	var r1 := _members("OFC", "R1")
	assert_eq(r1.size(), 64, "round one is not sixty-four clubs")
	assert_eq(int((_comp_rules("OFC").get("entrants", {}) as Dictionary).get("R1", 0)), 64,
		"the cup seed does not put all sixty-four in round one")
	var by_tier := {"ABL": 0, "AL2": 0, "OFC": 0}
	var seen := {}
	for club_id in r1:
		assert_false(seen.has(club_id), "%s enters the cup twice" % club_id)
		seen[club_id] = true
		var club := _club(str(club_id))
		assert_eq(str(club.get("reserve_of", "")), "", "a reserve side entered the ÖFB-Cup")
		var tier := str(club.get("competition_id", ""))
		by_tier[tier] = int(by_tier.get(tier, 0)) + 1
	assert_eq(by_tier, {"ABL": 12, "AL2": 12, "OFC": 40},
		"the field is not 12 Bundesliga + 12 2. Liga + 40 Regionalliga clubs")


func test_austria_ships_live_real_uefa_entrants() -> void:
	var expected := {
		"LASK": ["UCL", "POCH"], "Sturm Graz": ["UCL", "Q2LP"],
		"Red Bull Salzburg": ["UEL", "Q3MP"], "Austria Wien": ["UECL", "Q2MP"],
		"Rapid Wien": ["UECL", "Q2MP"],
	}
	var seen := 0
	for row in PLDatabase.rows(
			"SELECT c.name, c.stub, c.competition_id AS league, m.competition_id, m.role "
			+ "FROM competition_member m JOIN club c ON c.id = m.member_id WHERE c.country = 'AUT' "
			+ "AND m.competition_id IN ('UCL','UEL','UECL') AND m.role NOT LIKE 'drop:%';"):
		seen += 1
		var name := str(row["name"])
		assert_eq(int(row["stub"]), 0, "an Austrian UEFA entrant is still a stub")
		assert_eq(str(row["league"]), "ABL", "%s does not play in the Bundesliga" % name)
		assert_true(expected.has(name), "unexpected Austrian UEFA entrant %s" % name)
		assert_eq([str(row["competition_id"]), str(row["role"])], expected.get(name, []),
			"%s enters the wrong slot" % name)
	assert_eq(seen, 5, "Austria does not enter five UEFA clubs")


func test_every_austrian_competition_has_its_market_row() -> void:
	var rules := MarketRules.rules()
	var revenue: Dictionary = rules.get("revenue", {})
	var prize: Dictionary = rules.get("prize", {})
	for cid in ["ABL", "AL2"]:
		assert_true((revenue.get("multiplier", {}) as Dictionary).has(cid),
			"%s has no revenue multiplier" % cid)
		assert_true((revenue.get("ticket_price", {}) as Dictionary).has(cid),
			"%s has no ticket price" % cid)
		assert_true((prize.get("pool", {}) as Dictionary).has(cid), "%s has no prize pool" % cid)
	assert_eq(float((revenue.get("multiplier", {}) as Dictionary).get("ABL", 0.0)), 2.1,
		"the Bundesliga revenue multiplier moved")
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("AL2", 0)), 3500000,
		"the 2. Liga prize pool moved")
	assert_true((prize.get("cup", {}) as Dictionary).has("OFC"), "OFC has no cup prize")
