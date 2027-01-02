extends GdToolsTest


const SAVE_DIR := "saves_south_america_season"
const CACHE_DIR := "cache_south_america_season"
const SNAP := "_sa_four_pairs.sqlite"
const LEAGUES := ["CPA", "CPB", "URU1", "URU2", "ECU1", "ECU2", "CHI1", "CHI2"]
const COUNTRIES := ["Colombia", "Uruguay", "Ecuador", "Chile"]
const PAIRS := [["CPA", "CPB"], ["URU1", "URU2"], ["ECU1", "ECU2"], ["CHI1", "CHI2"]]
const SIZES := {"CPA": 20, "CPB": 16, "URU1": 16, "URU2": 14, "ECU1": 16, "ECU2": 10,
	"CHI1": 16, "CHI2": 16}
const CUP_OF := {"COL": "CCO", "URU": "CAU", "ECU": "CEC", "CHI": "CCH"}
const FIRST_ROUND_TIES := {"CCO": 4, "CAU": 16, "CEC": 16, "CCH": 16}
const PLAYABLE := ["BRA", "ARG", "COL", "URU", "ECU", "CHI"]
const STUB_NATIONS := ["BOL", "PAR", "PER", "VEN"]
const SEED := 2254
const FUZZ_ITERATIONS := 24

var pristine_ready := false
var opened: Array = []
var save_path := ""


func before_all() -> void:
	ConmebolAccessConstraints.assert_on_breach = false
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var season := TestWorldCache.open("_sa_pairs_base", "generated", "", SEED,
		LEAGUES, true, COUNTRIES, false, true)
	assert_not_null(season, "the four-nation pristine was not created")
	TestSeasonMint.snapshot(season, save_path, SNAP)
	season.close()
	pristine_ready = true


func after_all() -> void:
	ConmebolAccessConstraints.assert_on_breach = true
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func _fresh(name: String):
	assert_true(pristine_ready, "the South America pristine was never snapped")
	var season := TestSeasonMint.restore(save_path, name, SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _fixtures(competition_id: String, stage: String = "") -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? AND stage = ?;",
		[competition_id, stage]).get("n", 0))


func _members(season, competition_id: String) -> Array:
	var out: Array = []
	for row in season.record.standings.table(competition_id):
		out.append(str(row["club_id"]))
	return out


func _roster(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


func _breach_ids(found: Array) -> Array:
	var out: Array = []
	for breach in found:
		out.append(str((breach as Dictionary).get("id", "")))
	return out


func _entrants(competition_id: String, role: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' AND role = ?;", [competition_id, role]):
		out.append(str(row["member_id"]))
	return out


func _cup_field(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' ORDER BY member_id;", [competition_id]):
		out.append(str(row["member_id"]))
	return out


func _country(club_id: String) -> String:
	return str(PLDatabase.row("SELECT country FROM club WHERE id = ?;", [club_id]).get("country", ""))


func test_the_pairs_open_full_calendars() -> void:
	var season = _fresh("sa_pairs_open")
	for cid in SIZES.keys():
		var size := int(SIZES[cid])
		assert_eq(_fixtures(str(cid)), size * (size - 1), "%s is not a full calendar" % cid)
		assert_eq(season.record.standings.table(str(cid)).size(), size,
			"the %s table is not %d" % [cid, size])


func test_the_four_cups_draw_their_first_rounds() -> void:
	_fresh("sa_cups_open")
	for cup in FIRST_ROUND_TIES.keys():
		assert_eq(_fixtures(str(cup), "R1"), int(FIRST_ROUND_TIES[cup]),
			"%s round one is not %d ties" % [cup, int(FIRST_ROUND_TIES[cup])])
	for row in PLDatabase.rows(
			"SELECT home_club_id, away_club_id FROM league_fixture "
			+ "WHERE competition_id = 'CCO' AND stage = 'R1';"):
		for side in ["home_club_id", "away_club_id"]:
			var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [row[side]])
			assert_eq(str(club.get("competition_id", "")), "CPB",
				"a Copa Colombia round-one side is not a Primera B club")


func test_each_pair_swaps_two_up_and_two_down() -> void:
	var season = _fresh("sa_pairs_swap")
	var tops: Array = []
	var bottoms: Array = []
	for pair in PAIRS:
		tops.append_array(_members(season, str(pair[0])))
		bottoms.append_array(_members(season, str(pair[1])))
	TestSeasonMint.mark_finished(season)
	var links: Array = LeagueDirectSwap.build(season).get("links", [])
	assert_eq(links.size(), 4, "the four nations did not build one link each")
	for link in links:
		var up: Array = (link as Dictionary)["to_top"]
		var down: Array = (link as Dictionary)["to_bottom"]
		assert_eq(up.size(), 2, "two clubs should go up")
		assert_eq(down.size(), 2, "two clubs should go down")
		for club in up:
			assert_true(bottoms.has(str(club)), "%s was not a second-tier club" % club)
		for club in down:
			assert_true(tops.has(str(club)), "%s was not a first-tier club" % club)


func _epoch_save(name: String, comps: Array, seed: int):
	TestScratch.save_dir = save_path
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	FriendliesWindowFixture.reset_database()
	var season := TestWorldCache.open(name, "generated", "", seed, comps, false, [],
		false, false, "south_america")
	assert_not_null(season, "%s was not created" % name)
	if season != null:
		opened.append(season)
	return season


func _tour_snapshot() -> String:
	return JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, home_club_id, away_club_id, venue FROM league_fixture "
		+ "WHERE competition_id IN (?, ?, ?) ORDER BY id;",
		[Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]))


func test_single_cycle_midseason_save_mints_friendlies_on_its_first_rollover() -> void:
	var season = _epoch_save("fw_mid_roll", ["PL"], 1007)
	assert_true(FriendliesWindowFixture.windows(season).is_empty(),
		"the mid-season Premier League got a season-one window")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture f JOIN competition c "
		+ "ON c.id = f.competition_id WHERE c.rules LIKE '%\"kind\":\"friendly\"%';").get("n", 0)),
		0, "the mid-season Premier League played season-one friendlies")
	assert_true(PLDatabase.row(
		"SELECT 1 AS n FROM save_meta WHERE key = 'friendly_windows' LIMIT 1;").is_empty(),
		"the all-mid-season save wrote friendly windows")
	var season_one_report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(season_one_report.get("ok", false)),
		"the season-one all-mid-season oracle failed: %s"
		% JSON.stringify(season_one_report.get("breaches")))
	TestSeasonMint.mark_finished(season)
	var rolled := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(rolled.get("ok", false)), "the single-cycle rollover failed")
	assert_eq(season.save.season_index(), 1, "the rollover did not open season two")
	var windows := FriendliesWindowFixture.windows(season)
	assert_true(windows.has("PL"), "season two left the Premier League without a window")
	var win: Dictionary = windows["PL"]
	assert_true(str(win["start"]) >= "2026-01-01" and str(win["start"]) <= str(win["end"])
		and str(win["end"]) < str(win["mw1"]),
		"the season-two window ran outside the new calendar")
	assert_true(Friendlies.competition_ids().has(Friendlies.HOSTED_PREFIX + "PL"),
		"season two skipped the English hosted friendly cup")
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		assert_true(Friendlies.competition_ids().has(tour),
			"%s was not minted for season two" % tour)
	var played := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture f JOIN competition c "
		+ "ON c.id = f.competition_id JOIN club h ON h.id = f.home_club_id "
		+ "WHERE c.rules LIKE '%\"kind\":\"friendly\"%' AND h.competition_id = 'PL';").get("n", 0))
	assert_gte(played, 3, "the Premier League clubs did not enter the pre-season band")
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"the season-two windows tripped the oracle: %s" % JSON.stringify(report.get("breaches")))


func test_scoped_rollover_without_europe_keeps_the_tour_cycle_tours() -> void:
	var season = _epoch_save("fw_no_eu_tour", ["ALM", "BSA"], 1009)
	assert_eq(str(Friendlies.rules(Friendlies.TOUR_AUDI).get("cycle", "")), "south_america",
		"the opening tours did not ride the South American cycle")
	var tours_before := _tour_snapshot()
	_finish_only(season, "ALM")
	var australia_roll := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(australia_roll.get("ok", false)), "the Australian rollover failed")
	assert_eq(str(australia_roll.get("hemisphere", "")), "australia",
		"the wrong cycle rolled")
	assert_true(FriendliesWindowFixture.windows(season).has("ALM"),
		"the rolled A-League got no pre-season window")
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		var rules := Friendlies.rules(tour)
		assert_eq(str(rules.get("cycle", "")), "south_america",
			"%s was stolen by the Australian rollover" % tour)
		assert_eq(int(rules.get("season_index", -1)), 0,
			"%s was re-minted by the non-tour rollover" % tour)
	assert_eq(_tour_snapshot(), tours_before,
		"the Australian rollover overwrote the South American tour cups")
	var alm_before := JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, status FROM league_fixture WHERE competition_id = 'ALM' "
		+ "ORDER BY id;"))
	_finish_only(season, "BSA")
	var south_roll := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(south_roll.get("ok", false)), "the South American rollover failed")
	assert_eq(str(south_roll.get("hemisphere", "")), "south_america",
		"the wrong cycle rolled second")
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		var rules := Friendlies.rules(tour)
		assert_eq(str(rules.get("cycle", "")), "south_america",
			"%s lost its tour cycle on the tour-cycle rollover" % tour)
		assert_eq(int(rules.get("season_index", -1)), 1,
			"%s was not re-minted on the tour-cycle rollover" % tour)
	assert_eq(alm_before, JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, status FROM league_fixture WHERE competition_id = 'ALM' "
		+ "ORDER BY id;")), "the South American rollover touched live A-League fixtures")


func _finish_only(season, competition_id: String) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE competition_id = ? AND status <> 'played';", [competition_id]):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [3 if home < away else 1, 1 if home < away else 3,
				str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()


func _roll(season) -> void:
	TestSeasonMint.mark_finished(season)
	var result := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(result.get("ok", false)), "the rollover failed: %s" % JSON.stringify(result))


func _assert_sizes(season, label: String) -> void:
	for cid in SIZES.keys():
		assert_eq(season.record.standings.table(str(cid)).size(), int(SIZES[cid]),
			"%s changed size across the %s rollover" % [cid, label])


func test_a_season_rolls_with_promotion_cups_and_continental_places() -> void:
	var season = _fresh("sa_pairs_roll")
	var fields := {}
	for cup in FIRST_ROUND_TIES.keys():
		fields[cup] = _cup_field(str(cup))
	_roll(season)
	assert_eq(season.save.season_index(), 1, "the season index did not advance")
	assert_eq(season.save.status(), "in_progress", "the next season did not open")
	assert_true(str(season.save.current_date()) >= "2027-01-01",
		"the next season's clock is still in 2026")
	_assert_sizes(season, "first")
	assert_eq(season.record.fixtures.played(), 0, "the next season opens with played fixtures")
	for pair in PAIRS:
		var low: Array = SeasonArchive.table(0, str(pair[1]))
		var high: Array = SeasonArchive.table(0, str(pair[0]))
		var now_top := _members(season, str(pair[0]))
		for i in range(2):
			assert_true(now_top.has(str((low[i] as Dictionary)["club_id"])),
				"%s's top two did not go up" % pair[1])
			var dropped := str((high[high.size() - 1 - i] as Dictionary)["club_id"])
			assert_false(now_top.has(dropped), "%s's bottom two did not go down" % pair[0])
	for cup in FIRST_ROUND_TIES.keys():
		assert_eq(_cup_field(str(cup)), fields[cup], "%s lost a promoted or relegated club" % cup)
		assert_eq(_fixtures(str(cup), "R1"), int(FIRST_ROUND_TIES[cup]),
			"%s did not draw again in season two" % cup)
	var champion := str((SeasonArchive.table(0, "URU1")[0] as Dictionary)["club_id"])
	assert_true(_entrants("LIB", "GS").has(champion),
		"Uruguay's champion did not take a Libertadores group place")


func test_a_cup_winner_takes_a_libertadores_group_place() -> void:
	var season = _fresh("sa_cup_winner")
	var rules: Dictionary = JSON.parse_string(str(PLDatabase.row(
		"SELECT rules FROM competition WHERE id = 'CAU';").get("rules", "{}")))
	var rounds: Array = rules.get("rounds", [])
	var final_id := str((rounds[rounds.size() - 1] as Dictionary)["id"])
	var winner := str(_members(season, "URU2")[7])
	var runner := str(_members(season, "URU1")[0])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
		+ "away_club_id, winner_club_id, home_goals, away_goals) VALUES (?, ?, 0, ?, ?, ?, 2, 1);",
		["CAU", final_id, winner, runner, winner])
	var planned := LeagueConmebolEntries.plan(season, CompetitionProjectionConmebol.tables(season))
	var reason := ""
	for row in ((planned["LIB"] as Dictionary)["GS"] as Array):
		if str((row as Dictionary)["club_id"]) == winner:
			reason = str((row as Dictionary)["reason"])
	assert_eq(reason, "CAU WINNER", "the Copa AUF Uruguay winner did not enter the group stage")


func test_seeded_swaps_keep_each_pair_whole_and_a_lopsided_move_is_caught() -> void:
	_fresh("sa_geom_fuzz")
	assert_true(bool(SeasonGeometryConstraintScopes.collect("pyramid").is_empty()),
		"the four pairs are not balanced")
	assert_true(bool(SeasonGeometryConstraintScopes.collect("cup").is_empty()),
		"the four cup pools do not read clean")
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for iteration in range(FUZZ_ITERATIONS):
		var pair: Array = PAIRS[rng.randi_range(0, PAIRS.size() - 1)]
		var top := _roster(str(pair[0]))
		var low := _roster(str(pair[1]))
		var up := str(low[rng.randi_range(0, low.size() - 1)])
		var down := str(top[rng.randi_range(0, top.size() - 1)])
		PLDatabase.execute("UPDATE club SET competition_id = ? WHERE id = ?;", [pair[0], up])
		PLDatabase.execute("UPDATE club SET competition_id = ? WHERE id = ?;", [pair[1], down])
		PLDatabase.invalidate_caches()
		var found := SeasonGeometryConstraintScopes.collect("league")
		assert_true(found.is_empty(), "swap %d reported %s" % [iteration, JSON.stringify(found)])
	var stray := str(_roster("ECU1")[0])
	PLDatabase.execute("UPDATE club SET competition_id = 'ECU2' WHERE id = ?;", [stray])
	PLDatabase.invalidate_caches()
	assert_true(_breach_ids(SeasonGeometryConstraintScopes.collect("league")).has("C-GEOM-01"),
		"a lopsided Ecuadorian move was not caught")
	PLDatabase.execute("UPDATE league_rules SET relegation_places = relegation_places + 1 "
		+ "WHERE competition_id = 'CHI1';")
	assert_true(_breach_ids(SeasonGeometryConstraintScopes.collect("pyramid")).has("C-GEOM-04"),
		"an unbalanced Chilean pair was not caught")


func _shuffled(rows: Array, rng: RandomNumberGenerator) -> Array:
	var out: Array = rows.duplicate(true)
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var keep: Variant = out[i]
		out[i] = out[j]
		out[j] = keep
	for i in range(out.size()):
		(out[i] as Dictionary)["position"] = i + 1
	return out


func _assert_plan_whole(planned: Dictionary, holder: String, cups: Dictionary, label: String) -> void:
	var seen := {}
	var field := {}
	for competition_id in ["LIB", "SUD"]:
		var by_round: Dictionary = planned[competition_id]
		for round_id in by_round.keys():
			for row in (by_round[round_id] as Array):
				var club := str((row as Dictionary)["club_id"])
				assert_false(seen.has(club), "%s: %s entered twice" % [label, club])
				seen[club] = true
				var iso := _country(club)
				var stub := int(PLDatabase.row("SELECT stub FROM club WHERE id = ?;", [club])
					.get("stub", 0)) != 0
				assert_eq(stub, STUB_NATIONS.has(iso), "%s: %s (%s) has the wrong kind"
					% [label, club, iso])
				if competition_id == "LIB":
					field[iso] = int(field.get(iso, 0)) + 1
	var holders := {} if holder == "" else {_country(holder): 1}
	var report := ConmebolAccessConstraints.scan("access",
		{"enabled": true, "field": field, "title_holder": holders})
	assert_true(bool(report.get("ok", false)), "%s: %s" % [label, JSON.stringify(report)])
	var gs: Array = []
	for row in ((planned["LIB"] as Dictionary)["GS"] as Array):
		gs.append(str((row as Dictionary)["club_id"]))
	for iso in cups.keys():
		var cup_club := str((cups[iso] as Dictionary)["club_id"])
		assert_true(gs.has(cup_club), "%s: the %s cup winner missed the group stage"
			% [label, iso])


func test_seeded_conmebol_plans_keep_six_real_nations_and_four_stub_nations() -> void:
	var season = _fresh("sa_conm_fuzz")
	var base := CompetitionProjectionConmebol.tables(season)
	assert_eq(base.size(), 4, "the four new top flights are not the live CONMEBOL tables")
	var reserve := ConmebolAccessConstraints.scan("reserve")
	assert_true(bool(reserve.get("ok", false)), "the stub reserve breached: %s"
		% JSON.stringify(reserve))
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for iteration in range(FUZZ_ITERATIONS):
		var tables := {}
		var cups := {}
		for iso in base.keys():
			if rng.randf() < 0.25:
				continue
			var entry: Dictionary = base[iso]
			var rows := _shuffled(entry["rows"] as Array, rng)
			tables[iso] = {"league_id": entry["league_id"], "rows": rows}
			if rng.randf() < 0.5:
				var pick := str((rows[rng.randi_range(0, rows.size() - 1)] as Dictionary)["club_id"])
				cups[iso] = {"club_id": pick, "cup_id": CUP_OF[iso]}
		var holder := ""
		if not tables.is_empty() and rng.randf() < 0.5:
			var keys: Array = tables.keys()
			var rows: Array = (tables[keys[rng.randi_range(0, keys.size() - 1)]] as Dictionary)["rows"]
			holder = str((rows[rng.randi_range(0, rows.size() - 1)] as Dictionary)["club_id"])
		var overrides := {"cup_winners": cups, "LIB_holder": holder, "SUD_holder": ""}
		_assert_plan_whole(LeagueConmebolEntries.plan(season, tables, overrides), holder, cups,
			"plan %d" % iteration)


func test_the_projection_matches_the_rollover_entries() -> void:
	var season = _fresh("sa_conm_projection")
	TestSeasonMint.mark_finished(season)
	var projected: Array = []
	for competition_id in ["LIB", "SUD"]:
		for row in CompetitionProjectionConmebol.field(season, competition_id):
			projected.append("%s|%s|%s" % [competition_id, str((row as Dictionary)["round"]),
				str((row as Dictionary)["club_id"])])
	SeasonArchive.write(season, 0)
	LeagueConmebolEntries.regenerate(season, 0)
	var written: Array = []
	for row in PLDatabase.rows(
			"SELECT competition_id, role, member_id FROM competition_member "
			+ "WHERE competition_id IN ('LIB', 'SUD') AND member_kind = 'club' "
			+ "AND role NOT LIKE 'drop:%' ORDER BY competition_id, role, member_id;"):
		written.append("%s|%s|%s" % [str(row["competition_id"]), str(row["role"]),
			str(row["member_id"])])
	assert_gte(written.size(), 40, "the rollover wrote too few continental entrants")
	var report := ConmebolAccessConstraints.scan("projection",
		{"enabled": true, "rollover": written, "projected": projected})
	assert_true(bool(report.get("ok", false)), "the projection drifted: %s"
		% JSON.stringify(report.get("breaches")))
	for code in ["COL", "URU", "ECU", "CHI"]:
		var top := LeagueConmebolEntries.top_flight_for(season.save, str(code))
		var leader := str((SeasonArchive.table(0, top)[0] as Dictionary)["club_id"])
		assert_true(written.has("LIB|GS|%s" % leader), "%s's champion missed the group stage" % code)
