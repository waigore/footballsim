extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_narrative_constraints")
var CACHE_DIR := TestScratch.dir("cache_test_narrative_constraints")
const SEED := 921

var season: LeagueSeason = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeason.create("Narrative Constraints", "generated", "fixture_days", SEED)
	assert_not_null(season, "the narrative constraint season was not created")


func after_all() -> void:
	if season != null:
		season.close()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _fixture() -> Dictionary:
	for raw in season.record.fixtures.all(-1, "PL"):
		var fx: Dictionary = raw
		if str(fx.get("status", "")) == "played" or str(fx.get("stage", "")) != "":
			continue
		if int(fx.get("matchday", 0)) > 19:
			continue
		return fx
	return {}


func _sides(fx: Dictionary) -> Dictionary:
	var cid := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	var hc := LineupSelection.choose(TeamData.get_team(str(fx["home_club_id"])), cid, stage)
	var ac := LineupSelection.choose(TeamData.get_team(str(fx["away_club_id"])), cid, stage)
	return {"home_xi": hc.get("xi", []), "away_xi": ac.get("xi", []),
		"home_absences": [], "away_absences": [],
		"home_stand_in": "", "away_stand_in": ""}


func _context(fx: Dictionary, sides: Dictionary) -> Dictionary:
	var ctx := MatchNarrativeContext.build(str(fx["home_club_id"]),
		str(fx["away_club_id"]), fx, season, sides)
	return ctx


func _seed_state(fx: Dictionary, sides: Dictionary) -> void:
	var starter: Dictionary = sides["home_xi"][0]
	var pid := str(starter["id"])
	var home_id := str(fx["home_club_id"])
	PLDatabase.execute(
		"INSERT INTO league_player_stat (player_id, competition_id, club_id, season_index, "
		+ "apps, goals, assists, yellow, red) VALUES (?, 'PL', ?, 1, 10, 12, 2, 3, 0) "
		+ "ON CONFLICT(player_id, competition_id, club_id) DO UPDATE SET goals = 12, "
		+ "assists = 2, apps = 10;", [pid, home_id])
	for i in range(3):
		PLDatabase.execute(
			"INSERT INTO player_form (player_id, fixture_id, kickoff, season_index, rating, "
			+ "goals, assists, yellow, red, own_goal, result) VALUES "
			+ "(?, ?, ?, 1, 7.0, 1, 0, 0, 0, 0, 'W') ON CONFLICT(player_id, fixture_id) "
			+ "DO UPDATE SET goals = 1;",
			[pid, "cf-%d" % i, "2026-12-0%d" % (i + 1)])
	PLDatabase.execute(
		"INSERT INTO league_discipline (player_id, competition_id, club_id, yellows, "
		+ "yellow_mark) VALUES (?, 'PL', ?, 4, 0) ON CONFLICT(player_id, competition_id) "
		+ "DO UPDATE SET yellows = 4, yellow_mark = 0;", [pid, home_id])
	PLDatabase.execute(
		"INSERT INTO player_history (player_id, season_index, club_id, competition_id, kind, "
		+ "from_date, to_date) VALUES (?, 1, ?, 'PL', 'spell', '2020-01-01', '2021-06-30') "
		+ "ON CONFLICT(player_id, season_index, club_id, kind) DO NOTHING;",
		[pid, str(fx["away_club_id"])])


func _clean_state(fx: Dictionary, sides: Dictionary) -> void:
	var pid := str((sides["home_xi"][0] as Dictionary)["id"])
	PLDatabase.execute(
		"DELETE FROM league_player_stat WHERE player_id = ? AND competition_id = 'PL';", [pid])
	PLDatabase.execute("DELETE FROM player_form WHERE player_id = ?;", [pid])
	PLDatabase.execute(
		"DELETE FROM league_discipline WHERE player_id = ? AND competition_id = 'PL';", [pid])
	PLDatabase.execute("DELETE FROM player_history WHERE player_id = ?;", [pid])


func test_the_narrative_context_keeps_the_same_match_seed() -> void:
	var fx := _fixture()
	var sides := _sides(fx)
	var ctx := _context(fx, sides)
	_clean_state(fx, sides)
	var payload := {
		"seed": 4242,
		"home": str(fx["home_club_id"]), "away": str(fx["away_club_id"]),
		"sides": {"home": sides["home_xi"], "away": sides["away_xi"]},
		"context": ctx,
	}
	var report := CommentaryConstraints.scan("rng", payload)
	assert_true(bool(report.get("ok", false)),
		"the narrative context changed the seeded match: %s" % str(report.get("breaches", [])))


func test_the_rng_invariant_holds_across_seeds_and_with_stakes() -> void:
	var fx := _fixture()
	var sides := _sides(fx)
	var ctx := _context(fx, sides)
	ctx["stakes_line"] = "1ST v 2ND · TITLE SIX-POINTER"
	for seed_value in [31, 47]:
		var payload := {
			"seed": seed_value,
			"home": str(fx["home_club_id"]), "away": str(fx["away_club_id"]),
			"sides": {"home": sides["home_xi"], "away": sides["away_xi"]},
			"context": ctx,
		}
		var report := CommentaryConstraints.scan("rng", payload)
		assert_true(bool(report.get("ok", false)),
			"seed %d diverged under the narrative wrapper: %s"
			% [seed_value, str(report.get("breaches", []))])


func test_truth_and_priority_pass_on_a_built_context() -> void:
	var fx := _fixture()
	var sides := _sides(fx)
	_seed_state(fx, sides)
	var ctx := _context(fx, sides)
	var truth := CommentaryConstraints.scan("truth", ctx)
	assert_true(bool(truth.get("ok", false)),
		"a built league context broke a break-card claim: %s" % str(truth.get("breaches", [])))
	var priority := CommentaryConstraints.scan("priority", ctx)
	assert_true(bool(priority.get("ok", false)),
		"a built context broke subplot ordering: %s" % str(priority.get("breaches", [])))
	var knockout := ctx.duplicate(true)
	knockout["knockout"] = true
	knockout["table"]["rows"] = []
	knockout["aggregate"] = {
		"tie_home": str(fx["home_club_id"]), "tie_away": str(fx["away_club_id"]),
		"tie_home_name": str(TeamData.get_team(str(fx["home_club_id"])).get("name", "")),
		"tie_away_name": str(TeamData.get_team(str(fx["away_club_id"])).get("name", "")),
		"tie_home_abbr": str(ctx["home_abbr"]), "tie_away_abbr": str(ctx["away_abbr"]),
		"home_goals": 1, "away_goals": 1, "leg": 2, "legs": 2, "level": true,
		"has_aggregate": true, "fixture_home": str(fx["home_club_id"]),
		"fixture_away": str(fx["away_club_id"]), "final": false,
	}
	var truth_ko := CommentaryConstraints.scan("truth", knockout)
	assert_true(bool(truth_ko.get("ok", false)),
		"knockout break claims broke truth: %s" % str(truth_ko.get("breaches", [])))
	var final_ctx := knockout.duplicate(true)
	final_ctx["final"] = true
	var truth_final := CommentaryConstraints.scan("truth", final_ctx)
	assert_true(bool(truth_final.get("ok", false)),
		"trophy break claims broke truth: %s" % str(truth_final.get("breaches", [])))
	_clean_state(fx, sides)


func test_boundary_and_priority_pass_on_friendlies_and_unavailable_players() -> void:
	var friendly := MatchNarrativeContext.build("ENG-MUN1", "ENG-MCI1", {}, null)
	var boundary := CommentaryConstraints.scan("boundary", friendly)
	assert_true(bool(boundary.get("ok", false)),
		"a friendly broke the boundary invariant: %s" % str(boundary.get("breaches", [])))
	var fx := _fixture()
	var sides := _sides(fx)
	var starter: Dictionary = sides["home_xi"][0]
	PLDatabase.execute(
		"INSERT INTO league_discipline (player_id, competition_id, club_id, yellows, "
		+ "yellow_mark) VALUES (?, 'PL', ?, 4, 0) ON CONFLICT(player_id, competition_id) "
		+ "DO UPDATE SET yellows = 4, yellow_mark = 0;",
		[starter["id"], str(fx["home_club_id"])])
	var out_sides := sides.duplicate(true)
	(out_sides["home_absences"] as Array).append({"player_id": str(starter["id"]),
		"kind": "suspension", "name": str(starter["name"]), "label": "1 MATCH"})
	var ctx := _context(fx, out_sides)
	var priority := CommentaryConstraints.scan("priority", ctx)
	assert_true(bool(priority.get("ok", false)),
		"an unavailable starter read in the subplots: %s" % str(priority.get("breaches", [])))
	for raw in ctx.get("subplots", []):
		assert_ne(str((raw as Dictionary).get("entity_id", "")), str(starter["id"]),
			"a player already shown in OUT read in the subplots")
	var boundary_ctx := CommentaryConstraints.scan("boundary", ctx)
	assert_true(bool(boundary_ctx.get("ok", false)),
		"an abandoned or live shootout broke the boundary: %s"
		% str(boundary_ctx.get("breaches", [])))
	_clean_state(fx, sides)


func test_built_claims_match_the_league_ledger() -> void:
	var fx := _fixture()
	var sides := _sides(fx)
	var ctx := _context(fx, sides)
	var table: Array = season.record.standings.table("PL")
	var ledger := {}
	for raw in table:
		var row: Dictionary = raw
		ledger[str(row.get("club_id", ""))] = row
	var by_club: Dictionary = ctx.get("table", {}).get("by_club", {})
	assert_eq(by_club.size(), ledger.size(), "the snapshot lost league clubs")
	for club in ledger.keys():
		var want: Dictionary = ledger[club]
		var got: Dictionary = by_club.get(club, {})
		assert_eq(int(got.get("position", 0)), int(want.get("position", 0)),
			"%s position disagrees with the ledger" % club)
		assert_eq(int(got.get("points", 0)), int(want.get("points", 0)),
			"%s points disagree with the ledger" % club)
		assert_eq(int(got.get("played", 0)), int(want.get("played", 0)),
			"%s played disagrees with the ledger" % club)
	var cuts: Array = ctx.get("cutoffs", [])
	assert_eq(cuts.size(), 3, "the league cut-off table lost a threshold")
	var last := YellowCards.last_matchday("PL")
	for i in range(cuts.size()):
		var want_cut: Dictionary = YellowCards.cutoffs_for(last)[i]
		var got_cut: Dictionary = cuts[i]
		assert_eq(int(got_cut.get("by", 0)), int(want_cut.get("by", 0)),
			"threshold %d disagrees with the cut-off law" % i)
	var pressure: Dictionary = ctx.get("pressure", {})
	var details := JobPressure.batch([str(fx["home_club_id"]), str(fx["away_club_id"])])
	for key in ["home", "away"]:
		var club := str(fx["home_club_id"]) if key == "home" else str(fx["away_club_id"])
		var info: Dictionary = pressure.get(key, {})
		assert_almost_eq(float(info.get("pressure", 0.0)),
			float((details.get(club, {}) as Dictionary).get("pressure", 0.0)), 0.0001,
			"%s manager pressure disagrees with the job ledger" % key)
