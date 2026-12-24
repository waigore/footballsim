extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_scotland_seed")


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


func _count(sql: String, args: Array = []) -> int:
	return int(PLDatabase.row(sql, args).get("n", 0))


func _members(cid: String, role: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? AND role = ? "
			+ "AND member_kind = 'club' ORDER BY member_id;", [cid, role]):
		out.append(str(row["member_id"]))
	return out


func _tier_mix(cid: String, role: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT cl.competition_id AS comp, COUNT(*) AS n FROM competition_member m "
			+ "JOIN club cl ON cl.id = m.member_id WHERE m.competition_id = ? AND m.role = ? "
			+ "AND m.member_kind = 'club' GROUP BY 1;", [cid, role]):
		out[str(row["comp"])] = int(row["n"])
	return out


func test_the_seed_ships_the_scottish_four_tiers() -> void:
	for cid in ["SL1", "SL2"]:
		assert_eq(_count("SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
			[cid]), 10, "%s is not ten clubs" % cid)
		var rules := _comp_rules(cid)
		assert_eq(int(rules["clubs"]), 10, "%s rules changed size" % cid)
		assert_eq(int(rules["matchdays"]), 36, "%s is not 36 matchdays" % cid)
		assert_eq(int(rules["promotion_places"]), 1, "%s promotes one directly" % cid)
		assert_eq(int(rules["promotion_playoff_places"]), 3, "%s lost three play-off places" % cid)
		assert_eq(str(rules.get("playoff_format", "")), "scottish_lower_playoff",
			"%s lost the lower play-off bracket" % cid)
		assert_eq(_count("SELECT COUNT(*) AS n FROM fixture WHERE competition_id = ?;", [cid]),
			180, "%s did not seed 180 fixtures" % cid)
		for row in PLDatabase.rows(
				"SELECT home_club_id AS home, COUNT(*) AS n FROM fixture "
				+ "WHERE competition_id = ? GROUP BY home_club_id;", [cid]):
			assert_eq(int(row["n"]), 18, "%s hosts %s %d games" % [cid, str(row["home"]),
				int(row["n"])])
	var sl1 := _comp_rules("SL1")
	assert_eq(int(sl1["relegation_places"]), 1, "League One drops one directly")
	assert_eq(int(sl1["relegation_playoff_places"]), 1, "League One lost its play-off place")
	assert_eq(int(sl1["floor_places"]), 0, "League One should not have a closed floor")
	var sl2 := _comp_rules("SL2")
	assert_eq(int(sl2["floor_places"]), 1, "League Two's closed floor is not one")
	assert_eq(int(sl2["relegation_places"]), 0, "League Two drops a club out of the pyramid")
	var sch := _comp_rules("SCH")
	assert_eq(int(sch["relegation_places"]), 1, "the Championship drops one directly")
	assert_eq(int(sch["relegation_playoff_places"]), 1, "the Championship play-off is not one")
	assert_eq(int(sch["floor_places"]), 0, "the Championship floor is still closed")


func test_every_scottish_league_club_ships_a_full_squad_with_ratings() -> void:
	for row in PLDatabase.rows(
			"SELECT c.id AS club, COUNT(p.id) AS n, "
			+ "SUM(CASE WHEN p.role = 'GK' THEN 1 ELSE 0 END) AS gks, "
			+ "MIN(p.ovr) AS low FROM club c LEFT JOIN player p ON p.club_id = c.id "
			+ "WHERE c.competition_id IN ('SL1', 'SL2') AND c.stub = 0 GROUP BY c.id;"):
		var club := str(row["club"])
		assert_gte(int(row["n"]), 18, "%s ships %d players" % [club, int(row["n"])])
		assert_gte(int(row["gks"]), 2, "%s ships %d keepers" % [club, int(row["gks"])])
		assert_gt(int(row["low"]), 0, "%s ships an unrated player" % club)
	var blank := _count(
		"SELECT COUNT(*) AS n FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id IN ('SL1', 'SL2') AND c.stub = 0 "
		+ "AND (p.subs = '{}' OR TRIM(COALESCE(p.nationality, '')) = '');")
	assert_eq(blank, 0, "a Scottish lower-league player has no card or nationality")


func test_the_lower_tiers_are_scaled_below_the_championship() -> void:
	var means := {}
	var peaks := {}
	for cid in ["SCH", "SL1", "SL2"]:
		var row := PLDatabase.row(
			"SELECT AVG(p.ovr) AS avg_ovr, MAX(p.ovr) AS max_ovr FROM player p "
			+ "JOIN club c ON c.id = p.club_id WHERE c.competition_id = ? AND c.stub = 0;",
			[cid])
		means[cid] = float(row.get("avg_ovr", 0.0))
		peaks[cid] = int(row.get("max_ovr", 0))
	assert_true(means["SCH"] > means["SL1"] and means["SL1"] > means["SL2"],
		"the lower tiers are not rated below the Championship: %s" % str(means))
	assert_true(peaks["SL1"] < peaks["SCH"] and peaks["SL2"] < peaks["SL1"],
		"the lower-tier peaks are not scaled: %s" % str(peaks))


func test_the_cup_pools_use_real_clubs_and_only_tier_five_stubs() -> void:
	var stubs := PLDatabase.rows(
		"SELECT tier FROM club WHERE competition_id = 'SCUP' AND stub = 1;")
	assert_eq(stubs.size(), 10, "the Scottish Cup stub pool is not ten clubs")
	for row in stubs:
		assert_eq(int(row["tier"]), 5, "a Scottish Cup stub is not tier five")
	var scup_r1 := _members("SCUP", "R1")
	var scup_r32 := _members("SCUP", "R32")
	assert_eq(scup_r1.size(), 40, "the Scottish Cup opening round is not forty")
	assert_eq(scup_r32.size(), 12, "the Scottish Cup round of 32 is not twelve")
	assert_eq(_tier_mix("SCUP", "R1"),
		{"SCH": 10, "SCUP": 10, "SL1": 10, "SL2": 10},
		"the Scottish Cup round one pool is not the four agreed tiers")
	assert_eq(_tier_mix("SCUP", "R32"), {"SPL": 12},
		"the Scottish Cup round of 32 is not the twelve Premiership clubs")
	assert_eq(_count("SELECT COUNT(DISTINCT member_id) AS n FROM competition_member "
		+ "WHERE competition_id = 'SCUP' AND member_kind = 'club';"), 52,
		"the Scottish Cup field holds fifty-two distinct clubs")
	var slc_r1 := _members("SLC", "R1")
	var slc_r16 := _members("SLC", "R16")
	assert_eq(slc_r1.size(), 22, "the League Cup opening round is not twenty-two")
	assert_eq(slc_r16.size(), 5, "the League Cup byes are not five")
	assert_eq(_tier_mix("SLC", "R1"), {"SCH": 10, "SL1": 5, "SPL": 7},
		"the League Cup opening round is not the agreed real-club mix")
	assert_eq(_tier_mix("SLC", "R16"), {"SPL": 5},
		"the League Cup byes are not five Premiership clubs")
	var slc_stubs := _count(
		"SELECT COUNT(*) AS n FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE m.competition_id = 'SLC' AND m.member_kind = 'club' AND c.stub = 1;")
	assert_eq(slc_stubs, 0, "a cup stub entered the Scottish League Cup")


func test_no_club_is_duplicated_across_the_scottish_tiers_and_cup() -> void:
	var duplicated := _count(
		"SELECT COUNT(*) AS n FROM (SELECT c.id FROM club c WHERE c.competition_id IN "
		+ "('SPL', 'SCH', 'SL1', 'SL2') OR (c.competition_id = 'SCUP' AND c.stub = 1) "
		+ "GROUP BY c.id HAVING COUNT(*) > 1);")
	assert_eq(duplicated, 0, "a club is duplicated across the Scottish pyramid and cup")
	var names := _count(
		"SELECT COUNT(*) AS n FROM (SELECT c.name FROM club c WHERE c.competition_id IN "
		+ "('SPL', 'SCH', 'SL1', 'SL2') OR (c.competition_id = 'SCUP' AND c.stub = 1) "
		+ "GROUP BY c.name HAVING COUNT(*) > 1);")
	assert_eq(names, 0, "a Scottish club name appears twice")


func test_the_scottish_market_rows_match_the_agreed_values() -> void:
	var parsed: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/market_rules.json"))
	assert_true(parsed is Dictionary, "the market rules did not parse")
	var rules: Dictionary = parsed
	var revenue: Dictionary = rules.get("revenue", {})
	var prize: Dictionary = rules.get("prize", {})
	var multipliers: Dictionary = revenue.get("multiplier", {})
	var tickets: Dictionary = revenue.get("ticket_price", {})
	var pools: Dictionary = prize.get("pool", {})
	assert_almost_eq(float(multipliers.get("SL1", -1.0)), 0.95, 0.001,
		"League One's revenue multiplier drifted")
	assert_almost_eq(float(multipliers.get("SL2", -1.0)), 0.85, 0.001,
		"League Two's revenue multiplier drifted")
	assert_eq(int(tickets.get("SL1", -1)), 10, "League One's ticket price drifted")
	assert_eq(int(tickets.get("SL2", -1)), 8, "League Two's ticket price drifted")
	assert_eq(int(pools.get("SL1", -1)), 1500000, "League One's prize pool drifted")
	assert_eq(int(pools.get("SL2", -1)), 1000000, "League Two's prize pool drifted")
	assert_true((prize.get("cup", {}) as Dictionary).has("SCUP"), "SCUP has no cup prize")
	assert_true((prize.get("cup", {}) as Dictionary).has("SLC"), "SLC has no cup prize")
