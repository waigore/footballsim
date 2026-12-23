extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_japan_seed")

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


func test_the_seed_ships_twenty_club_j1_and_j2_leagues() -> void:
	for cid in ["J1L", "J2L"]:
		assert_eq(_club_ids(cid).size(), 20, "%s is not twenty clubs" % cid)
		var rules := _comp_rules(cid)
		assert_eq(int(rules["matchdays"]), 38, "%s is not 38 rounds" % cid)
		assert_eq(str(rules.get("cycle", "")), "europe", "%s lost its August-June cycle" % cid)
		assert_eq(SeasonHemisphere.of(cid), SeasonHemisphere.EUROPE,
			"%s follows the Australian cycle" % cid)
		assert_eq((rules.get("tiebreak_order", []) as Array).back(), "lots",
			"%s does not end its ladder on lots" % cid)
		var fixtures := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM fixture WHERE competition_id = ?;", [cid])
		assert_eq(int(fixtures["n"]), 380, "%s did not seed 380 fixtures" % cid)
	assert_eq(int(_comp_rules("J1L")["relegation_places"]), 3, "J1 does not drop three")
	var j2 := _comp_rules("J2L")
	assert_eq(int(j2["promotion_places"]), 2, "J2 does not promote two")
	assert_eq(int(j2["promotion_playoff_places"]), 4, "J2 play-off is not 3rd to 6th")
	assert_eq(int(j2["floor_places"]), 3, "J2 floor is not three clubs")
	assert_eq(str(j2["playoff_format"]), "japan_playoff", "J2 lost its play-off format")


func test_no_league_fixture_falls_inside_the_winter_break() -> void:
	for cid in ["J1L", "J2L"]:
		var gap: Dictionary = _comp_rules(cid).get("winter_break", {})
		assert_false(gap.is_empty(), "%s has no winter break" % cid)
		var inside := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM fixture WHERE competition_id = ? AND kickoff >= ? "
			+ "AND kickoff <= ?;", [cid, str(gap["from"]), str(gap["to"])])
		assert_eq(int(inside["n"]), 0, "%s plays inside its winter break" % cid)


func test_the_emperors_cup_seeds_sixty_four_in_round_one() -> void:
	var rules := _comp_rules("EMPC")
	assert_eq(str(rules.get("kind", "")), "cup", "the Emperor's Cup is not a cup")
	assert_eq((rules.get("rounds", []) as Array).size(), 6, "the Emperor's Cup is not six rounds")
	var first := _members("EMPC", "R1")
	assert_eq(first.size(), 64, "round one is not all 64 clubs")
	assert_eq(_members("EMPC", "R2").size(), 0, "a club still enters in round two")
	var leagues := {}
	for club_id in first:
		var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
		var cid := str(club.get("competition_id", ""))
		leagues[cid] = int(leagues.get(cid, 0)) + 1
	assert_eq(leagues, {"EMPC": 24, "J1L": 20, "J2L": 20}, "the field is not 24 stubs + J1 + J2")


func test_the_levain_cup_byes_are_j1_clubs() -> void:
	var rules := _comp_rules("LEVC")
	assert_eq(int((rules.get("byes", {}) as Dictionary).get("count", 0)), 4, "the byes moved")
	assert_eq(_members("LEVC", "R1").size(), 56, "the first round is not 56 clubs")
	var byes := _members("LEVC", "R2")
	assert_eq(byes.size(), 4, "the Levain Cup does not take four byes")
	for club_id in byes:
		var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
		assert_eq(str(club.get("competition_id", "")), "J1L", "%s is not a J1 bye" % club_id)


func test_the_japanese_market_rows_ship() -> void:
	var rules := MarketRules.rules()
	var reg: Dictionary = rules.get("registration", {})
	var caps: Dictionary = reg.get("matchday_non_eu_cap_by_competition", {})
	assert_eq(int(caps.get("J1L", 0)), 5, "the J1 matchday foreign cap moved")
	assert_eq(int(caps.get("J2L", 0)), 4, "the J2 matchday foreign cap moved")
	var prize: Dictionary = rules.get("prize", {})
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("J1L", 0)), 20000000,
		"the J1 prize pool moved")
	assert_eq(int((prize.get("cup", {}) as Dictionary).get("EMPC", 0)), 2000000,
		"the Emperor's Cup prize moved")
	assert_true(MarketNationalities.exempt("Thailand", "JPN"), "Thailand is not a partner nation")
	assert_true(MarketNationalities.exempt("Qatar", "JPN"), "Qatar is not a partner nation")
	assert_true(MarketNationalities.exempt("Japan", "JPN"), "a Japanese player counts as foreign")
	assert_false(MarketNationalities.exempt("Brazil", "JPN"), "a Brazilian is exempt in Japan")
	var windows: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/market_windows.json"))
	var associations: Dictionary = (windows as Dictionary).get("associations", {})
	assert_eq(str((associations.get("JPN", {}) as Dictionary).get("code", "")), "JFA",
		"the JFA has the wrong code")
	assert_eq(LeagueRegions.region_id("Japan"), "asia_oceania", "Japan is not in Asia-Oceania")
