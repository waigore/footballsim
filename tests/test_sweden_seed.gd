extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_sweden_seed")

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


func test_the_seed_ships_the_swedish_pair() -> void:
	for cid in ["ASV", "SUP"]:
		assert_eq(_club_ids(cid).size(), 16, "%s is not sixteen clubs" % cid)
		var rules := _comp_rules(cid)
		assert_eq(int(rules["clubs"]), 16, "%s rules changed size" % cid)
		assert_eq(int(rules["matchdays"]), 30, "%s is not 30 matchdays" % cid)
		assert_true(bool(rules.get("h2h_tiebreak", false)), "%s lost head-to-head" % cid)
		assert_true(bool(rules.get("gd_gf_before_h2h", false)),
			"%s does not rank GD and GF before head-to-head" % cid)
		var fixtures := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM fixture WHERE competition_id = ?;", [cid])
		assert_eq(int(fixtures["n"]), 240, "%s did not seed 240 fixtures" % cid)
		for row in PLDatabase.rows(
				"SELECT home_club_id AS home, COUNT(*) AS n FROM fixture "
				+ "WHERE competition_id = ? GROUP BY home_club_id;", [cid]):
			assert_eq(int(row["n"]), 15, "%s hosts %s %d games" % [
				cid, str(row["home"]), int(row["n"])])
	var asv := _comp_rules("ASV")
	assert_eq(int(asv["relegation_places"]), 2, "Allsvenskan does not relegate two directly")
	assert_eq(int(asv["relegation_playoff_places"]), 1, "Allsvenskan's play-off place moved")
	var sup := _comp_rules("SUP")
	assert_eq(int(sup["promotion_places"]), 2, "Superettan does not promote two directly")
	assert_eq(int(sup["floor_places"]), 2, "Superettan's closed floor is not two")
	assert_eq(str(sup["playoff_format"]), "sweden_playoff", "Superettan lost its play-off format")


func test_every_swedish_league_club_ships_a_full_squad_with_ratings() -> void:
	for row in PLDatabase.rows(
			"SELECT c.id AS club, COUNT(p.id) AS n, "
			+ "SUM(CASE WHEN p.role = 'GK' THEN 1 ELSE 0 END) AS gks, "
			+ "MIN(p.ovr) AS low FROM club c LEFT JOIN player p ON p.club_id = c.id "
			+ "WHERE c.competition_id IN ('ASV', 'SUP') AND c.stub = 0 GROUP BY c.id;"):
		var club := str(row["club"])
		assert_gte(int(row["n"]), 18, "%s ships %d players" % [club, int(row["n"])])
		assert_gte(int(row["gks"]), 2, "%s ships %d keepers" % [club, int(row["gks"])])
		assert_gt(int(row["low"]), 0, "%s ships an unrated player" % club)
	var blank := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id IN ('ASV', 'SUP') AND c.stub = 0 "
		+ "AND (p.subs = '{}' OR TRIM(COALESCE(p.nationality, '')) = '');")
	assert_eq(int(blank["n"]), 0, "a Swedish league player has no card or nationality")


func test_the_svenska_cupen_seeds_sixty_four_clubs() -> void:
	var rules := _comp_rules("SVC")
	assert_eq(str(rules.get("kind", "")), "cup", "Svenska Cupen is not a cup")
	assert_eq(str(rules.get("cycle", "")), "europe", "Svenska Cupen left the European cycle")
	var rounds: Array = rules.get("rounds", [])
	var want := ["R1", "R32", "R16", "QF", "SF", "F"]
	assert_eq(rounds.size(), want.size(), "Svenska Cupen is not six rounds")
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), want[i],
			"Svenska Cupen round order moved")
		assert_eq(int((rounds[i] as Dictionary)["legs"]), 1,
			"Svenska Cupen %s is not single leg" % want[i])
		assert_true(bool((rounds[i] as Dictionary).get("extra_time", false)),
			"Svenska Cupen %s lost extra time" % want[i])
	for i in range(want.size() - 1):
		assert_eq(str((rounds[i] as Dictionary)["host"]), "lower",
			"Svenska Cupen %s does not host lower" % want[i])
	var final: Dictionary = rounds[rounds.size() - 1]
	assert_eq(str(final["host"]), "neutral", "Svenska Cupen final is not neutral")
	assert_true(str(final.get("venue", "")).contains("Strawberry Arena"),
		"Svenska Cupen final left Strawberry Arena")
	var entrants: Dictionary = rules.get("entrants", {})
	assert_eq(int(entrants.get("R1", 0)), 64, "Svenska Cupen round one pool moved")
	var field := _members("SVC", "R1")
	assert_eq(field.size(), 64, "round one is not sixty-four clubs")
	var seen := {}
	var by_tier := {"ASV": 0, "SUP": 0, "SVC": 0}
	for cid in field:
		assert_false(seen.has(cid), "%s enters Svenska Cupen twice" % cid)
		seen[cid] = true
		var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [cid])
		var tier := str(club.get("competition_id", ""))
		by_tier[tier] = int(by_tier.get(tier, 0)) + 1
	assert_eq(by_tier, {"ASV": 16, "SUP": 16, "SVC": 32},
		"round one is not the 16 Allsvenskan, 16 Superettan and 32 stubs")
	var ids: Array = []
	for row in PLDatabase.rows("SELECT id FROM competition WHERE country = 'Sweden' ORDER BY id;"):
		ids.append(str(row["id"]))
	assert_eq(ids, ["ASV", "SUP", "SVC"], "Sweden ships more than its two leagues and one cup")


func test_sweden_ships_real_uefa_entrants_in_rank_twenty_slots() -> void:
	var expected := {
		"Mjällby AIF": ["UCL", "Q2CH"],
		"Hammarby IF": ["UEL", "Q2"],
		"GAIS": ["UECL", "Q2MP"],
		"IFK Göteborg": ["UECL", "Q2MP"],
	}
	var seen := 0
	var entrants: Array = []
	for row in PLDatabase.rows(
			"SELECT c.id, c.name, c.stub, c.competition_id AS league, m.competition_id, m.role "
			+ "FROM competition_member m JOIN club c ON c.id = m.member_id WHERE c.country = 'SWE' "
			+ "AND m.competition_id IN ('UCL','UEL','UECL') AND m.role NOT LIKE 'drop:%';"):
		seen += 1
		var name := str(row["name"])
		entrants.append(str(row["id"]))
		assert_eq(int(row["stub"]), 0, "a Swedish UEFA entrant is still a stub")
		assert_eq(str(row["league"]), "ASV", "%s does not play in the Allsvenskan" % name)
		assert_true(expected.has(name), "unexpected Swedish UEFA entrant %s" % name)
		assert_eq([str(row["competition_id"]), str(row["role"])], expected.get(name, []),
			"%s enters the wrong slot" % name)
	assert_eq(seen, 4, "Sweden does not enter four UEFA clubs")
	var unique := {}
	for club_id in entrants:
		unique[str(club_id)] = true
	assert_eq(unique.size(), 4, "Sweden enters a UEFA club twice")
	var reserves := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE id LIKE 'SWE-SWER%' AND stub = 1;")
	assert_gte(int(reserves["n"]), 4, "Sweden lost its SWE-SWER* reserve stubs")


func test_the_swedish_market_rows_windows_and_region_ship() -> void:
	var rules := MarketRules.rules()
	var revenue: Dictionary = rules.get("revenue", {})
	var prize: Dictionary = rules.get("prize", {})
	var reg: Dictionary = rules.get("registration", {})
	assert_almost_eq(float((revenue.get("multiplier", {}) as Dictionary).get("ASV", 0.0)),
		1.8, 0.0001, "the Allsvenskan revenue multiplier moved")
	assert_almost_eq(float((revenue.get("multiplier", {}) as Dictionary).get("SUP", 0.0)),
		0.95, 0.0001, "the Superettan revenue multiplier moved")
	assert_eq(int((revenue.get("ticket_price", {}) as Dictionary).get("ASV", 0)), 18,
		"the Allsvenskan ticket price moved")
	assert_eq(int((revenue.get("ticket_price", {}) as Dictionary).get("SUP", 0)), 9,
		"the Superettan ticket price moved")
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("ASV", 0)), 16000000,
		"the Allsvenskan prize pool moved")
	assert_eq(int((prize.get("pool", {}) as Dictionary).get("SUP", 0)), 2500000,
		"the Superettan prize pool moved")
	assert_eq(int((prize.get("cup", {}) as Dictionary).get("SVC", 0)), 2000000,
		"the Svenska Cupen prize moved")
	var share: Dictionary = reg.get("matchday_homegrown_min_pct_by_competition", {})
	var cap: Dictionary = reg.get("matchday_non_homegrown_cap_by_competition", {})
	for cid in ["ASV", "SUP", "SVC"]:
		assert_eq(int(share.get(cid, 0)), 50, "%s lost the 50%% homegrown rule" % cid)
		assert_eq(int(cap.get(cid, 0)), 9, "%s lost the nine non-homegrown cap" % cid)
	var windows: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/market_windows.json"))
	var associations: Dictionary = (windows as Dictionary).get("associations", {})
	assert_eq(str((associations.get("SWE", {}) as Dictionary).get("code", "")), "SvFF",
		"the SvFF has the wrong code")
	var real_by_iso: Dictionary = (windows as Dictionary).get("real", {})
	var real: Array = (real_by_iso.get("SWE", {}) as Dictionary).get("2026-27", [])
	assert_eq(real.size(), 2, "Sweden has no two real windows")
	assert_eq(str(real[0].get("open", "")), "2026-07-07", "the Swedish summer opens elsewhere")
	assert_eq(str(real[0].get("close", "")), "2026-08-31", "the Swedish summer closes elsewhere")
	assert_eq(str(real[1].get("open", "")), "2027-01-29", "the Swedish winter opens elsewhere")
	assert_eq(str(real[1].get("close", "")), "2027-03-25", "the Swedish winter closes elsewhere")
	assert_eq(LeagueRegions.region_id("Sweden"), "europe", "Sweden is not in Europe")
	assert_eq(LeagueRegions.countries_in("europe").has("Sweden"), true,
		"Sweden is not in the authored Europe order")
