extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_italian_seed")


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


func _names(ids: Array) -> Array:
	var out: Array = []
	for club_id in ids:
		out.append(str(PLDatabase.row("SELECT name FROM club WHERE id = ?;",
			[str(club_id)]).get("name", "")))
	out.sort()
	return out


func _active_ids(cid: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY name;", [cid]):
		out.append(str(row["id"]))
	return out


func _mean_ovr(cid: String) -> float:
	return float(PLDatabase.row(
		"SELECT AVG(p.ovr) AS avg_ovr FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = ? AND c.stub = 0;", [cid]).get("avg_ovr", 0.0))


func test_the_seed_ships_the_italian_four_tiers() -> void:
	var sc3 := _comp_rules("SC3")
	var sd := _comp_rules("SD")
	assert_eq(_count("SELECT COUNT(*) AS n FROM competition WHERE id = 'SC3';"), 1,
		"the seed carries no Serie C")
	assert_eq(_count("SELECT COUNT(*) AS n FROM competition WHERE id = 'SD';"), 1,
		"the seed carries no Serie D")
	assert_eq(int(sc3["clubs"]), 20, "Serie C is not 20 clubs per group")
	assert_eq(int(sc3["groups"]), 3, "Serie C is not three groups")
	assert_eq(int(sc3["matchdays"]), 38, "Serie C is not 38 matchdays")
	assert_eq(int(sc3["promotion_places"]), 1, "Serie C promotes one per group")
	assert_eq(int(sc3["promotion_playoff_places"]), 4, "Serie C lost its four play-off seeds")
	assert_eq(int(sc3["relegation_places"]), 1, "Serie C drops one per group")
	assert_eq(int(sc3["playout_places"]), 4, "Serie C lost its four play-out places")
	assert_eq(str(sc3["playoff_format"]), "serie_c_twelve", "Serie C is not serie_c_twelve")
	assert_eq(int(sd["clubs"]), 18, "Serie D is not 18 clubs per group")
	assert_eq(int(sd["groups"]), 9, "Serie D is not nine groups")
	assert_eq(int(sd["matchdays"]), 34, "Serie D is not 34 matchdays")
	assert_eq(int(sd["promotion_places"]), 1, "Serie D promotes one per group")
	assert_eq(int(sd["floor_places"]), 2, "Serie D's closed floor is not two")
	assert_eq(int(sd["relegation_places"]), 0, "Serie D drops a club out of the pyramid")
	assert_eq(str(sd["playoff_format"]), "", "Serie D should not carry a bracket")


func test_the_italian_lower_groups_and_fixtures_match_the_design() -> void:
	for spec in [["SC3", 60, 1140, 38, 19, ["Group A", "Group B", "Group C"]],
			["SD", 162, 2754, 34, 17, ["Group A", "Group B", "Group C", "Group D",
				"Group E", "Group F", "Group G", "Group H", "Group I"]]]:
		var cid := str(spec[0])
		var size := int(spec[1])
		var fixtures := int(spec[2])
		var plays := int(spec[3])
		var hosts := int(spec[4])
		var zones: Array = spec[5]
		assert_eq(_count("SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
			[cid]), size, "%s shipped the wrong active club count" % cid)
		assert_eq(_count("SELECT COUNT(*) AS n FROM fixture WHERE competition_id = ?;", [cid]),
			fixtures, "%s did not seed its full calendar" % cid)
		assert_eq(_count("SELECT COUNT(*) AS n FROM table_row WHERE competition_id = ?;", [cid]),
			size, "%s table is the wrong size" % cid)
		var zone_counts := {}
		for row in PLDatabase.rows(
				"SELECT zone, COUNT(*) AS n FROM club_zone WHERE competition_id = ? GROUP BY zone;",
				[cid]):
			zone_counts[str(row["zone"])] = int(row["n"])
		for zone in zones:
			assert_eq(int(zone_counts.get(str(zone), 0)), size / zones.size(),
				"%s %s group count is wrong" % [cid, str(zone)])
		for row in PLDatabase.rows(
				"SELECT home_club_id AS home, COUNT(*) AS n FROM fixture "
				+ "WHERE competition_id = ? GROUP BY home_club_id;", [cid]):
			assert_eq(int(row["n"]), hosts, "%s hosts %s %d games" % [cid, str(row["home"]),
				int(row["n"])])
		for club_id in _active_ids(cid):
			var appearances := _count(
				"SELECT COUNT(*) AS n FROM fixture WHERE competition_id = ? "
				+ "AND (home_club_id = ? OR away_club_id = ?);", [cid, str(club_id), str(club_id)])
			assert_eq(appearances, plays, "%s plays the wrong number of games" % str(club_id))
		for club_id in _active_ids(cid):
			var region_row := PLDatabase.row("SELECT region FROM club WHERE id = ?;", [str(club_id)])
			assert_true(str(region_row.get("region", "")) in [
				"ITA-NW", "ITA-LOM", "ITA-NE", "ITA-EMI", "ITA-CEN",
				"ITA-LAZ", "ITA-SUD", "ITA-CAL", "ITA-ISL"],
				"%s carries no Italian region tag" % str(club_id))


func test_the_italian_groups_follow_the_regional_order() -> void:
	var sd_groups := [
		["Group A", "ITA-NW"], ["Group B", "ITA-LOM"], ["Group C", "ITA-NE"],
		["Group D", "ITA-EMI"], ["Group E", "ITA-CEN"], ["Group F", "ITA-LAZ"],
		["Group G", "ITA-SUD"], ["Group H", "ITA-CAL"], ["Group I", "ITA-ISL"],
	]
	for pair in sd_groups:
		var group := str(pair[0])
		var region := str(pair[1])
		var zones: Array = []
		for row in PLDatabase.rows(
				"SELECT c.region AS region FROM club_zone z JOIN club c ON c.id = z.club_id "
				+ "WHERE z.competition_id = 'SD' AND z.zone = ?;", [group]):
			zones.append(str(row["region"]))
		assert_eq(zones.size(), 18, "SD %s is not eighteen clubs" % group)
		for zone_region in zones:
			assert_eq(str(zone_region), region, "SD %s mixes another region" % group)
	var sc3_groups := {
		"Group A": ["ITA-NW", "ITA-LOM", "ITA-NE", "ITA-EMI"],
		"Group B": ["ITA-CEN", "ITA-LAZ"],
		"Group C": ["ITA-SUD", "ITA-CAL", "ITA-ISL"],
	}
	for group in sc3_groups.keys():
		var seen := 0
		for row in PLDatabase.rows(
				"SELECT c.region AS region FROM club_zone z JOIN club c ON c.id = z.club_id "
				+ "WHERE z.competition_id = 'SC3' AND z.zone = ?;", [str(group)]):
			seen += 1
			assert_true((sc3_groups[group] as Array).has(str(row["region"])),
				"SC3 %s holds a club outside its regional block" % str(group))
		assert_eq(seen, 20, "SC3 %s is not twenty clubs" % str(group))


func test_every_italian_lower_club_ships_a_full_squad_with_ratings() -> void:
	for row in PLDatabase.rows(
			"SELECT c.id AS club, COUNT(p.id) AS n, "
			+ "SUM(CASE WHEN p.role = 'GK' THEN 1 ELSE 0 END) AS gks, "
			+ "MIN(p.ovr) AS low FROM club c LEFT JOIN player p ON p.club_id = c.id "
			+ "WHERE c.competition_id IN ('SC3', 'SD') AND c.stub = 0 GROUP BY c.id;"):
		var club := str(row["club"])
		assert_gte(int(row["n"]), 18, "%s ships %d players" % [club, int(row["n"])])
		assert_gte(int(row["gks"]), 2, "%s ships %d keepers" % [club, int(row["gks"])])
		assert_gt(int(row["low"]), 0, "%s ships an unrated player" % club)
	var blank := _count(
		"SELECT COUNT(*) AS n FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id IN ('SC3', 'SD') AND c.stub = 0 "
		+ "AND (p.subs = '{}' OR TRIM(COALESCE(p.nationality, '')) = '');")
	assert_eq(blank, 0, "an Italian lower-league player has no card or nationality")


func test_the_italian_lower_tiers_are_scaled_below_serie_b() -> void:
	var sb := _mean_ovr("SB")
	var sc3 := _mean_ovr("SC3")
	var sd := _mean_ovr("SD")
	assert_true(sb > sc3 and sc3 > sd,
		"the Italian lower tiers are not rated below Serie B: SB %.1f SC3 %.1f SD %.1f" % [
			sb, sc3, sd])


func test_the_u23_sides_link_to_their_serie_a_parents() -> void:
	var parents := {
		"JNG": ["Juventus Next Gen", "ITA-JUV1"],
		"ATU": ["Atalanta U23", "ITA-ATA1"],
		"MIF": ["Milan Futuro", "ITA-MIL1"],
		"INU": ["Inter U23", "ITA-INT1"],
	}
	for abbr in parents.keys():
		var row := PLDatabase.row(
			"SELECT id, name, reserve_of, competition_id FROM club "
			+ "WHERE competition_id = 'SC3' AND abbr = ? AND stub = 0;", [str(abbr)])
		assert_false(row.is_empty(), "SC3 ships no %s side" % str(abbr))
		assert_eq(str(row["name"]), str(parents[abbr][0]),
			"%s is named %s" % [str(abbr), str(row["name"])])
		assert_eq(str(row["reserve_of"]), str(parents[abbr][1]),
			"%s does not link its Serie A parent" % str(abbr))
		var parent := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
			[str(parents[abbr][1])])
		assert_eq(str(parent.get("competition_id", "")), "SA",
			"%s parent is not in Serie A" % str(abbr))
	assert_eq(_count(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = 'SC3' "
		+ "AND stub = 0 AND reserve_of <> '';"), 4, "SC3 ships another filial side")
	assert_eq(_count(
		"SELECT COUNT(*) AS n FROM club c JOIN club p ON p.id = c.reserve_of "
		+ "WHERE c.competition_id = 'SC3' AND p.competition_id = 'SA';"), 4,
		"an Italian U23 parent is not in Serie A")


func test_the_sd_reserve_stubs_are_inactive() -> void:
	var stubs := PLDatabase.rows(
		"SELECT id, tier, region FROM club WHERE competition_id = 'SD' AND stub = 1;")
	assert_eq(stubs.size(), 4, "SD does not ship four reserve stubs")
	for row in stubs:
		var club_id := str(row["id"])
		assert_eq(int(row["tier"]), 4, "an SD reserve stub is not tier four")
		assert_eq(_count(
			"SELECT COUNT(*) AS n FROM table_row WHERE club_id = ?;", [club_id]), 0,
			"an SD reserve stub sits in the table")
		assert_eq(_count(
			"SELECT COUNT(*) AS n FROM fixture WHERE home_club_id = ? OR away_club_id = ?;",
			[club_id, club_id]), 0, "an SD reserve stub has a fixture")
		assert_eq(_count(
			"SELECT COUNT(*) AS n FROM competition_member WHERE member_id = ?;", [club_id]), 0,
			"an SD reserve stub is a competition member")
	assert_eq(_active_ids("SD").size(), 162,
		"SD active club count includes its reserve stubs")
	assert_eq(_count(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = 'SD' AND stub = 0;"), 162,
		"SD active club count includes its reserve stubs")


func test_the_coppa_italia_preliminary_pool_is_live() -> void:
	assert_eq(_count(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = 'CI' AND stub = 1;"), 0,
		"a Coppa Italia Serie C stub remains")
	var members := _members("CI", "PR")
	assert_eq(members.size(), 8, "the Coppa Italia preliminary round is not eight clubs")
	var names := _names(members)
	for name in ["Catania", "Potenza", "Ravenna", "Union Brescia"]:
		assert_true(names.has(name), "the Coppa Italia lost %s from the preliminary round" % name)
	var series_b := 0
	var series_c := 0
	for club_id in members:
		var club := PLDatabase.row(
			"SELECT name, reserve_of, competition_id FROM club WHERE id = ?;", [str(club_id)])
		assert_eq(str(club.get("reserve_of", "")), "",
			"a reserve side entered the Coppa Italia preliminary round")
		var cid := str(club.get("competition_id", ""))
		if cid == "SB":
			series_b += 1
		elif cid == "SC3":
			series_c += 1
	assert_eq(series_b, 4, "the Coppa Italia preliminary round lost its four Serie B clubs")
	assert_eq(series_c, 4, "the Coppa Italia preliminary round lost its four Serie C clubs")
	assert_eq(_members("CI", "R1").size(), 28, "the Coppa Italia round one is not 28 clubs")
	assert_eq(_members("CI", "R16").size(), 8, "the Coppa Italia round of 16 is not eight clubs")
	assert_eq(_count(
		"SELECT COUNT(DISTINCT member_id) AS n FROM competition_member "
		+ "WHERE competition_id = 'CI' AND member_kind = 'club';"), 44,
		"the Coppa Italia field is not 44 distinct clubs")


func test_the_italian_lower_ids_and_names_are_unique() -> void:
	var ids := _active_ids("SC3") + _active_ids("SD")
	assert_eq(ids.size(), 222, "the Italian lower tiers do not ship 222 active clubs")
	var unique := {}
	for club_id in ids:
		unique[str(club_id)] = true
		assert_true(str(club_id).begins_with("ITA-"), "%s does not carry its country" % club_id)
	assert_eq(unique.size(), ids.size(), "an Italian lower club id collides")
	var names := {}
	for row in PLDatabase.rows(
			"SELECT name FROM club WHERE competition_id IN ('SA', 'SB', 'SC3', 'SD') "
			+ "AND stub = 0;"):
		var name := str(row["name"])
		assert_false(names.has(name), "%s appears twice across the Italian pyramid" % name)
		names[name] = true
	assert_eq(names.size(), 262, "the Italian pyramid does not hold 262 active clubs")


func test_the_italian_market_rows_match_the_agreed_values() -> void:
	var parsed: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/market_rules.json"))
	assert_true(parsed is Dictionary, "the market rules did not parse")
	var rules: Dictionary = parsed
	var revenue: Dictionary = rules.get("revenue", {})
	var prize: Dictionary = rules.get("prize", {})
	var multipliers: Dictionary = revenue.get("multiplier", {})
	var tickets: Dictionary = revenue.get("ticket_price", {})
	var pools: Dictionary = prize.get("pool", {})
	for cid in ["SC3", "SD"]:
		assert_almost_eq(float(multipliers.get(cid, -1.0)), 1.0, 0.001,
			"%s revenue multiplier drifted" % cid)
		assert_eq(int(tickets.get(cid, -1)), 14, "%s ticket price drifted" % cid)
		assert_eq(int(pools.get(cid, -1)), 4000000, "%s prize pool drifted" % cid)
