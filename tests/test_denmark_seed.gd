extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_denmark_seed")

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


func test_the_seed_ships_the_danish_pair() -> void:
	for cid in ["DSL", "DSL2"]:
		assert_eq(_club_ids(cid).size(), 12, "%s is not twelve clubs" % cid)
		var rules := _comp_rules(cid)
		assert_eq(int(rules["clubs"]), 12, "%s rules changed size" % cid)
		assert_eq(int(rules["matchdays"]), 32, "%s is not 22 + 10 matchdays" % cid)
		assert_eq(int(rules["split_after"]), 22, "%s lost its MD 22 split" % cid)
		var bands: Array = rules.get("split_bands", [])
		assert_eq(bands.size(), 2, "%s split is not two bands" % cid)
		assert_eq(int(bands[0]), 6, "%s top band is not six" % cid)
		assert_eq(int(bands[1]), 6, "%s bottom band is not six" % cid)
		assert_eq(rules.get("tiebreak_order", []),
			["points", "gd", "gf", "away_gf", "name"],
			"%s tiebreak chain moved" % cid)
		var fixtures := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM fixture WHERE competition_id = ?;", [cid])
		assert_eq(int(fixtures["n"]), 132, "%s did not seed 132 fixtures" % cid)
		for row in PLDatabase.rows(
				"SELECT home_club_id AS home, COUNT(*) AS n FROM fixture "
				+ "WHERE competition_id = ? GROUP BY home_club_id;", [cid]):
			assert_eq(int(row["n"]), 11, "%s hosts %s %d games" % [
				cid, str(row["home"]), int(row["n"])])
	var dsl := _comp_rules("DSL")
	assert_eq(int(dsl["relegation_places"]), 2, "the Superliga drops two directly")
	var dsl2 := _comp_rules("DSL2")
	assert_eq(int(dsl2["promotion_places"]), 2, "Betinia Liga promotes two directly")
	assert_eq(int(dsl2["floor_places"]), 2, "Betinia Liga's closed floor is not two")


func test_every_danish_league_club_ships_a_full_squad_with_ratings() -> void:
	for row in PLDatabase.rows(
			"SELECT c.id AS club, COUNT(p.id) AS n, "
			+ "SUM(CASE WHEN p.role = 'GK' THEN 1 ELSE 0 END) AS gks, "
			+ "MIN(p.ovr) AS low FROM club c LEFT JOIN player p ON p.club_id = c.id "
			+ "WHERE c.competition_id IN ('DSL', 'DSL2') AND c.stub = 0 GROUP BY c.id;"):
		var club := str(row["club"])
		assert_gte(int(row["n"]), 18, "%s ships %d players" % [club, int(row["n"])])
		assert_gte(int(row["gks"]), 2, "%s ships %d keepers" % [club, int(row["gks"])])
		assert_gt(int(row["low"]), 0, "%s ships an unrated player" % club)
	var blank := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id IN ('DSL', 'DSL2') AND c.stub = 0 "
		+ "AND (p.subs = '{}' OR TRIM(COALESCE(p.nationality, '')) = '');")
	assert_eq(int(blank["n"]), 0, "a Danish league player has no card or nationality")


func test_the_dbu_pokalen_seeds_fifty_eight_clubs() -> void:
	var rules := _comp_rules("DBP")
	assert_eq(str(rules.get("kind", "")), "cup", "DBU Pokalen is not a cup")
	var rounds: Array = rules.get("rounds", [])
	var want := ["R1", "R2", "R16", "QF", "SF", "F"]
	assert_eq(rounds.size(), want.size(), "DBU Pokalen is not six rounds")
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), want[i], "DBU Pokalen round order moved")
	for rid in ["R1", "R2", "R16"]:
		var rnd: Dictionary = rules["rounds"][want.find(rid)]
		assert_eq(int(rnd["legs"]), 1, "DBU Pokalen %s is not single leg" % rid)
		assert_eq(str(rnd["host"]), "lower", "DBU Pokalen %s does not host lower" % rid)
	for rid in ["QF", "SF"]:
		var rnd: Dictionary = rules["rounds"][want.find(rid)]
		assert_eq(int(rnd["legs"]), 2, "DBU Pokalen %s is not two-legged" % rid)
		assert_eq(str(rnd["host"]), "draw", "DBU Pokalen %s does not host by draw" % rid)
		assert_ne(str(rnd.get("second_leg", "")), "", "DBU Pokalen %s lost leg two" % rid)
	var final: Dictionary = rounds[want.size() - 1]
	assert_eq(str(final["host"]), "neutral", "DBU Pokalen final is not neutral")
	assert_eq(str(final.get("venue", "")), "Parken", "DBU Pokalen final left Parken")
	assert_eq(str(final["date"]), "2027-05-06", "DBU Pokalen final is not on Ascension Day")
	var entrants: Dictionary = rules.get("entrants", {})
	assert_eq(int(entrants.get("R1", 0)), 52, "DBU Pokalen round one pool moved")
	assert_eq(int(entrants.get("R2", 0)), 6, "DBU Pokalen round two pool moved")
	var r1 := _members("DBP", "R1")
	var r2 := _members("DBP", "R2")
	assert_eq(r1.size(), 52, "round one is not fifty-two clubs")
	assert_eq(r2.size(), 6, "round two is not six clubs")
	assert_eq(r1.size() + r2.size(), 58, "DBU Pokalen is not fifty-eight clubs")
	var seen := {}
	for cid in r1 + r2:
		assert_false(seen.has(cid), "%s enters the DBU Pokalen twice" % cid)
		seen[cid] = true
	for cid in r2:
		var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [cid])
		assert_eq(str(club.get("competition_id", "")), "DSL", "%s is not a Superliga club" % cid)
	var by_tier := {"DSL": 0, "DSL2": 0, "DBP": 0}
	for cid in r1:
		var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [cid])
		var tier := str(club.get("competition_id", ""))
		by_tier[tier] = int(by_tier.get(tier, 0)) + 1
	assert_eq(by_tier, {"DSL": 6, "DSL2": 12, "DBP": 34},
		"round one is not the six bottom Superliga, 12 Betinia and 34 stubs")
	var ids: Array = []
	for row in PLDatabase.rows("SELECT id FROM competition WHERE country = 'Denmark' ORDER BY id;"):
		ids.append(str(row["id"]))
	assert_eq(ids, ["DBP", "DSL", "DSL2"], "Denmark ships more than its two leagues and one cup")


func test_denmark_ships_real_uefa_entrants_and_keeps_reserve_stubs() -> void:
	var expected := {
		"AGF": ["UCL", "Q2CH"], "Midtjylland": ["UEL", "Q2"],
		"Nordsjælland": ["UECL", "Q2MP"], "Copenhagen": ["UECL", "Q2MP"],
	}
	var seen := 0
	for row in PLDatabase.rows(
			"SELECT c.name, c.stub, c.competition_id AS league, m.competition_id, m.role "
			+ "FROM competition_member m JOIN club c ON c.id = m.member_id WHERE c.country = 'DEN' "
			+ "AND m.competition_id IN ('UCL','UEL','UECL') AND m.role NOT LIKE 'drop:%';"):
		seen += 1
		var name := str(row["name"])
		assert_eq(int(row["stub"]), 0, "a Danish UEFA entrant is still a stub")
		assert_eq(str(row["league"]), "DSL", "%s does not play in the Superliga" % name)
		assert_true(expected.has(name), "unexpected Danish UEFA entrant %s" % name)
		assert_eq([str(row["competition_id"]), str(row["role"])], expected.get(name, []),
			"%s enters the wrong slot" % name)
	assert_eq(seen, 4, "Denmark does not enter four UEFA clubs")
	var reserves := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE id LIKE 'DEN-DENR%' AND stub = 1;")
	assert_gte(int(reserves["n"]), 4, "Denmark lost its DEN-DENR* reserve stubs")


func test_the_danish_market_rows_windows_and_region_ship() -> void:
	var parsed: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/market_rules.json"))
	assert_true(parsed is Dictionary, "the market rules file is not an object")
	var revenue: Dictionary = (parsed as Dictionary).get("revenue", {})
	var prize: Dictionary = (parsed as Dictionary).get("prize", {})
	assert_almost_eq(float((revenue.get("multiplier", {}) as Dictionary).get("DSL", 0.0)),
		1.8, 0.0001, "the Superliga revenue multiplier moved")
	assert_almost_eq(float((revenue.get("multiplier", {}) as Dictionary).get("DSL2", 0.0)),
		0.9, 0.0001, "the Betinia Liga revenue multiplier moved")
	assert_eq(int((revenue.get("ticket_price", {}) as Dictionary).get("DSL", 0)), 17,
		"the Superliga ticket price moved")
	assert_eq(int((revenue.get("ticket_price", {}) as Dictionary).get("DSL2", 0)), 8,
		"the Betinia Liga ticket price moved")
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("DSL", 0)), 16000000,
		"the Superliga prize pool moved")
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("DSL2", 0)), 2000000,
		"the Betinia Liga prize pool moved")
	assert_eq(int((prize.get("cup", {}) as Dictionary).get("DBP", 0)), 1500000,
		"the DBU Pokalen prize moved")
	var windows: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/market_windows.json"))
	var associations: Dictionary = (windows as Dictionary).get("associations", {})
	assert_eq(str((associations.get("DEN", {}) as Dictionary).get("code", "")), "DBU",
		"the DBU has the wrong code")
	var real_by_iso: Dictionary = (windows as Dictionary).get("real", {})
	var real: Array = (real_by_iso.get("DEN", {}) as Dictionary).get("2026-27", [])
	assert_eq(real.size(), 2, "Denmark has no two real windows")
	assert_eq(str(real[0].get("open", "")), "2026-06-15", "the Danish summer opens elsewhere")
	assert_eq(str(real[0].get("close", "")), "2026-09-02", "the Danish summer closes elsewhere")
	assert_eq(str(real[1].get("open", "")), "2027-01-02", "the Danish winter opens elsewhere")
	assert_eq(str(real[1].get("close", "")), "2027-02-02", "the Danish winter closes elsewhere")
	assert_eq(LeagueRegions.region_id("Denmark"), "europe", "Denmark is not in Europe")


func test_the_danish_tiebreak_reads_total_away_goals() -> void:
	var rules := _comp_rules("DSL")
	var rows: Array = [
		{"club_id": "B", "club_name": "B", "points": 10, "gf": 12, "ga": 7, "away_gf": 5},
		{"club_id": "A", "club_name": "A", "points": 10, "gf": 12, "ga": 7, "away_gf": 4},
	]
	var order := LadderTiebreak.sort_table("DSL", rows, rules).map(
		func(row: Dictionary) -> String: return str(row["club_id"]))
	assert_eq(order, ["B", "A"], "total away goals did not split level Danish clubs")


func test_the_danish_europe_entries_read_the_superliga() -> void:
	assert_eq(str(LeagueEuropeEntries.ASSOCIATION_LEAGUE.get("DEN", "")), "DSL",
		"the UEFA entry builder does not read the Superliga for Denmark")


func test_the_danish_play_off_is_registered_for_entries() -> void:
	assert_eq(str(DanishEuropePlayoff.KEY), "europe_playoff_den",
		"the Danish play-off payload key changed")
