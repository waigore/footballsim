extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_uefa_live")
var CACHE_DIR := TestScratch.dir("cache_uefa_live")
const SEED := 777001

var season = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	UefaAccessConstraints.assert_on_breach = false
	season = TestUefaMint.create("_uefa_live", "generated", "fixture_days", SEED,
		["PL"], false, [], true)
	assert_not_null(season, "no live season")


func after_all() -> void:
	UefaAccessConstraints.assert_on_breach = true
	if season != null:
		season.close()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func test_the_seed_ships_the_ranking_tables() -> void:
	var access := PLDatabase.row("SELECT COUNT(*) AS n FROM uefa_access_rank;")
	assert_gte(int(access["n"]), 200, "the access table is not shipped")
	var priors := PLDatabase.row("SELECT COUNT(*) AS n FROM uefa_association_prior;")
	assert_eq(int(priors["n"]), 270, "the association priors are not five seasons of 54")
	var ranks := PLDatabase.row("SELECT COUNT(*) AS n FROM uefa_rank_prior;")
	assert_eq(int(ranks["n"]), 54, "the prior ranking is not 54 associations")


func test_the_prior_ranking_reproduces_the_shipped_order() -> void:
	var rank := LeagueUefaCoefficients.rank(season.save, -1)
	assert_eq(rank.size(), 54, "the prior ranking lost an association")
	assert_eq(str((rank[0] as Dictionary)["association"]), "ENG", "England is not first")
	for row in rank:
		var iso := str((row as Dictionary)["association"])
		var row_rank := PLDatabase.row(
			"SELECT rank FROM uefa_rank_prior WHERE association = ?;", [iso])
		assert_eq(int(row["rank"]), int(row_rank.get("rank", 0)),
			"%s moved from the shipped rank" % iso)


func test_the_access_table_counts_match_the_shipped_list() -> void:
	LeagueUefaAccess.bootstrap(season.save, 1)
	var bound := LeagueUefaAccess.binding(season.save, 1)
	assert_false(bound.is_empty(), "season one has no binding")
	for cid in LeagueUefa.IDS:
		var competition_id := str(cid)
		assert_true(bound.has(competition_id), "%s is not bound" % competition_id)
		var shipped := _shipped_counts(competition_id)
		var bound_counts := _bound_counts(bound[competition_id])
		for round_id in shipped.keys():
			if resource_game(round_id):
				assert_eq(int(bound_counts.get(round_id, 0)), int(shipped[round_id]),
					"%s %s drifted from the shipped list" % [competition_id, round_id])


func resource_game(_round_id: String) -> bool:
	return true


func test_every_league_phase_draws_exactly_thirty_six() -> void:
	for cid in LeagueUefa.IDS:
		_run_to(str(cid), LeagueUefa.LEAGUE_STAGE)
		var built := LeagueUefaLeaguePhase.composition(str(cid))
		print("LP %s direct=%d winners=%d drops=%d clubs=%d need=%d" % [str(cid),
			(built["direct"] as Array).size(), (built["winners"] as Array).size(),
			(built["drops"] as Array).size(), (built["clubs"] as Array).size(),
			int(built["need"])])
		var table := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM league_table WHERE competition_id = ?;", [str(cid)])
		assert_eq(int(table["n"]), 36, "%s league phase is not 36 clubs" % cid)


func test_a_gained_place_never_needs_a_minted_club() -> void:
	for iso in ["SMR", "AND", "GIB"]:
		var reserve := PLDatabase.rows(
			"SELECT id FROM club WHERE country = ? AND competition_id IN ('UCL','UEL','UECL');",
			[iso])
		assert_gte(reserve.size(), 1, "%s has no authored clubs to enter" % iso)


func test_slot_kind_keys_still_fill_and_read_bound() -> void:
	LeagueUefaAccess.bootstrap(season.save, 1)
	var places: Array = []
	for i in range(18):
		places.append("NED-T%d" % i)
	var eng_places: Array = ["ENG-A", "ENG-B", "ENG-C", "ENG-D"]
	var rounds := {
		"LP|place": {"round": "LP", "slots": 1, "source": "base", "slot_kind": "place"},
		"Q2MP|playoff": {"round": "Q2MP", "slots": 1, "source": "base", "slot_kind": "playoff"},
	}
	var filled := LeagueEuropePicks.fill("NED", "UECL", rounds, places,
		{"_europe_playoff_winner": str(places[7])})
	assert_gte(filled.size(), 2, "compound round keys did not fill")
	var playoff := LeagueEuropePicks.draw("NED", "Q2MP", "base", "playoff", places, {},
		"ER", "UECL", {"_europe_playoff_winner": str(places[7])})
	assert_eq(str(playoff.get("kind", "")), "playoff", "the play-off slot did not draw")
	var dutch_cup := LeagueEuropePicks.draw("NED", "LP", "base", "cup", places, {},
		"ER", "UEL", {"KNVB": str(places[1])})
	assert_eq(str(dutch_cup.get("kind", "")), "cup", "the Dutch cup slot did not draw")
	var eng_cup := LeagueEuropePicks.draw("ENG", "LP", "base", "cup", eng_places, {},
		"PL", "UEL", {"FAC": "ENG-C"})
	assert_eq(str(eng_cup.get("kind", "")), "cup", "the FA Cup slot did not draw")
	assert_eq(str(eng_cup.get("club", "")), "ENG-C", "the FA Cup winner was not kept")
	assert_eq(LeagueEuropePicks.cup_of("ENG", "UEL", "LP"), "FAC",
		"England does not read its own FA Cup")
	assert_eq(LeagueEuropePicks.cup_of("FRA", "UEL", "LP"), "CDF",
		"France does not read its own Coupe de France")
	assert_eq(LeagueEuropePicks.cup_of("ESP", "UEL", "LP"), "CDR",
		"Spain does not read its own Copa del Rey")
	var french_cup := LeagueEuropePicks.draw("FRA", "LP", "base", "cup", places, {},
		"FL", "UEL", {"CDF": "FRA-T11"})
	assert_eq(str(french_cup.get("kind", "")), "cup", "the Coupe de France slot did not draw")
	assert_eq(str(french_cup.get("club", "")), "FRA-T11", "the Coupe de France winner was not kept")
	var french_end := places.duplicate()
	french_end.append("ENG-X")
	var foreign_playoff := LeagueEuropePicks.draw("FRA", "Q2MP", "base", "playoff",
		french_end, {}, "FL", "UECL", {"_europe_playoff_winner": "ENG-X"})
	assert_ne(str(foreign_playoff.get("club", "")), "ENG-X",
		"France consumed another association's play-off winner")
	assert_eq(str(foreign_playoff.get("kind", "")), "place",
		"a non-Netherlands play-off slot did not cascade to a league place")
	var ctx := UefaAccessConstraints.context(season.save, 0)
	assert_false(ctx.is_empty(), "live access lost its constraint context")
	assert_false((ctx.get("bound", {}) as Dictionary).is_empty(),
		"bound slots did not aggregate by round")


func _run_to(competition_id: String, last: String) -> void:
	for rid in LeagueUefa.round_ids(competition_id):
		var round_id := str(rid)
		if not LeagueUefa.has_stage(competition_id, round_id):
			continue
		_settle(competition_id, round_id)
		if round_id == last:
			return


func _settle(competition_id: String, round_id: String) -> void:
	if round_id == LeagueUefa.LEAGUE_STAGE:
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
			+ "WHERE competition_id = ? AND stage = ?;", [competition_id, round_id])
		season.record.standings.recompute()
	else:
		PLDatabase.execute(
			"UPDATE cup_tie SET home_goals = 2, away_goals = 1, winner_club_id = home_club_id "
			+ "WHERE competition_id = ? AND round_id = ?;", [competition_id, round_id])
		if LeagueEurope.KO_ROUNDS.has(round_id):
			LeagueUefaKnockout.after_round(season, competition_id, round_id)
	LeagueUefaState.advance(season, competition_id, round_id)


func _shipped_counts(competition_id: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT role, COUNT(*) AS n FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' GROUP BY role;", [competition_id]):
		out[str(row["role"])] = int(row["n"])
	return out


func _bound_counts(bundle: Dictionary) -> Dictionary:
	var out := {}
	for iso in bundle.keys():
		for key in (bundle[iso] as Dictionary).keys():
			var row: Dictionary = (bundle[iso] as Dictionary)[key]
			var round_id := str(row.get("round", ""))
			out[round_id] = int(out.get(round_id, 0)) + int(row["slots"])
	return out

var ledger_played := false

func test_settlement_writes_a_club_ledger() -> void:
	_play_ledger_once()
	var settled := LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	assert_true(bool(settled.get("ok", true)), "settlement refused a played competition")
	assert_gte(int(settled["written"]), 30, "settlement wrote no club rows")
	var total := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM uefa_club_coefficient WHERE season_index = 0;")
	assert_eq(int(total["n"]), int(settled["written"]), "the ledger row count drifted")
	for row in PLDatabase.rows(
			"SELECT club_id, total, match_points, bonus FROM uefa_club_coefficient "
			+ "WHERE season_index = 0;"):
		assert_gte(float(row["total"]), float(row["match_points"]),
			"%s earned less than its match points" % row["club_id"])
		assert_lte(float(row["total"]), float(row["match_points"]) + float(row["bonus"]) + 3.0,
			"%s total outran its parts by more than the minimum" % row["club_id"])


func test_the_association_coefficient_divides_by_clubs_entered() -> void:
	_play_ledger_once()
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var unmatched := 0
	for row in PLDatabase.rows(
			"SELECT association, club_points, clubs_entered, coefficient "
			+ "FROM uefa_association_coefficient WHERE season_index = 0;"):
		var expected := snappedf(float(row["club_points"]) /
			float(maxi(int(row["clubs_entered"]), 1)), 0.001)
		if absf(expected - float(row["coefficient"])) > 0.002:
			unmatched += 1
	assert_eq(unmatched, 0, "an association coefficient does not divide by clubs entered")


func test_the_five_seasons_window_is_never_short() -> void:
	_play_ledger_once()
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var five := LeagueUefaCoefficients.five_year(season.save, 0)
	assert_gte(five.size(), 50, "the five-season window lost associations")
	for iso in five.keys():
		assert_gt(float(five[iso]), 0.0, "%s read an empty five-season total" % iso)


func test_the_seeding_value_lifts_a_weak_club_to_the_association_floor() -> void:
	var club := float(2.0)
	var association := float(40.0)
	assert_almost_eq(LeagueUefaCoefficients.seeding_value(club, association), 8.0, 0.0001,
		"the association floor did not lift a weak club")
	assert_almost_eq(LeagueUefaCoefficients.seeding_value(association, club), 40.0, 0.0001,
		"a strong club took the floor instead of its own total")


func test_the_pots_read_monotonic_in_the_seeding_value() -> void:
	_play_ledger_once()
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var clubs: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT club_id FROM uefa_club_coefficient WHERE season_index = 0;"):
		clubs.append(str(row["club_id"]))
	var values := LeagueUefaCoefficients.seeding_values(season.save, 0)
	var order := LeagueUefaPots.ranked(season.save, "UCL", 0, clubs)
	for index in range(1, order.size()):
		var previous := float(values.get(str(order[index - 1]), 0.0))
		var current := float(values.get(str(order[index]), 0.0))
		assert_gte(previous + 0.0001, current,
			"the pot order climbs above a better seeding value at %d" % index)


func test_a_reload_reproduces_the_ledger() -> void:
	_play_ledger_once()
	LeagueUefaCoefficients.settle(season.save, "UCL", 0)
	var before := PLDatabase.rows(
		"SELECT club_id, total FROM uefa_club_coefficient WHERE season_index = 0 "
		+ "ORDER BY club_id;")
	season.save.reload()
	var after := PLDatabase.rows(
		"SELECT club_id, total FROM uefa_club_coefficient WHERE season_index = 0 "
		+ "ORDER BY club_id;")
	assert_eq(before.size(), after.size(), "a reload changed the ledger row count")
	for index in range(before.size()):
		assert_eq(float((before[index] as Dictionary)["total"]),
			float((after[index] as Dictionary)["total"]),
			"a reload changed a club's coefficient")


func _play_ledger_once() -> void:
	if ledger_played:
		return
	_play_ledger_through("UCL")
	ledger_played = true


func _play_ledger_through(competition_id: String) -> void:
	TestUefaMint.until_stage(season, competition_id, LeagueUefa.LEAGUE_STAGE)
	for rid in LeagueUefa.round_ids(competition_id):
		var round_id := str(rid)
		if not LeagueUefa.has_stage(competition_id, round_id):
			continue
		_play_ledger(competition_id, round_id)


func _play_ledger(competition_id: String, round_id: String) -> void:
	if round_id == LeagueUefa.LEAGUE_STAGE:
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
			+ "WHERE competition_id = ? AND stage = ?;", [competition_id, round_id])
		season.record.standings.recompute()
	else:
		PLDatabase.execute(
			"UPDATE cup_tie SET home_goals = 2, away_goals = 1, winner_club_id = home_club_id "
			+ "WHERE competition_id = ? AND round_id = ?;", [competition_id, round_id])
		if LeagueEurope.KO_ROUNDS.has(round_id):
			LeagueUefaKnockout.after_round(season, competition_id, round_id)

const PLANT_PATH := "res://data/uefa_access_plants.json"


func test_the_registry_counts_the_fourteen_predicates() -> void:
	var counts := ConstraintRegistry.counts("uefa_access")
	assert_eq(int(counts["total"]), 14, "the uefa-access registry should hold fourteen predicates")
	assert_eq(int(counts["checked"]), 14, "every tiered uefa-access predicate counts as checked")
	assert_eq(int(counts["deferred"]), 0, "no uefa-access predicate is deferred")


func test_the_oracle_names_its_scopes_and_ids() -> void:
	var scopes: Array = UefaAccessConstraints.SCOPES
	for scope in ["access", "composition", "pots", "ledger", "lag", "reserve", "priors",
			"projection", "read_only", "window", "club_priors", "world_qualification"]:
		assert_true(scopes.has(scope), "the oracle lost the %s scope" % scope)
	var ids: Array = UefaAccessConstraints.checked_ids()
	assert_eq(ids.size(), 14, "the oracle lost a checked id")
	for raw_id in ids:
		assert_true(str(raw_id).begins_with("C-UEFA-"), "a checked id left the family")


func test_an_unknown_scope_reads_red() -> void:
	var report := UefaAccessConstraints.scan("moon", {})
	assert_false(bool(report.get("ok", true)), "an unknown scope read green")


func test_an_empty_context_reads_green() -> void:
	UefaAccessConstraints.assert_on_breach = false
	var report := UefaAccessConstraints.scan("access", {})
	UefaAccessConstraints.assert_on_breach = true
	assert_true(bool(report.get("ok", false)), "an empty access context read red")


func test_a_drifted_place_count_reads_red() -> void:
	UefaAccessConstraints.assert_on_breach = false
	var report := UefaAccessConstraints.scan("access", {
		"expected": {"UCL|Q1": 28}, "bound": {"UCL|Q1": 27}})
	UefaAccessConstraints.assert_on_breach = true
	assert_false(bool(report.get("ok", true)), "a drifted place count read green")
	assert_eq(int(report.get("count", 0)), 1, "the drifted count did not report one breach")


func test_a_wrong_lag_reads_red() -> void:
	UefaAccessConstraints.assert_on_breach = false
	var report := UefaAccessConstraints.scan("lag", {
		"played": 0, "base_season": 1, "honour_season": 1})
	UefaAccessConstraints.assert_on_breach = true
	assert_false(bool(report.get("ok", true)), "a wrong base lag read green")


func test_a_short_league_phase_reads_red() -> void:
	UefaAccessConstraints.assert_on_breach = false
	var report := UefaAccessConstraints.scan("composition", {
		"need": 36, "direct": 29, "winners": 4, "drops": 0,
		"title_holders": {"UCL": "ENG-MCI1", "UEL": "ENG-ARS1"}})
	UefaAccessConstraints.assert_on_breach = true
	assert_false(bool(report.get("ok", true)), "a 33-club league phase read green")


func test_the_plants_are_known_shape() -> void:
	var text := FileAccess.get_file_as_string(PLANT_PATH)
	var parsed: Variant = JSON.parse_string(text)
	assert_true(parsed is Dictionary, "the plant corpus is not JSON")
	var plants: Array = (parsed as Dictionary).get("plants", [])
	assert_gte(plants.size(), 18, "the plant corpus lost a plant")
	var controls := 0
	for plant in plants:
		if bool((plant as Dictionary).get("miss", false)):
			controls += 1
	assert_eq(controls, 1, "the corpus should hold exactly one control plant")


func test_every_scope_reads_green_on_a_clean_reading() -> void:
	UefaAccessConstraints.assert_on_breach = false
	var clean := {
		"expected": {"UCL|Q1": 28}, "bound": {"UCL|Q1": 28},
		"eps": ["ENG", "ESP"], "title_holders": {"UCL": "ENG-MCI1", "UEL": "ENG-ARS1"},
		"need": 36, "direct": 24, "winners": 8, "drops": 0, "honours": 4,
		"order": ["ENG-MCI1", "ENG-ARS1"], "values": {"ENG-MCI1": 40.0, "ENG-ARS1": 20.0},
		"points": 20.0, "clubs": 2, "coefficient": 10.0,
		"played": 0, "base_season": 2, "honour_season": 1,
		"reserve": 6, "places": 5,
		"shipped": {"UCL|Q1": 28}, "derived": {"UCL|Q1": 28},
		"projected": {"ENG-MCI1": "UCL|LP|place"},
		"rollover": {"ENG-MCI1": "UCL|LP|place"},
		"writes": 0,
		"world": true, "carried": [], "entries": {},
		"season_index": 0, "settled": false,
		"association_window": {"start": -5, "end": -1},
		"club_window": {"start": -5, "end": -1},
		"seeded_priors": {
			"association_five": {"ENG": 40.0},
			"club_totals": {"A": 30.0, "B": 20.0, "C": 5.0, "D": 3.0},
			"club_association": {"A": "ENG", "B": "ENG", "C": "ENG", "D": "ENG"},
			"direct": ["A", "B"], "weak": ["C"], "reserve": ["D"],
		},
	}
	for scope in ["access", "composition", "pots", "ledger", "lag", "reserve", "priors",
			"projection", "read_only", "window", "club_priors", "world_qualification"]:
		var report := UefaAccessConstraints.scan(str(scope), clean)
		assert_true(bool(report.get("ok", false)), "%s read red on a clean reading" % scope)
	UefaAccessConstraints.assert_on_breach = true


func test_every_scope_can_report_its_breach() -> void:
	UefaAccessConstraints.assert_on_breach = false
	var readings := {
		"access": {"expected": {"UCL|Q1": 28}, "bound": {},
			"eps": ["ENG", "ESP", "ITA"], "title_holders": {}},
		"composition": {"need": 36, "direct": 20, "winners": 3, "drops": 0,
			"title_holders": {"UCL": "", "UEL": ""}},
		"pots": {"order": ["A", "B"], "values": {"A": 1.0, "B": 9.0}},
		"ledger": {"points": 20.0, "clubs": 2, "coefficient": 99.0},
		"lag": {"played": 0, "base_season": 1, "honour_season": 5},
		"reserve": {"reserve": 1, "places": 9},
		"priors": {"shipped": {"UCL|Q1": 28}, "derived": {"UCL|Q1": 2}},
		"projection": {"projected": {"ENG-MCI1": "UCL|LP|place"}},
		"read_only": {"writes": 2},
		"window": {"season_index": 0, "settled": false,
			"association_window": {"start": -4, "end": 0},
			"club_window": {"start": -5, "end": -1}},
		"club_priors": {"seeded_priors": {
			"association_five": {"ENG": 40.0}, "club_totals": {"A": 2.0},
			"club_association": {"A": "ENG"},
			"direct": ["A"], "weak": [], "reserve": []}},
		"world_qualification": {"world": true, "played": 0, "carried": ["ENG"]},
	}
	for scope in readings.keys():
		var report := UefaAccessConstraints.scan(str(scope), readings[scope])
		assert_false(bool(report.get("ok", true)), "%s did not report its breach" % scope)
	UefaAccessConstraints.assert_on_breach = true


func test_the_projection_plants_are_caught() -> void:
	UefaAccessConstraints.assert_on_breach = false
	ConmebolAccessConstraints.assert_on_breach = false
	SeasonGeometryConstraints.assert_on_breach = false
	for spec in TestPlants.all("res://data/uefa_access_plants.json"):
		var scope := TestPlants.scope(spec)
		if scope != "projection" and scope != "read_only":
			continue
		var report := UefaAccessConstraints.scan(scope, TestPlants.overrides(spec))
		assert_false(bool(report.get("ok", true)),
			"the %s plant read green" % str((spec as Dictionary).get("name", "")))
		assert_true(_ids(report).has(str(TestPlants.expected(spec)[0])),
			"the %s plant named another predicate" % str((spec as Dictionary).get("name", "")))
	for spec in TestPlants.all("res://data/conmebol_access_plants.json"):
		if TestPlants.scope(spec) != "projection":
			continue
		var report := ConmebolAccessConstraints.scan("projection", TestPlants.overrides(spec))
		assert_false(bool(report.get("ok", true)),
			"the %s plant read green" % str((spec as Dictionary).get("name", "")))
	for spec in TestPlants.all("res://data/season_geometry_plants.json"):
		if TestPlants.scope(spec) != "projection":
			continue
		var report := SeasonGeometryConstraints.scan("projection", TestPlants.overrides(spec))
		assert_false(bool(report.get("ok", true)),
			"the %s plant read green" % str((spec as Dictionary).get("name", "")))
	UefaAccessConstraints.assert_on_breach = true
	ConmebolAccessConstraints.assert_on_breach = true
	SeasonGeometryConstraints.assert_on_breach = true


func test_the_window_and_prior_plants_are_caught() -> void:
	UefaAccessConstraints.assert_on_breach = false
	for spec in TestPlants.all("res://data/uefa_access_plants.json"):
		var scope := TestPlants.scope(spec)
		if scope != "window" and scope != "club_priors":
			continue
		var report := UefaAccessConstraints.scan(scope, TestPlants.overrides(spec))
		assert_false(bool(report.get("ok", true)),
			"the %s plant read green" % str((spec as Dictionary).get("name", "")))
		assert_true(_ids(report).has(str(TestPlants.expected(spec)[0])),
			"the %s plant named another predicate" % str((spec as Dictionary).get("name", "")))
	UefaAccessConstraints.assert_on_breach = true


func test_the_world_qualification_plants_are_caught() -> void:
	UefaAccessConstraints.assert_on_breach = false
	for spec in TestPlants.all("res://data/uefa_access_plants.json"):
		if TestPlants.scope(spec) != "world_qualification":
			continue
		var report := UefaAccessConstraints.scan("world_qualification", TestPlants.overrides(spec))
		assert_false(bool(report.get("ok", true)),
			"the %s plant read green" % str((spec as Dictionary).get("name", "")))
		assert_true(_ids(report).has(str(TestPlants.expected(spec)[0])),
			"the %s plant named another predicate" % str((spec as Dictionary).get("name", "")))
	UefaAccessConstraints.assert_on_breach = true


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		out.append(str((item as Dictionary).get("id", "")))
	return out
