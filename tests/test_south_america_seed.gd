extends GdToolsTest


const PAIRS := {
	"Colombia": ["CPA", 20, "CPB", 16],
	"Uruguay": ["URU1", 16, "URU2", 14],
	"Ecuador": ["ECU1", 16, "ECU2", 10],
	"Chile": ["CHI1", 16, "CHI2", 16],
}
const CUPS := {"CCO": "Colombia", "CAU": "Uruguay", "CEC": "Ecuador", "CCH": "Chile"}

var CACHE_DIR := TestScratch.dir("cache_test_south_america_seed")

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


func _tally(cid: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT m.role, c.competition_id AS home FROM competition_member m "
			+ "JOIN club c ON c.id = m.member_id WHERE m.competition_id = ?;", [cid]):
		var key := "%s:%s" % [str(row["role"]), str(row["home"])]
		out[key] = int(out.get(key, 0)) + 1
	return out


func test_each_nation_ships_a_two_tier_calendar_pyramid() -> void:
	for country in PAIRS.keys():
		var pair: Array = PAIRS[country]
		assert_eq(LeagueTiers.chain(str(country)), [pair[0], pair[2]],
			"%s tiers are not registered" % country)
		assert_true(LeagueDirectSwap.tiers().has([pair[0], pair[2]]),
			"%s does not swap directly" % country)
		for i in [0, 2]:
			var cid := str(pair[i])
			var size := int(pair[i + 1])
			assert_eq(_count("SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
				[cid]), size, "%s is not %d clubs" % [cid, size])
			assert_eq(_count("SELECT COUNT(*) AS n FROM fixture WHERE competition_id = ?;", [cid]),
				size * (size - 1), "%s is not a full double round robin" % cid)
			var template := LeagueRulesTemplates.template(cid)
			assert_eq(int(template["clubs"]), size, "%s template changed size" % cid)
			assert_eq(int(template["matchdays"]), (size - 1) * 2, "%s matchdays moved" % cid)
			assert_eq(str(template["calendar_mode"]), "generated", "%s is not generated" % cid)
			assert_true(str(template["season_start"]).begins_with("2026-0"),
				"%s is not a calendar-year league" % cid)
		assert_eq(int(LeagueRulesTemplates.template(str(pair[0]))["relegation_places"]), 2,
			"%s does not drop two" % pair[0])
		assert_eq(int(LeagueRulesTemplates.template(str(pair[2]))["promotion_places"]), 2,
			"%s does not promote two" % pair[2])
		assert_eq(int(LeagueRulesTemplates.template(str(pair[2]))["relegation_places"]), 0,
			"%s floor is not closed" % pair[2])


func test_each_club_carries_its_association_code() -> void:
	var codes := {"Colombia": "COL", "Uruguay": "URU", "Ecuador": "ECU", "Chile": "CHI"}
	for country in PAIRS.keys():
		var pair: Array = PAIRS[country]
		for i in [0, 2]:
			for row in PLDatabase.rows("SELECT id, country FROM club WHERE competition_id = ?;",
					[str(pair[i])]):
				assert_eq(str(row["country"]), str(codes[country]), "%s has the wrong country" % row["id"])
				assert_true(str(row["id"]).begins_with(str(codes[country]) + "-"),
					"%s does not carry its association prefix" % row["id"])


func test_the_four_cups_ship_their_designed_pools() -> void:
	for cid in CUPS.keys():
		assert_eq(LeagueCup.kind(str(cid)), "cup", "%s is not a cup" % cid)
		var europe: Dictionary = _comp_rules(str(cid)).get("europe", {})
		assert_eq(str(europe.get("competition", "")), "LIB", "%s winner does not enter LIB" % cid)
		for row in PLDatabase.rows("SELECT id FROM competition WHERE country = ?;", [CUPS[cid]]):
			assert_ne(LeagueCup.kind(str(row["id"])), "supercup", "%s plays a super cup" % CUPS[cid])
	assert_eq(_tally("CCO"), {"R2:CPA": 20, "R2:CPB": 8, "R1:CPB": 8},
		"Copa Colombia is not the 8 + 28 stagger")
	assert_eq(_tally("CAU"), {"R1:URU1": 16, "R1:URU2": 14, "R1:CAU": 2},
		"Copa AUF Uruguay is not 16 + 14 + 2")
	assert_eq(_tally("CEC"), {"R1:ECU1": 16, "R1:ECU2": 10, "R1:CEC": 6},
		"Copa Ecuador is not 16 + 10 + 6")
	assert_eq(_tally("CCH"), {"R1:CHI1": 16, "R1:CHI2": 16}, "Copa Chile is not 16 + 16")
	for cid in CUPS.keys():
		assert_eq(_count("SELECT COUNT(*) - COUNT(DISTINCT member_id) AS n FROM competition_member "
			+ "WHERE competition_id = ?;", [cid]), 0, "%s enters a club twice" % cid)


func test_continental_entrants_are_real_clubs_for_six_nations() -> void:
	for iso in ["COL", "URU", "ECU", "CHI", "BRA", "ARG"]:
		var rows := PLDatabase.rows(
			"SELECT c.stub FROM competition_member m JOIN club c ON c.id = m.member_id "
			+ "WHERE m.competition_id IN ('LIB', 'SUD') AND c.country = ?;", [iso])
		assert_gte(rows.size(), 6, "%s enters too few CONMEBOL clubs" % iso)
		for row in rows:
			assert_eq(int(row["stub"]), 0, "%s still enters a stub" % iso)
	assert_eq(_count("SELECT COUNT(*) AS n FROM club WHERE stub = 1 AND competition_id IN "
		+ "('LIB', 'SUD') AND country IN ('COL', 'URU', 'ECU', 'CHI');"), 0,
		"stale continental stubs survived for the playable nations")
	for iso in ["BOL", "PAR", "PER", "VEN"]:
		assert_eq(_count("SELECT COUNT(*) AS n FROM club WHERE stub = 1 AND country = ? "
			+ "AND competition_id IN ('LIB', 'SUD');", [iso]), 9,
			"%s lost its nine stubs" % iso)


func test_every_new_competition_has_its_market_row() -> void:
	var rules := MarketRules.rules()
	var revenue: Dictionary = rules.get("revenue", {})
	var prize: Dictionary = rules.get("prize", {})
	for country in PAIRS.keys():
		var pair: Array = PAIRS[country]
		for i in [0, 2]:
			var cid := str(pair[i])
			assert_true((revenue.get("multiplier", {}) as Dictionary).has(cid),
				"%s has no revenue multiplier" % cid)
			assert_true((revenue.get("ticket_price", {}) as Dictionary).has(cid),
				"%s has no ticket price" % cid)
			assert_true((prize.get("pool", {}) as Dictionary).has(cid), "%s has no prize pool" % cid)
			assert_gte(MarketNonEu.matchday_cap(cid), 4, "%s has no foreign matchday cap" % cid)
	for cid in CUPS.keys():
		assert_true((prize.get("cup", {}) as Dictionary).has(cid), "%s has no cup prize" % cid)


func test_mercosur_players_are_not_foreign_in_uruguay() -> void:
	assert_false(MarketEligibility.is_non_eu("Argentina", "URU"), "an Argentine counts as foreign")
	assert_false(MarketEligibility.is_non_eu("Brazil", "URU"), "a Brazilian counts as foreign")
	assert_false(MarketEligibility.is_non_eu("Uruguay", "URU"), "a Uruguayan counts as foreign")
	assert_true(MarketEligibility.is_non_eu("Colombia", "URU"), "a Colombian is domestic in Uruguay")
	assert_true(MarketEligibility.is_non_eu("Argentina", "CHI"), "Mercosur leaked into Chile")
	assert_false(MarketEligibility.is_non_eu("Chile", "CHI"), "a Chilean counts as foreign")
