extends GdToolsTest


const SEED := 1914
const PLAYED := 0
const LEAGUES := ["DSL", "DSL2"]
const DANISH_CUP_ID := "C-GEOM-27"

var season = null


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir("cache_test_denmark_cups")
	TestScratch.save_dir = TestScratch.dir("saves_test_denmark_cups")
	PLDatabase.reset()
	season = TestDenmarkMint.create("Danish Cups", SEED, LEAGUES, true, ["Denmark"])
	assert_not_null(season, "the Danish cup save was not created")
	_seed_archive()


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()


func _seed_archive() -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for cid in LEAGUES:
		var pos := 0
		for row in PLDatabase.rows(
				"SELECT id, name FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
				[cid]):
			pos += 1
			PLDatabase.execute(
				"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
				+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
				[PLAYED, cid, str(row["id"]), str(row["name"]), pos, 100 - pos])
	PLDatabase.transaction("COMMIT;")


func _rules(competition_id: String) -> Dictionary:
	var raw := str(PLDatabase.row("SELECT rules FROM competition WHERE id = ?;",
		[competition_id]).get("rules", "{}"))
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {}


func _tier_of(club_id: String) -> int:
	var row := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
	var comp := str(row.get("competition_id", ""))
	if comp == "DSL":
		return 1
	if comp == "DSL2":
		return 2
	return 9


func _clubs(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


func _by_role_source(rows: Array) -> Dictionary:
	var out := {}
	for raw in rows:
		var row: Dictionary = raw
		var if_row := "%s|%s" % [str(row["role"]), str(row["source"])]
		out[if_row] = int(out.get(if_row, 0)) + 1
	return out


func test_a_danish_save_activates_only_dbu_pokalen() -> void:
	var active := LeagueCupActive.ids(season.save)
	assert_true(active.has("DBP"), "a Danish save did not activate the DBU Pokalen")
	var danish: Array = []
	for cid in active:
		var crow := PLDatabase.row("SELECT country FROM competition WHERE id = ?;", [str(cid)])
		var country := str(crow.get("country", ""))
		if country == "Denmark":
			danish.append(str(cid))
	assert_eq(danish, ["DBP"], "Denmark activated a cup other than the DBU Pokalen")
	var rounds: Array = _rules("DBP").get("rounds", [])
	var want := ["R1", "R2", "R16", "QF", "SF", "F"]
	assert_eq(rounds.size(), want.size(), "the DBU Pokalen is not six rounds")
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), want[i],
			"the DBU Pokalen round order moved")
	for rid in ["R1", "R2", "R16"]:
		var rnd: Dictionary = rounds[want.find(rid)]
		assert_eq(int(rnd["legs"]), 1, "the DBU Pokalen %s is not single leg" % rid)
		assert_eq(str(rnd["host"]), "lower", "the DBU Pokalen %s does not host lower" % rid)
	for rid in ["QF", "SF"]:
		var rnd: Dictionary = rounds[want.find(rid)]
		assert_eq(int(rnd["legs"]), 2, "the DBU Pokalen %s is not two-legged" % rid)
		assert_eq(str(rnd["host"]), "draw", "the DBU Pokalen %s does not host by draw" % rid)
	var final: Dictionary = rounds[want.size() - 1]
	assert_eq(str(final["host"]), "neutral", "the DBU Pokalen final is not neutral")
	assert_eq(str(final.get("venue", "")), "Parken", "the DBU Pokalen final left Parken")
	assert_eq(str(final["date"]), "2027-05-06", "the DBU Pokalen final is not on Ascension Day")
	var ties := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'DBP' AND round_id = 'R1';")
	assert_eq(int(ties["n"]), 26, "season one did not schedule twenty-six first-round ties")
	var r2 := _which_round_drawn("DBP", "R2")
	assert_false(r2, "round two was drawn before round one finished")


func _which_round_drawn(competition_id: String, round_id: String) -> bool:
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_round WHERE competition_id = ? AND round_id = ?;",
		[competition_id, round_id])
	return int(row["n"]) > 0


func test_the_seed_entry_pools_hold_fifty_two_and_six() -> void:
	var r1 := LeagueMembership.members("DBP", "R1")
	var r2 := LeagueMembership.members("DBP", "R2")
	assert_eq(r1.size(), 52, "the DBU Pokalen round-one pool is not fifty-two")
	assert_eq(r2.size(), 6, "the DBU Pokalen round-two pool is not six")
	var seen := {}
	for club_id in r1 + r2:
		assert_false(seen.has(str(club_id)), "%s enters the DBU Pokalen twice" % club_id)
		seen[str(club_id)] = true
	for club_id in r2:
		var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
		assert_eq(str(club.get("competition_id", "")), "DSL", "%s is not a Superliga club" % club_id)
	var tiers := {"DSL": 0, "DSL2": 0, "DBP": 0}
	for club_id in r1:
		var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
		var tier := str(club.get("competition_id", ""))
		tiers[tier] = int(tiers.get(tier, 0)) + 1
	assert_eq(tiers, {"DSL": 6, "DSL2": 12, "DBP": 34},
		"round one is not the bottom six Superliga, 12 Betinia and 34 stubs")


func test_the_cup_pool_rebuilds_the_staggered_field() -> void:
	var rows := LeagueCupPoolDenmark.rows(PLAYED, {}, {})
	assert_eq(rows.size(), 58, "the DBU Pokalen pool is not fifty-eight clubs")
	assert_eq(_by_role_source(rows), {
		"R1|3F SUPERLIGA": 6, "R1|BETINIA LIGA": 12, "R1|STUB SLOT": 34,
		"R2|3F SUPERLIGA": 6,
	}, "the rebuilt field is not the agreed stagger")
	var seen := {}
	for raw in rows:
		var row: Dictionary = raw
		assert_false(seen.has(str(row["club"])), "%s enters twice" % str(row["club"]))
		seen[str(row["club"])] = true
	for raw in rows:
		if str((raw as Dictionary)["role"]) == "R2":
			var club := PLDatabase.row(
				"SELECT competition_id FROM club WHERE id = ?;", [str((raw as Dictionary)["club"])])
			assert_eq(str(club.get("competition_id", "")), "DSL",
				"a round-two club is not in the Superliga")


func test_the_cup_holder_swap_keeps_fifty_two_and_six() -> void:
	var base := LeagueCupPoolDenmark.rows(PLAYED, {}, {})
	var top_six: Array = []
	var r1: Array = []
	for raw in base:
		var row: Dictionary = raw
		if str(row["role"]) == "R2":
			top_six.append(str(row["club"]))
		else:
			r1.append(str(row["club"]))
	var dsl2 := _clubs("DSL2")
	var dsl_bottom := ""
	for club_id in _clubs("DSL"):
		if not top_six.has(club_id):
			dsl_bottom = club_id
			break
	var stub := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'DBP' AND stub = 1 ORDER BY id LIMIT 1;")
		.get("id", ""))
	var cases := [
		["Betinia Liga club", dsl2[0], "R2"],
		["Superliga bottom six club", dsl_bottom, "R2"],
		["stub", stub, "R2"],
	]
	for case in cases:
		var winner := str(case[1])
		var swapped := LeagueCupPoolDenmark.rows(PLAYED, {"DBP": winner}, {})
		assert_eq(swapped.size(), 58, "%s: the pool lost its size" % str(case[0]))
		var roles := _by_role_source(swapped)
		assert_eq(int(roles.get("R1|STUB SLOT", 0))
			+ int(roles.get("R1|3F SUPERLIGA", 0))
			+ int(roles.get("R1|BETINIA LIGA", 0)), 52,
			"%s: round one is not fifty-two" % str(case[0]))
		var in_r2 := []
		var seen := {}
		for raw in swapped:
			var row: Dictionary = raw
			assert_false(seen.has(str(row["club"])), "%s: %s enters twice"
				% [str(case[0]), str(row["club"])])
			seen[str(row["club"])] = true
			if str(row["role"]) == "R2":
				in_r2.append(str(row["club"]))
		assert_eq(in_r2.size(), 6, "%s: round two is not six" % str(case[0]))
		assert_true(in_r2.has(winner), "%s: the holder did not move into round two" % str(case[0]))
		assert_false(in_r2.has(str(top_six[5])),
			"%s: the sixth club did not drop to round one" % str(case[0]))
		assert_true(seen.has(str(top_six[5])), "%s: the sixth club left the pool" % str(case[0]))
	var double_top := LeagueCupPoolDenmark.rows(PLAYED, {"DBP": str(top_six[0])}, {})
	assert_eq(_by_role_source(double_top), _by_role_source(base),
		"a top-six cup winner caused a swap")
	var absent := LeagueCupPoolDenmark.rows(PLAYED, {"DBP": "AL2-CLUB"}, {})
	assert_eq(_by_role_source(absent), _by_role_source(base),
		"a winner outside the pool caused a swap")


func test_round_two_separation_draws_no_superliga_pair() -> void:
	var ids: Array = []
	ids.append_array(_clubs("DSL"))
	ids.append_array(_clubs("DSL2"))
	var stubs: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'DBP' AND stub = 1 ORDER BY id LIMIT 8;"):
		stubs.append(str(row["id"]))
	ids.append_array(stubs)
	assert_eq(ids.size(), 32, "the round-two pool is not thirty-two")
	var pairs := LeagueCupDraw.settle(season, "DBP", "R2", ids)
	assert_eq(pairs.size(), 16, "the round-two draw is not sixteen ties")
	var seen := {}
	for raw in pairs:
		var pair: Dictionary = raw
		var home := str(pair["home"])
		var away := str(pair["away"])
		seen[home] = true
		seen[away] = true
		var dsl := _clubs("DSL")
		assert_false(dsl.has(home) and dsl.has(away),
			"%s hosts %s in the round-two separation draw" % [home, away])
		if _tier_of(home) != _tier_of(away):
			assert_gt(_tier_of(home), _tier_of(away),
				"%s hosts %s against the lower-tier hosting rule" % [home, away])
	assert_eq(seen.size(), 32, "the round-two draw lost a club")
	var again := LeagueCupDraw.settle(season, "DBP", "R2", ids)
	assert_eq(JSON.stringify(again), JSON.stringify(pairs), "the round-two draw is not deterministic")
	var overloaded: Array = _clubs("DSL")
	overloaded.append_array(stubs.slice(0, 4))
	assert_true(LeagueCupDraw.settle(season, "DBP", "R2", overloaded).is_empty(),
		"a top-heavy draw did not fail closed")


func test_the_two_legged_rounds_resolve_on_aggregate() -> void:
	var clubs := _clubs("DSL2")
	var pairs: Array = []
	for i in range(4):
		pairs.append({"home": clubs[i * 2], "away": clubs[i * 2 + 1]})
	var rule := CompetitionRules.round_rule("DBP", "QF")
	LeagueTieStore.install_round("DBP", "QF", 4, pairs, rule, "cup",
		season.save.season_index())
	var legs: Array = PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = 'DBP' AND stage = 'QF' "
		+ "AND id LIKE 'cup-DBP-QF-00-%' ORDER BY leg;")
	assert_eq(legs.size(), 2, "the quarter-final is not two legs")
	LeagueCupTie.record_auto(season, legs[0], 2, 0)
	LeagueCupTie.record_auto(season, legs[1], 0, 1)
	var tie := LeagueTieStore.one("DBP", "QF", 0)
	assert_eq(int(tie["home_goals"]), 3, "the aggregate did not sum both legs")
	assert_eq(int(tie["away_goals"]), 0, "the aggregate counted the wrong side")
	assert_eq(str(tie["winner_club_id"]), str(pairs[0]["home"]),
		"the aggregate winner is wrong")
	var level: Array = PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = 'DBP' AND stage = 'QF' "
		+ "AND id LIKE 'cup-DBP-QF-01-%' ORDER BY leg;")
	LeagueCupTie.record_auto(season, level[0], 1, 0)
	LeagueCupTie.record_auto(season, level[1], 1, 0)
	var level_tie := LeagueTieStore.one("DBP", "QF", 1)
	assert_true(int(level_tie["home_goals"]) != int(level_tie["away_goals"])
		or int(level_tie["pens_home"]) >= 0,
		"a level two-leg tie did not go past aggregate")
	var faults := GeometryDanishCup.breaches()
	assert_true(faults.is_empty(), "a clean two-legged round breached C-GEOM-27: %s"
		% JSON.stringify(faults))
	PLDatabase.execute(
		"UPDATE cup_tie SET winner_club_id = ? WHERE competition_id = 'DBP' AND round_id = 'QF' "
		+ "AND tie_index = 0;", [str(pairs[0]["away"])])
	var broken := GeometryDanishCup.breaches()
	assert_true(_ids(broken).has(DANISH_CUP_ID),
		"a wrong aggregate winner was not named")
	PLDatabase.execute(
		"UPDATE cup_tie SET winner_club_id = ? WHERE competition_id = 'DBP' AND round_id = 'QF' "
		+ "AND tie_index = 0;", [str(pairs[0]["home"])])


func test_the_cup_pool_skips_a_filial_side() -> void:
	var club := str(_clubs("DSL2")[0])
	var senior := str(_clubs("DSL")[0])
	PLDatabase.execute("UPDATE club SET reserve_of = ? WHERE id = ?;", [senior, club])
	GreeceSplitHarness.invalidate()
	var rows := LeagueCupPoolDenmark.rows(PLAYED, {}, {})
	assert_eq(rows.size(), 57, "a filial side was not skipped from the pool")
	PLDatabase.execute("UPDATE club SET reserve_of = '' WHERE id = ?;", [club])
	GreeceSplitHarness.invalidate()


func test_the_checker_names_broken_two_legged_ties() -> void:
	var clubs := _clubs("DSL2")
	var pair := {"home": clubs[0], "away": clubs[1]}
	var rule := CompetitionRules.round_rule("DBP", "SF")
	LeagueTieStore.install_round("DBP", "SF", 5, [pair], rule, "cup",
		season.save.season_index())
	PLDatabase.execute(
		"UPDATE cup_tie SET home_goals = 1, away_goals = 1, winner_club_id = ?, "
		+ "pens_home = -1, pens_away = -1 WHERE competition_id = 'DBP' AND round_id = 'SF' "
		+ "AND tie_index = 0;", [str(pair["home"])])
	var faults := GeometryDanishCup.breaches()
	assert_true(_ids(faults).has(DANISH_CUP_ID),
		"a level aggregate without a shootout was not named")
	PLDatabase.execute(
		"UPDATE cup_tie SET home_goals = 3, away_goals = 1, pens_home = 4, pens_away = 2 "
		+ "WHERE competition_id = 'DBP' AND round_id = 'SF' AND tie_index = 0;")
	faults = GeometryDanishCup.breaches()
	assert_true(_ids(faults).has(DANISH_CUP_ID),
		"penalties off a decided aggregate were not named")
	PLDatabase.execute("DELETE FROM league_fixture WHERE id = 'cup-DBP-SF-00-2';")
	PLDatabase.execute(
		"UPDATE cup_tie SET home_goals = 3, away_goals = 1, pens_home = -1, pens_away = -1 "
		+ "WHERE competition_id = 'DBP' AND round_id = 'SF' AND tie_index = 0;")
	faults = GeometryDanishCup.breaches()
	assert_true(_ids(faults).has(DANISH_CUP_ID), "a single-leg semi-final was not named")
	PLDatabase.execute(
		"DELETE FROM cup_tie WHERE competition_id = 'DBP' AND round_id = 'SF';")
	PLDatabase.execute(
		"DELETE FROM league_fixture WHERE competition_id = 'DBP' AND stage = 'SF';")


func _ids(found: Array) -> Array:
	var out: Array = []
	for item in found:
		out.append(str((item as Dictionary).get("id", "")))
	return out


func test_the_oracle_names_a_superliga_pair_and_no_super_cup() -> void:
	assert_true(GeometryDanishCup.no_super_cup(),
		"Denmark is not listed as playing no super cup")
	assert_eq(GeometryDanishCup.FIELD, 58,
		"the DBU Pokalen field size is not fifty-eight")
	var dsl := _clubs("DSL")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
		+ "away_club_id, winner_club_id, home_goals, away_goals, pens_home, pens_away, "
		+ "extra_time, season_index) VALUES ('DBP', 'R2', 99, ?, ?, '', 0, 0, -1, -1, 0, 0);",
		[dsl[0], dsl[1]])
	var faults := GeometryDanishCup.breaches()
	assert_true(_ids(faults).has(DANISH_CUP_ID),
		"a Superliga-vs-Superliga round-two tie was not named")
	PLDatabase.execute(
		"DELETE FROM cup_tie WHERE competition_id = 'DBP' AND round_id = 'R2' AND tie_index = 99;")


func test_the_danish_cup_keeps_its_seeded_round_one_ties() -> void:
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'DBP' AND round_id = 'R1';")
	assert_eq(int(row.get("n", 0)), 26, "the DBU Pokalen round one is not 26 ties")
