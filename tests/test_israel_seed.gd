extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_israel_seed")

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


func test_the_seed_ships_the_israeli_pair() -> void:
	for cid in ["IPL", "IL2"]:
		var size := 14 if cid == "IPL" else 16
		var matchdays := 36 if cid == "IPL" else 37
		var fixtures := 182 if cid == "IPL" else 240
		var split_after := 26 if cid == "IPL" else 30
		var bands := [6, 8] if cid == "IPL" else [8, 8]
		var legs := [2, 1] if cid == "IPL" else [1, 1]
		assert_eq(_club_ids(cid).size(), size, "%s is not %d clubs" % [cid, size])
		var rules := _comp_rules(cid)
		assert_eq(int(rules["clubs"]), size, "%s rules changed size" % cid)
		assert_eq(int(rules["matchdays"]), matchdays, "%s is not %d matchdays" % [cid, matchdays])
		assert_eq(int(rules.get("split_after", 0)), split_after, "%s split point moved" % cid)
		var got_bands: Array = rules.get("split_bands", [])
		var got_legs: Array = rules.get("split_legs", [])
		assert_eq(got_bands.size(), 2, "%s lost its two split bands" % cid)
		assert_eq(got_legs.size(), 2, "%s lost its per-band legs" % cid)
		for i in range(2):
			assert_eq(int(got_bands[i]), int(bands[i]), "%s split bands moved" % cid)
			assert_eq(int(got_legs[i]), int(legs[i]), "%s per-band legs moved" % cid)
		assert_eq(rules.get("tiebreak_order", []), ["points", "gd", "gf", "name"],
			"%s lost the house tiebreak chain" % cid)
		assert_false(bool(rules.get("h2h_tiebreak", true)),
			"%s claims a head-to-head tiebreak" % cid)
		var row := PLDatabase.row(
			"SELECT COUNT(*) AS n, MAX(matchday) AS last FROM fixture WHERE competition_id = ?;",
			[cid])
		assert_eq(int(row["n"]), fixtures, "%s did not seed %d fixtures" % [cid, fixtures])
		assert_eq(int(row["last"]), split_after,
			"%s seeded past its pre-split matchdays" % cid)
	var ipl := _comp_rules("IPL")
	assert_eq(int(ipl["relegation_places"]), 2, "Ligat Ha'Al does not relegate two directly")
	assert_eq(int(ipl["ucl_places"]), 1, "Ligat Ha'Al lost its UCL place")
	assert_eq(int(ipl["uecl_places"]), 2, "Ligat Ha'Al lost a UECL place")
	assert_eq(int(ipl.get("relegation_playoff_places", 0)), 0, "Ligat Ha'Al ships a barrage")
	var il2 := _comp_rules("IL2")
	assert_eq(int(il2["promotion_places"]), 2, "Liga Leumit does not promote two directly")
	assert_eq(int(il2["floor_places"]), 2, "Liga Leumit's closed floor is not two")
	assert_eq(str(il2["playoff_format"]), "", "Liga Leumit lost its empty play-off format")


func test_every_israeli_league_club_ships_a_full_squad_with_ratings() -> void:
	for row in PLDatabase.rows(
			"SELECT c.id AS club, COUNT(p.id) AS n, "
			+ "SUM(CASE WHEN p.role = 'GK' THEN 1 ELSE 0 END) AS gks, "
			+ "MIN(p.ovr) AS low FROM club c LEFT JOIN player p ON p.club_id = c.id "
			+ "WHERE c.competition_id IN ('IPL', 'IL2') AND c.stub = 0 GROUP BY c.id;"):
		var club := str(row["club"])
		assert_gte(int(row["n"]), 18, "%s ships %d players" % [club, int(row["n"])])
		assert_gte(int(row["gks"]), 2, "%s ships %d keepers" % [club, int(row["gks"])])
		assert_gt(int(row["low"]), 0, "%s ships an unrated player" % club)
	var blank := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id IN ('IPL', 'IL2') AND c.stub = 0 "
		+ "AND (p.subs = '{}' OR TRIM(COALESCE(p.nationality, '')) = '');")
	assert_eq(int(blank["n"]), 0, "an Israeli league player has no card or nationality")


func test_the_israel_state_cup_seeds_sixty_four_clubs() -> void:
	var rules := _comp_rules("ISC")
	assert_eq(str(rules.get("kind", "")), "cup", "Israel State Cup is not a cup")
	assert_eq(str(rules.get("cycle", "")), "europe", "Israel State Cup left the European cycle")
	var rounds: Array = rules.get("rounds", [])
	var want := ["R1", "R32", "R16", "QF", "SF", "F"]
	assert_eq(rounds.size(), want.size(), "Israel State Cup is not six rounds")
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), want[i],
			"Israel State Cup round order moved")
		assert_eq(int((rounds[i] as Dictionary)["legs"]), 1,
			"Israel State Cup %s is not single leg" % want[i])
		assert_true(bool((rounds[i] as Dictionary).get("extra_time", false)),
			"Israel State Cup %s lost extra time" % want[i])
	for i in range(want.size() - 1):
		assert_eq(str((rounds[i] as Dictionary)["host"]), "lower",
			"Israel State Cup %s does not host lower" % want[i])
	var final: Dictionary = rounds[rounds.size() - 1]
	assert_eq(str(final["host"]), "neutral", "Israel State Cup final is not neutral")
	assert_true(str(final.get("venue", "")).contains("Teddy Stadium"),
		"Israel State Cup final left Teddy Stadium")
	var entrants: Dictionary = rules.get("entrants", {})
	assert_eq(int(entrants.get("R1", 0)), 64, "Israel State Cup round one pool moved")
	var field := _members("ISC", "R1")
	assert_eq(field.size(), 64, "round one is not sixty-four clubs")
	var seen := {}
	var by_tier := {"IPL": 0, "IL2": 0, "ISC": 0}
	for cid in field:
		assert_false(seen.has(cid), "%s enters the Israel State Cup twice" % cid)
		seen[cid] = true
		var club := PLDatabase.row(
			"SELECT competition_id FROM club WHERE id = ?;", [cid])
		var tier := str(club.get("competition_id", ""))
		by_tier[tier] = int(by_tier.get(tier, 0)) + 1
	assert_eq(by_tier, {"IPL": 14, "IL2": 16, "ISC": 34},
		"round one is not the 14 IPL, 16 IL2 and 34 stubs")
	var ids: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM competition WHERE country = 'Israel' ORDER BY id;"):
		ids.append(str(row["id"]))
	assert_eq(ids, ["IL2", "IPL", "ISC", "ISSC"],
		"Israel ships more than its two leagues and two cups")


func test_israel_super_cup_is_one_match_at_the_champions_ground() -> void:
	var rules := _comp_rules("ISSC")
	assert_eq(str(rules.get("kind", "")), "supercup", "Israel Super Cup is not a supercup")
	var rounds: Array = rules.get("rounds", [])
	assert_eq(rounds.size(), 1, "Israel Super Cup is not one round")
	var final: Dictionary = rounds[0]
	assert_eq(str(final["id"]), "F", "Israel Super Cup is not a final")
	assert_eq(str(final["date"]), "2026-08-15", "Israel Super Cup left its August date")
	assert_eq(str(final["host"]), "champion", "Israel Super Cup does not host the champion")
	assert_true(bool(final.get("extra_time", false)), "Israel Super Cup lost extra time")
	var field := _members("ISSC", "F")
	assert_eq(field.size(), 2, "Israel Super Cup is not two clubs")
	var names: Array = []
	for cid in field:
		var club := PLDatabase.row("SELECT name, competition_id FROM club WHERE id = ?;", [cid])
		names.append(str(club.get("name", "")))
		assert_eq(str(club.get("competition_id", "")), "IPL",
			"an Israel Super Cup club is not in Ligat Ha'Al")
	names.sort()
	assert_eq(names, ["Hapoel Be'er Sheva", "Maccabi Tel Aviv"],
		"Israel Super Cup lost its season-one pairing")


func test_israel_ships_real_uefa_entrants_and_keeps_reserve_stubs() -> void:
	var expected := {
		"Hapoel Be'er Sheva": ["UCL", "Q2CH"],
		"Maccabi Tel Aviv": ["UEL", "Q2"],
		"Beitar Jerusalem": ["UECL", "Q2MP"],
		"Hapoel Tel Aviv": ["UECL", "Q2MP"],
	}
	var seen := 0
	for row in PLDatabase.rows(
			"SELECT c.id, c.name, c.stub, c.country AS iso, c.competition_id AS league, "
			+ "m.competition_id, m.role FROM competition_member m JOIN club c ON c.id = m.member_id "
			+ "WHERE m.member_kind = 'club' AND c.country = 'ISR' "
			+ "AND m.competition_id IN ('UCL','UEL','UECL') AND m.role NOT LIKE 'drop:%';"):
		seen += 1
		var name := str(row["name"])
		assert_eq(int(row["stub"]), 0, "%s is still a UEFA stub" % name)
		assert_true(expected.has(name), "unexpected Israeli UEFA entrant %s" % name)
		assert_eq([str(row["competition_id"]), str(row["role"])], expected.get(name, []),
			"%s enters the wrong slot" % name)
		assert_eq(str(row["league"]), "IPL", "%s does not play in Ligat Ha'Al" % name)
	assert_eq(seen, 4, "Israel does not enter four UEFA clubs")
	for stale in ["Hapoel Be'er Sheva", "Maccabi Tel Aviv", "Beitar Jerusalem", "Hapoel Tel Aviv"]:
		var row := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM club WHERE name = ? AND stub = 1;", [stale])
		assert_eq(int(row["n"]), 0, "the %s UEFA stub still ships" % stale)
	var reserves := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE id LIKE 'ISR-ISRR%' AND stub = 1;")
	assert_gte(int(reserves["n"]), 5, "Israel lost its ISR-ISRR* reserve stubs")
