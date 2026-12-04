extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_uefa_live")
var CACHE_DIR := TestScratch.dir("cache_uefa_live")
const SEED := 777001

var season: LeagueSeason = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = LeagueSeason.create("_uefa_live", "generated", "fixture_days", SEED,
		["PL"], false, [], true)
	assert_not_null(season, "no live season")


func after_all() -> void:
	if season != null:
		season.close()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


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
