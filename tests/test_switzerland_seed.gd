extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_switzerland_seed")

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
			"SELECT member_id FROM competition_member WHERE competition_id = ? AND role = ? "
			+ "AND member_kind = 'club';", [cid, role]):
		out.append(str(row["member_id"]))
	return out


func test_the_seed_ships_the_swiss_pair() -> void:
	for cid in ["SSL", "SCL"]:
		var size := 12 if cid == "SSL" else 10
		var matchdays := 38 if cid == "SSL" else 36
		var fixtures := 198 if cid == "SSL" else 180
		assert_eq(_club_ids(cid).size(), size, "%s is not %d clubs" % [cid, size])
		var rules := _comp_rules(cid)
		assert_eq(int(rules["clubs"]), size, "%s rules changed size" % cid)
		assert_eq(int(rules["matchdays"]), matchdays, "%s is not %d matchdays" % [cid, matchdays])
		assert_eq(rules.get("tiebreak_order", []),
			["points", "gd", "gf", "h2h_points", "h2h_gd", "h2h_gf", "h2h_away_games", "name"],
			"%s lost the SFL tiebreak chain" % cid)
		assert_false(bool(rules.get("h2h_both_legs", true)),
			"%s gates head-to-head to both legs" % cid)
		var row := PLDatabase.row(
			"SELECT COUNT(*) AS n, MAX(matchday) AS last FROM fixture WHERE competition_id = ?;",
			[cid])
		assert_eq(int(row["n"]), fixtures, "%s did not seed %d fixtures" % [cid, fixtures])
		var last := int(row["last"])
		assert_eq(last, 33 if cid == "SSL" else 36, "%s seeded past its pre-split matchdays" % cid)
	var ssl := _comp_rules("SSL")
	assert_eq(int(ssl.get("split_after", 0)), 33, "Super League split point moved")
	assert_eq(int(ssl.get("split_size", 0)), 6, "Super League split size moved")
	assert_eq(int(ssl["relegation_places"]), 1, "Super League does not relegate one directly")
	assert_eq(int(ssl["relegation_playoff_places"]), 1, "Super League's Barrage place moved")
	assert_eq(int(ssl["ucl_places"]), 1, "Super League lost its UCL place")
	assert_eq(int(ssl["uecl_places"]), 2, "Super League lost a UECL place")
	var scl := _comp_rules("SCL")
	assert_eq(int(scl["promotion_places"]), 1, "Challenge League does not promote one directly")
	assert_eq(int(scl["promotion_playoff_places"]), 1, "Challenge League's Barrage place moved")
	assert_eq(int(scl["floor_places"]), 1, "Challenge League's closed floor is not one")
	assert_eq(str(scl["playoff_format"]), "swiss_barrage", "Challenge League lost its Barrage format")


func test_every_swiss_league_club_ships_a_full_squad_with_ratings() -> void:
	for row in PLDatabase.rows(
			"SELECT c.id AS club, COUNT(p.id) AS n, "
			+ "SUM(CASE WHEN p.role = 'GK' THEN 1 ELSE 0 END) AS gks, "
			+ "MIN(p.ovr) AS low FROM club c LEFT JOIN player p ON p.club_id = c.id "
			+ "WHERE c.competition_id IN ('SSL', 'SCL') AND c.stub = 0 GROUP BY c.id;"):
		var club := str(row["club"])
		assert_gte(int(row["n"]), 18, "%s ships %d players" % [club, int(row["n"])])
		assert_gte(int(row["gks"]), 2, "%s ships %d keepers" % [club, int(row["gks"])])
		assert_gt(int(row["low"]), 0, "%s ships an unrated player" % club)
	var blank := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id IN ('SSL', 'SCL') AND c.stub = 0 "
		+ "AND (p.subs = '{}' OR TRIM(COALESCE(p.nationality, '')) = '');")
	assert_eq(int(blank["n"]), 0, "a Swiss league player has no card or nationality")
	for row in PLDatabase.rows(
			"SELECT c.id AS club, SUM(CASE WHEN p.ratings_matched = 1 THEN 1 ELSE 0 END) AS matched "
			+ "FROM club c JOIN player p ON p.club_id = c.id "
			+ "WHERE c.competition_id = 'SSL' AND c.stub = 0 GROUP BY c.id;"):
		assert_gte(int(row["matched"]), 18,
			"%s does not carry mapped EA FC 26 cards" % str(row["club"]))


func test_the_swiss_cup_seeds_sixty_four_clubs() -> void:
	var rules := _comp_rules("SC")
	assert_eq(str(rules.get("kind", "")), "cup", "Swiss Cup is not a cup")
	assert_eq(str(rules.get("cycle", "")), "europe", "Swiss Cup left the European cycle")
	var rounds: Array = rules.get("rounds", [])
	var want := ["R1", "R32", "R16", "QF", "SF", "F"]
	assert_eq(rounds.size(), want.size(), "Swiss Cup is not six rounds")
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), want[i],
			"Swiss Cup round order moved")
		assert_eq(int((rounds[i] as Dictionary)["legs"]), 1,
			"Swiss Cup %s is not single leg" % want[i])
		assert_true(bool((rounds[i] as Dictionary).get("extra_time", false)),
			"Swiss Cup %s lost extra time" % want[i])
	for i in range(want.size() - 1):
		assert_eq(str((rounds[i] as Dictionary)["host"]), "lower",
			"Swiss Cup %s does not host lower" % want[i])
	var final: Dictionary = rounds[rounds.size() - 1]
	assert_eq(str(final["host"]), "neutral", "Swiss Cup final is not neutral")
	assert_true(str(final.get("venue", "")).contains("Stadion Wankdorf"),
		"Swiss Cup final left Stadion Wankdorf")
	var entrants: Dictionary = rules.get("entrants", {})
	assert_eq(int(entrants.get("R1", 0)), 64, "Swiss Cup round one pool moved")
	var field := _members("SC", "R1")
	assert_eq(field.size(), 64, "round one is not sixty-four clubs")
	var seen := {}
	var by_tier := {"SSL": 0, "SCL": 0, "SC": 0}
	for cid in field:
		assert_false(seen.has(cid), "%s enters Swiss Cup twice" % cid)
		seen[cid] = true
		var club := PLDatabase.row(
			"SELECT competition_id, country, name FROM club WHERE id = ?;", [cid])
		var tier := str(club.get("competition_id", ""))
		by_tier[tier] = int(by_tier.get(tier, 0)) + 1
		assert_ne(str(club.get("country", "")), "LIE",
			"FC Vaduz entered the Swiss Cup")
		assert_ne(str(club.get("name", "")), "FC Vaduz", "FC Vaduz entered the Swiss Cup")
	assert_eq(by_tier, {"SSL": 12, "SCL": 9, "SC": 43},
		"round one is not the 12 SSL, 9 SCL and 43 stubs")
	var ids: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM competition WHERE country = 'Switzerland' ORDER BY id;"):
		ids.append(str(row["id"]))
	assert_eq(ids, ["SC", "SCL", "SSL"], "Switzerland ships more than its two leagues and one cup")


func test_switzerland_ships_real_uefa_entrants_and_keeps_vaduz_lie() -> void:
	var expected := {
		"FC Thun": ["SUI", "UCL", "Q2CH"],
		"FC St. Gallen 1879": ["SUI", "UEL", "Q2"],
		"FC Lugano": ["SUI", "UECL", "Q2MP"],
		"FC Sion": ["SUI", "UECL", "Q2MP"],
		"FC Vaduz": ["LIE", "UECL", "Q2MP"],
	}
	var seen := 0
	var seen_sui := 0
	var seen_lie := 0
	for row in PLDatabase.rows(
			"SELECT c.id, c.name, c.stub, c.country AS iso, c.competition_id AS league, "
			+ "m.competition_id, m.role FROM competition_member m JOIN club c ON c.id = m.member_id "
			+ "WHERE m.member_kind = 'club' AND c.country IN ('SUI', 'LIE') "
			+ "AND m.competition_id IN ('UCL','UEL','UECL') AND m.role NOT LIKE 'drop:%';"):
		seen += 1
		var name := str(row["name"])
		assert_eq(int(row["stub"]), 0, "%s is still a UEFA stub" % name)
		assert_true(expected.has(name), "unexpected Swiss UEFA entrant %s" % name)
		var got := [str(row["iso"]), str(row["competition_id"]), str(row["role"])]
		assert_eq(got, expected.get(name, []), "%s enters the wrong slot" % name)
		if str(row["iso"]) == "SUI":
			seen_sui += 1
			assert_eq(str(row["league"]), "SSL", "%s does not play in the Super League" % name)
		else:
			seen_lie += 1
			assert_eq(str(row["league"]), "SCL", "FC Vaduz is not in the Challenge League")
	assert_eq(seen_sui, 4, "Switzerland does not enter four UEFA clubs")
	assert_eq(seen_lie, 1, "Liechtenstein does not enter FC Vaduz once")
	assert_eq(seen, 5, "Switzerland and Liechtenstein enter the wrong UEFA club count")
	for stale in ["Thun", "St. Gallen", "Lugano", "Sion", "Vaduz"]:
		var row := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM club WHERE name = ? AND stub = 1;", [stale])
		assert_eq(int(row["n"]), 0, "the %s UEFA stub still ships" % stale)
	var reserves := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE id LIKE 'SUI-SUIR%' AND stub = 1;")
	assert_gte(int(reserves["n"]), 5, "Switzerland lost its SUI-SUIR* reserve stubs")


func test_the_swiss_market_rows_windows_and_region_ship() -> void:
	var rules := MarketRules.rules()
	var revenue: Dictionary = rules.get("revenue", {})
	var prize: Dictionary = rules.get("prize", {})
	assert_almost_eq(float((revenue.get("multiplier", {}) as Dictionary).get("SSL", 0.0)),
		2.1, 0.0001, "the Super League revenue multiplier moved")
	assert_almost_eq(float((revenue.get("multiplier", {}) as Dictionary).get("SCL", 0.0)),
		1.05, 0.0001, "the Challenge League revenue multiplier moved")
	assert_eq(int((revenue.get("ticket_price", {}) as Dictionary).get("SSL", 0)), 22,
		"the Super League ticket price moved")
	assert_eq(int((revenue.get("ticket_price", {}) as Dictionary).get("SCL", 0)), 10,
		"the Challenge League ticket price moved")
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("SSL", 0)), 20000000,
		"the Super League prize pool moved")
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("SCL", 0)), 3000000,
		"the Challenge League prize pool moved")
	assert_eq(int((prize.get("cup", {}) as Dictionary).get("SC", 0)), 2500000,
		"the Swiss Cup prize moved")
	var windows: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/market_windows.json"))
	var associations: Dictionary = (windows as Dictionary).get("associations", {})
	assert_eq(str((associations.get("SUI", {}) as Dictionary).get("code", "")), "SFV",
		"the SFV has the wrong code")
	var real_by_iso: Dictionary = (windows as Dictionary).get("real", {})
	var real: Array = (real_by_iso.get("SUI", {}) as Dictionary).get("2026-27", [])
	assert_eq(real.size(), 2, "Switzerland has no two real windows")
	assert_eq(str(real[0].get("open", "")), "2026-07-01", "the Swiss summer opens elsewhere")
	assert_eq(str(real[0].get("close", "")), "2026-09-08", "the Swiss summer closes elsewhere")
	assert_eq(str(real[1].get("open", "")), "2027-01-15", "the Swiss winter opens elsewhere")
	assert_eq(str(real[1].get("close", "")), "2027-02-15", "the Swiss winter closes elsewhere")
	assert_eq(LeagueRegions.region_id("Switzerland"), "europe", "Switzerland is not in Europe")
	assert_eq(LeagueRegions.countries_in("europe").has("Switzerland"), true,
		"Switzerland is not in the authored Europe order")
	assert_eq(LeagueTiers.chain("Switzerland"), ["SSL", "SCL"], "the Swiss chain is wrong")
	var ssl := LeagueRules.template("SSL")
	assert_eq(int(ssl.get("split_after", 0)), 33, "the Super League template lost its MD 33 split")
	assert_eq(int(ssl.get("split_size", 0)), 6, "the Super League template is not two bands of six")
	assert_eq(ssl.get("tiebreak_order", []),
		["points", "gd", "gf", "h2h_points", "h2h_gd", "h2h_gf", "h2h_away_games", "name"],
		"the Super League template tiebreak chain moved")
	var scl := LeagueRules.template("SCL")
	assert_eq(str(scl.get("playoff_format", "")), "swiss_barrage",
		"the Challenge League template lost its Barrage")
	assert_eq(int(scl.get("floor_places", 0)), 1,
		"the Challenge League template lost its closed floor")
