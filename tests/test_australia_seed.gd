extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_australia_seed")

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


func test_the_seed_ships_a_closed_twelve_club_a_league() -> void:
	var clubs := _club_ids("ALM")
	assert_eq(clubs.size(), 12, "the A-League Men is not twelve clubs")
	var rules := _comp_rules("ALM")
	assert_eq(int(rules["clubs"]), 12, "A-League rules changed size")
	assert_eq(int(rules["matchdays"]), 26, "the A-League is not 26 rounds")
	assert_true(bool(rules.get("closed", false)), "the A-League is not closed")
	assert_eq(str(rules.get("cycle", "")), "australia", "the A-League lost its cycle")
	for key in ["promotion_places", "relegation_places", "promotion_playoff_places",
			"relegation_playoff_places", "floor_places"]:
		assert_eq(int(rules.get(key, 0)), 0, "the closed A-League declares %s" % key)
	assert_eq((rules.get("tiebreak_order", []) as Array).size(), 12,
		"the A-League ladder is not twelve tiebreak steps")
	var fixtures := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM fixture WHERE competition_id = 'ALM';")
	assert_eq(int(fixtures["n"]), 156, "the A-League did not seed 156 fixtures")
	var nz := PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = 'ALM' AND country = 'NZL';")
	assert_eq(nz.size(), 2, "Wellington Phoenix and Auckland FC are not New Zealand clubs")


func test_the_finals_block_is_the_six_club_series() -> void:
	var finals: Dictionary = _comp_rules("ALM").get("finals", {})
	assert_eq(int(finals.get("qualifiers", 0)), 6, "the finals do not take six clubs")
	assert_false(bool(finals.get("away_goals", true)), "the finals use away goals")
	var rounds: Array = finals.get("rounds", [])
	var stages: Array = []
	for rnd in rounds:
		stages.append([str((rnd as Dictionary)["stage"]), int((rnd as Dictionary)["legs"])])
	assert_eq(stages, [["FINALS_EF", 1], ["FINALS_SF", 2], ["FINALS_GF", 1]],
		"the finals are not EF, two-leg SF and a grand final")
	var template := LeagueRulesTemplates.template("ALM")
	assert_eq(GeometryPyramidScopes.closed_rule_breaches("ALM", template), [],
		"the shipped A-League breaks the closed-league geometry")
	assert_eq(GeometryPyramidScopes.closed_rule_breaches("ALM", _comp_rules("ALM")), [],
		"the seeded A-League rules break the closed-league geometry")
	var drifted := template.duplicate(true)
	drifted["relegation_places"] = 1
	(drifted["finals"] as Dictionary)["qualifiers"] = 4
	var found := GeometryPyramidScopes.closed_rule_breaches("ALM", drifted)
	assert_eq(found.size(), 2, "a drifted closed league was not caught twice")
	assert_eq(str((found[0] as Dictionary)["id"]), SeasonGeometryConstraints.ID_CLOSED,
		"the drift reported another predicate")
	var reshaped := template.duplicate(true)
	var series: Array = (reshaped["finals"] as Dictionary)["rounds"]
	(series[0] as Dictionary)["pairs"] = [[3, 5], [4, 6]]
	assert_eq(GeometryPyramidScopes.closed_rule_breaches("ALM", reshaped).size(), 1,
		"a reshuffled elimination final was not caught")
	(series[0] as Dictionary)["pairs"] = [[3]]
	assert_eq(GeometryPyramidScopes.closed_rule_breaches("ALM", reshaped).size(), 1,
		"a broken pair was not caught")
	series.pop_back()
	assert_eq(GeometryPyramidScopes.closed_rule_breaches("ALM", reshaped).size(), 1,
		"a two-round series was not caught")
	(reshaped["finals"] as Dictionary)["rounds"] = [{"stage": "FINALS_SF", "legs": 1},
		{"stage": "FINALS_SF", "legs": 2}, {"stage": "FINALS_GF", "legs": 1}]
	assert_eq(GeometryPyramidScopes.closed_rule_breaches("ALM", reshaped).size(), 1,
		"a renamed opening round was not caught")
	assert_eq(GeometryPyramidScopes.closed_rule_breaches("PL", {"closed": false}), [],
		"an open league was checked as closed")
	assert_eq(GeometryPyramidScopes.closed_rule_breaches("PL",
		{"closed": true, "finals": template["finals"]}).size(), 1,
		"a closed league inside a pyramid was not caught")


func test_every_a_league_squad_is_registrable() -> void:
	for club_id in _club_ids("ALM"):
		var row := PLDatabase.row(
			"SELECT COUNT(*) AS n, SUM(CASE WHEN pos = 'GK' THEN 1 ELSE 0 END) AS gk "
			+ "FROM player WHERE club_id = ?;", [club_id])
		assert_gte(int(row["n"]), 18, "%s ships fewer than eighteen players" % club_id)
		assert_gte(int(row["gk"]), 2, "%s ships fewer than two keepers" % club_id)


func test_the_australia_cup_seeds_thirty_two_without_new_zealand() -> void:
	var rules := _comp_rules("AUC")
	assert_eq(str(rules.get("kind", "")), "cup", "the Australia Cup is not a cup")
	var rounds: Array = rules.get("rounds", [])
	assert_eq(rounds.size(), 5, "the Australia Cup is not five rounds")
	var final: Dictionary = rounds[rounds.size() - 1]
	assert_eq(str(final.get("host", "")), "neutral", "the final is not neutral")
	var field := _members("AUC", "R32")
	assert_eq(field.size(), 32, "the round of 32 is not thirty-two clubs")
	var alm := 0
	for club_id in field:
		var club := PLDatabase.row("SELECT country, competition_id FROM club WHERE id = ?;",
			[club_id])
		assert_ne(str(club.get("country", "")), "NZL",
			"%s is a New Zealand club in the Australia Cup" % club_id)
		if str(club.get("competition_id", "")) == "ALM":
			alm += 1
	assert_eq(alm, 10, "the ten Australian A-League clubs do not all enter")
	assert_eq(GeometryCupScopes.australia_cup_breaches(), [],
		"the shipped Australia Cup breaks its pool geometry")


func test_the_australian_market_rows_ship() -> void:
	var rules := MarketRules.rules()
	var reg: Dictionary = rules.get("registration", {})
	assert_eq(int((reg.get("visa_cap_by_competition", {}) as Dictionary).get("ALM", 0)), 5,
		"the A-League visa cap moved")
	assert_eq(int((reg.get("salary_cap_by_competition", {}) as Dictionary).get("ALM", 0)),
		1500000, "the A-League salary cap moved")
	assert_eq(int((reg.get("roster_min_by_competition", {}) as Dictionary).get("ALM", 0)), 18,
		"the A-League roster minimum moved")
	var currency: Dictionary = rules.get("currency", {})
	assert_eq(str((currency.get("symbols", {}) as Dictionary).get("AUD", "")), "A$",
		"the Australian dollar has no symbol")
	assert_true(((rules.get("prize", {}) as Dictionary).get("cup", {}) as Dictionary).has("AUC"),
		"the Australia Cup has no prize")
	var windows: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/market_windows.json"))
	var associations: Dictionary = (windows as Dictionary).get("associations", {})
	assert_eq(str((associations.get("AUS", {}) as Dictionary).get("code", "")), "FA",
		"Football Australia has the wrong code")
	assert_eq(LeagueRegions.countries_in("asia_oceania"), ["Australia", "Japan", "South Korea"],
		"Asia-Oceania does not hold Australia")
