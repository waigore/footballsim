extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_korea_seed")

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


func _competition_of(club_id: String) -> String:
	var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
	return str(club.get("competition_id", ""))


func test_the_seed_ships_k_league_1_and_2() -> void:
	var expected := {"KL1": [12, 198], "KL2": [14, 273]}
	for cid in expected:
		var shape: Array = expected[cid]
		assert_eq(_club_ids(cid).size(), int(shape[0]), "%s has the wrong club count" % cid)
		var rules := _comp_rules(cid)
		assert_eq(str(rules.get("cycle", "")), "korea", "%s lost its Korean cycle" % cid)
		var order: Array = rules.get("tiebreak_order", [])
		assert_eq(order.slice(0, 3), ["points", "gf", "gd"], "%s ranks goals in the wrong order" % cid)
		assert_eq(order.back(), "lots", "%s does not end its ladder on lots" % cid)
		var fixtures := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM fixture WHERE competition_id = ?;", [cid])
		assert_eq(int(fixtures["n"]), int(shape[1]), "%s seeded the wrong fixture count" % cid)
	var kl1 := _comp_rules("KL1")
	assert_eq(int(kl1["split_after"]), 33, "K League 1 does not split after 33 rounds")
	assert_eq(int(kl1["relegation_places"]), 1, "K League 1 does not drop one")
	var kl2 := _comp_rules("KL2")
	assert_eq(int(kl2["matchdays"]), 39, "K League 2 is not 39 rounds")
	assert_eq(int(kl2["promotion_places"]), 1, "K League 2 does not promote one")
	assert_eq(str(kl2["playoff_format"]), "korea_playoff", "K League 2 lost its play-off format")


func test_every_k_league_club_hosts_a_fair_share() -> void:
	var share := {"KL1": [16, 17], "KL2": [19, 20]}
	for cid in share:
		for row in PLDatabase.rows(
				"SELECT home_club_id AS home, COUNT(*) AS n FROM fixture "
				+ "WHERE competition_id = ? GROUP BY home_club_id;",
				[cid]):
			assert_true((share[cid] as Array).has(int(row["n"])),
				"%s hosts %d %s games" % [str(row["home"]), int(row["n"]), cid])


func test_the_korea_cup_seeds_sixty_two() -> void:
	var rules := _comp_rules("KORC")
	assert_eq(str(rules.get("kind", "")), "cup", "the Korea Cup is not a cup")
	assert_eq((rules.get("rounds", []) as Array).size(), 7, "the Korea Cup is not seven rounds")
	assert_eq(_members("KORC", "R1").size(), 36, "round one is not the 36 stubs")
	var second := _members("KORC", "R2")
	assert_eq(second.size(), 14, "round two is not the K League 2 clubs")
	for club_id in second:
		assert_eq(_competition_of(club_id), "KL2", "%s is not a K League 2 club" % club_id)
	var late: Array = _members("KORC", "R3") + _members("KORC", "R16")
	assert_eq(_members("KORC", "R16").size(), 4, "the Korea Cup does not hold four clubs back")
	assert_eq(late.size(), 12, "the K League 1 entry is not twelve clubs")
	for club_id in late:
		assert_eq(_competition_of(club_id), "KL1", "%s is not a K League 1 club" % club_id)


func test_the_korean_market_rows_ship() -> void:
	var rules := MarketRules.rules()
	var reg: Dictionary = rules.get("registration", {})
	var caps: Dictionary = reg.get("matchday_non_eu_cap_by_competition", {})
	assert_eq(int(caps.get("KL1", 0)), 5, "the K League 1 matchday foreign cap moved")
	assert_eq(int(caps.get("KL2", 0)), 4, "the K League 2 matchday foreign cap moved")
	var prize: Dictionary = rules.get("prize", {})
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("KL1", 0)), 8000000,
		"the K League 1 prize pool moved")
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("KL2", 0)), 1500000,
		"the K League 2 prize pool moved")
	assert_eq(int((prize.get("cup", {}) as Dictionary).get("KORC", 0)), 800000,
		"the Korea Cup prize moved")
	assert_true(MarketNationalities.exempt("South Korea", "KOR"), "a Korean player counts as foreign")
	assert_false(MarketNationalities.exempt("Brazil", "KOR"), "a Brazilian is exempt in Korea")
	var windows: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/market_windows.json"))
	var associations: Dictionary = (windows as Dictionary).get("associations", {})
	assert_eq(str((associations.get("KOR", {}) as Dictionary).get("code", "")), "KFA",
		"the KFA has the wrong code")
	assert_eq(LeagueRegions.region_id("South Korea"), "asia_oceania",
		"South Korea is not in Asia-Oceania")
