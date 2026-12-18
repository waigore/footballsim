extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_match_narrative")
var CACHE_DIR := TestScratch.dir("cache_test_match_narrative")
const SEED := 919

var season: LeagueSeason = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeason.create("Narrative Season", "generated", "fixture_days", SEED)
	assert_not_null(season, "the narrative season was not created")


func after_all() -> void:
	if season != null:
		season.close()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _pending(comp: String = "PL", max_matchday: int = 38) -> Dictionary:
	for raw in season.record.fixtures.all(-1, comp):
		var fx: Dictionary = raw
		if str(fx.get("status", "")) == "played":
			continue
		if str(fx.get("stage", "")) != "":
			continue
		if int(fx.get("matchday", 0)) > max_matchday:
			continue
		return fx
	return {}


func _sides(fx: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var cid := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	var home := TeamData.get_team(str(fx["home_club_id"]))
	var away := TeamData.get_team(str(fx["away_club_id"]))
	var hc := LineupSelection.choose(home, cid, stage)
	var ac := LineupSelection.choose(away, cid, stage)
	var out := {
		"home_xi": hc.get("xi", []), "away_xi": ac.get("xi", []),
		"home_absences": [], "away_absences": [],
		"home_stand_in": "", "away_stand_in": "",
	}
	out.merge(extra, true)
	return out


func _build(fx: Dictionary, sides: Dictionary = {}) -> Dictionary:
	return MatchNarrativeContext.build(str(fx["home_club_id"]),
		str(fx["away_club_id"]), fx, season, sides)


func _priority_ctx() -> Dictionary:
	var players := {
		"p1": {"player_id": "p1", "name": "Striker", "club_id": "H1",
			"club_name": "Home Club", "team_abbr": "HOM", "goals": 9, "assists": 2},
		"p2": {"player_id": "p2", "name": "Rival", "club_id": "A1",
			"club_name": "Away Club", "team_abbr": "AWY", "goals": 9, "assists": 1},
	}
	var ranked := [players["p1"], players["p2"]]
	return {
		"friendly": false,
		"competition_id": "PL", "competition_kind": "league",
		"league": true, "league_stage": true, "knockout": false,
		"stage": "", "final": false, "matchday": 10, "date": "2026-12-20",
		"home_id": "H1", "away_id": "A1",
		"home_name": "Home Club", "away_name": "Away Club",
		"home_abbr": "HOM", "away_abbr": "AWY",
		"home_short": "HOM", "away_short": "AWY",
		"derby": false,
		"table": {
			"rows": [
				{"club_id": "OTH", "club_name": "Other", "club_abbr": "OTH",
					"played": 10, "won": 3, "drawn": 2, "lost": 5, "gf": 10,
					"ga": 10, "points": 11, "position": 1},
				{"club_id": "H1", "club_name": "Home Club", "club_abbr": "HOM",
					"played": 10, "won": 3, "drawn": 0, "lost": 7, "gf": 8,
					"ga": 6, "points": 9, "position": 2},
				{"club_id": "A1", "club_name": "Away Club", "club_abbr": "AWY",
					"played": 10, "won": 3, "drawn": 0, "lost": 7, "gf": 7,
					"ga": 9, "points": 9, "position": 3},
			],
			"by_club": {"OTH": {"position": 1}, "H1": {"position": 2},
				"A1": {"position": 3}},
			"wins_first": false, "competition_id": "PL",
		},
		"home_position": 2, "away_position": 3,
		"win_points": 3, "draw_points": 1, "relegation_places": 3,
		"aggregate": {
			"tie_home": "H1", "tie_away": "A1",
			"tie_home_name": "Home Club", "tie_away_name": "Away Club",
			"tie_home_abbr": "HOM", "tie_away_abbr": "AWY",
			"home_goals": 1, "away_goals": 1, "leg": 2, "legs": 2,
			"level": true, "has_aggregate": true,
			"fixture_home": "H1", "fixture_away": "A1", "final": false,
		},
		"streaks": {"home": {}, "away": {}},
		"pressure": {
			"home": {"club_id": "H1", "club_name": "Home Club", "club_abbr": "HOM",
				"manager": "M. Boss", "band": "under_pressure", "pressure": 0.7,
				"played": 10},
			"away": {"club_id": "A1", "club_name": "Away Club", "club_abbr": "AWY",
				"manager": "A. Other", "band": "secure", "pressure": 0.0,
				"played": 10},
		},
		"scoring": {"players": players, "ranked": ranked, "leader": players["p1"],
			"clear": 0},
		"race_totals": {"HOM|Striker": 9, "AWY|Rival": 9},
		"squad_by_key": {
			"HOM|Striker": {"player_id": "p1", "name": "Striker",
				"team_short": "HOM", "goals": 9, "assists": 2,
				"reunion": {"former_club_id": "A1", "former_club_name": "Away Club",
					"former_club_abbr": "AWY"}},
		},
		"reunion_by_key": {
			"HOM|Striker": {"former_club_id": "A1", "former_club_name": "Away Club",
				"former_club_abbr": "AWY"},
		},
		"discipline": {
			"Striker": {"player_id": "p1", "yellows": 4, "yellow_mark": 0,
				"club_id": "H1", "team_short": "HOM"},
		},
		"cutoffs": [
			{"cards": 5, "stated": 19, "by": 19, "ban": 1, "last": 38},
			{"cards": 10, "stated": 32, "by": 32, "ban": 2, "last": 38},
			{"cards": 15, "stated": 0, "by": 38, "ban": 3, "last": 38},
		],
		"last_matchday": 38, "milestones": [10, 20, 30, 40],
		"home_starters": [], "away_starters": [],
		"news_tag": "", "news_detail": "", "stakes_line": "", "subplots": [],
	}


func _goal_fields(hg: int = 1, ag: int = 0) -> Dictionary:
	return {"player": "Striker", "assist": "", "own_goal": false, "penalty": false,
		"team_short": "HOM", "other_short": "AWY", "home_short": "HOM",
		"away_short": "AWY", "home_goals": hg, "away_goals": ag, "minute": 30}


func _starter(pid: String, name: String, club: String, abbr: String,
		extra: Dictionary = {}) -> Dictionary:
	var out := {"player_id": pid, "name": name, "club_id": club,
		"team_short": abbr, "eligible": true, "goals": 0, "assists": 0,
		"hot_last5": 0, "reunion": {}, "tightrope": {}}
	out.merge(extra, true)
	return out


func test_a_standalone_friendly_is_an_exhibition_context() -> void:
	var ctx := MatchNarrativeContext.build("ENG-MUN1", "ENG-MCI1", {}, null)
	assert_true(bool(ctx.get("friendly", false)), "a standalone friendly is not an exhibition")
	assert_eq(str(ctx.get("stakes_line", "")), "", "a friendly carried stakes copy")
	assert_true((ctx.get("subplots", []) as Array).is_empty(), "a friendly carried subplots")
	assert_eq(str(ctx.get("news_tag", "")), "", "a friendly carried a competitive news tag")
	var fields := {"team_name": "Manchester United", "a_short": "MUN", "a_score": 1,
		"b_short": "MCI", "b_score": 0}
	var narrator := CommentaryContext.narrator(ctx)
	for kind in ["kickoff", "goal", "card", "half_time", "full_time"]:
		assert_eq(str(narrator.call(kind, 5, fields)),
			CommentaryRender.render(kind, 5, fields),
			"a friendly changed its %s line" % kind)
	for phase in ["half_time", "et_break", "full_time"]:
		assert_eq(CommentaryContext.break_line(ctx, phase,
			{"home_goals": 1, "away_goals": 0, "abandoned": false}), "",
			"a friendly printed a %s consequence" % phase)


func test_a_season_friendly_degrades_like_a_standalone_friendly() -> void:
	PLDatabase.execute(
		"INSERT INTO competition (id, name, short_name, season_label, country, rules) "
		+ "VALUES ('FRT', 'Friendly', 'FRT', '', 'ENG', '{\"kind\":\"friendly\"}') "
		+ "ON CONFLICT(id) DO UPDATE SET rules = excluded.rules;")
	PLRepository.shared().invalidate()
	var fx := {"id": "FRT-test", "competition_id": "FRT", "matchday": 0,
		"kickoff": "2026-08-01", "home_club_id": "ENG-MUN1",
		"away_club_id": "ENG-MCI1", "stage": "", "leg": 1}
	var ctx := MatchNarrativeContext.build("ENG-MUN1", "ENG-MCI1", fx, season, {})
	assert_true(bool(ctx.get("friendly", false)), "a season friendly is not an exhibition")
	assert_eq(str(ctx.get("stakes_line", "")), "", "a season friendly carried stakes copy")
	assert_true((ctx.get("subplots", []) as Array).is_empty(),
		"a season friendly carried subplots")
	assert_eq(CommentaryContext.break_line(ctx, "full_time",
		{"home_goals": 2, "away_goals": 1, "abandoned": false}), "",
		"a season friendly printed a full-time consequence")
	PLDatabase.execute("DELETE FROM competition WHERE id = 'FRT';")
	PLRepository.shared().invalidate()


func test_a_league_context_carries_the_snapshot_and_subplots() -> void:
	var fx := _pending("PL")
	assert_false(fx.is_empty(), "the season has no pending league fixture")
	var sides := _sides(fx)
	var ctx := _build(fx, sides)
	assert_false(bool(ctx.get("friendly", true)), "a league context read as a friendly")
	assert_eq(str(ctx.get("competition_id", "")), "PL", "the context lost its competition")
	assert_true(bool(ctx.get("league", false)), "a league fixture is not a league context")
	assert_gte((ctx.get("table", {}).get("rows", []) as Array).size(), 10,
		"the table snapshot is missing")
	assert_gt(int(ctx.get("home_position", 0)), 0, "the home place is missing")
	var again := _build(fx, sides)
	assert_eq(var_to_str(ctx), var_to_str(again),
		"two reads of the same briefing built different contexts")
	var tag := str(ctx.get("news_tag", ""))
	assert_true(tag in ["DERBY", "TITLE RACE", "RELEGATION", "HOT SEAT", "STREAK", ""],
		"a league news tag is off the priority list: %s" % tag)


func test_the_table_projection_follows_the_league_tiebreak() -> void:
	var ctx := _priority_ctx()
	var win := CommentaryConsequences.project_positions(ctx, 1, 0)
	assert_eq(int(win.get("H1", 0)), 1, "a home win did not take the top spot")
	assert_eq(int(win.get("OTH", 0)), 2, "the home win did not push the leader down")
	assert_eq(int(win.get("A1", 0)), 3, "a home loss did not keep the away side third")
	var draw := CommentaryConsequences.project_positions(ctx, 0, 0)
	assert_eq(int(draw.get("H1", 0)), 2, "a draw moved the home side")
	assert_eq(int(draw.get("A1", 0)), 3, "a draw moved the away side")
	var away := CommentaryConsequences.project_positions(ctx, 0, 2)
	assert_eq(int(away.get("A1", 0)), 1, "an away win did not lift the away side to the top")
	assert_eq(int(away.get("OTH", 0)), 2, "an away win did not push the old leader down")
	assert_eq(int(away.get("H1", 0)), 3, "an away defeat did not drop the home side")


func test_a_player_one_yellow_from_a_ban_reads_in_the_briefing_and_card() -> void:
	var fx := _pending("PL", 19)
	assert_false(fx.is_empty(), "no early league fixture was available")
	var sides := _sides(fx)
	var xi: Array = sides["home_xi"]
	var starter: Dictionary = xi[0]
	var pid := str(starter["id"])
	var name := str(starter["name"])
	PLDatabase.execute(
		"INSERT INTO league_discipline (player_id, competition_id, club_id, yellows, "
		+ "yellow_mark) VALUES (?, 'PL', ?, 4, 0) ON CONFLICT(player_id, competition_id) "
		+ "DO UPDATE SET yellows = 4, yellow_mark = 0;",
		[pid, str(fx["home_club_id"])])
	var ctx := _build(fx, sides)
	var tight: Dictionary = (ctx.get("discipline", {}) as Dictionary).get(name, {})
	assert_eq(int(tight.get("yellows", 0)), 4, "the context missed the booking count")
	var found := false
	for raw in ctx.get("subplots", []):
		var item: Dictionary = raw
		if str(item.get("category", "")) == "BAN RISK":
			found = str(item.get("entity_id", "")) == pid
	assert_true(found, "a player one yellow from a ban did not read in the briefing")
	var cc := CommentaryContext.new(ctx)
	var line := cc.narrate("card", 3, {"player": name, "card": "yellow"})
	assert_true(line.contains("5TH BOOKING, MISSES NEXT LEAGUE MATCH"),
		"a ban-triggering booking read wrong: " + line)
	var cc_two := CommentaryContext.new(ctx)
	var plain := cc_two.narrate("card", 3, {"player": name, "card": "red_second"})
	assert_false(plain.contains("BOOKING"), "a second-yellow red triggered a ban line")
	PLDatabase.execute("DELETE FROM league_discipline WHERE player_id = ? AND competition_id = 'PL';",
		[pid])


func test_booking_lines_follow_the_cutoff_law_per_threshold() -> void:
	var fx := _pending("PL", 19)
	var sides := _sides(fx)
	var starter: Dictionary = sides["home_xi"][0]
	var pid := str(starter["id"])
	var name := str(starter["name"])
	PLDatabase.execute(
		"INSERT INTO league_discipline (player_id, competition_id, club_id, yellows, "
		+ "yellow_mark) VALUES (?, 'PL', ?, 4, 0) ON CONFLICT(player_id, competition_id) "
		+ "DO UPDATE SET yellows = 4, yellow_mark = 0;",
		[pid, str(fx["home_club_id"])])
	var late := fx.duplicate(true)
	late["matchday"] = 20
	var late_ctx := _build(late, sides)
	var cc_late := CommentaryContext.new(late_ctx)
	var late_line := cc_late.narrate("card", 3, {"player": name, "card": "yellow"})
	assert_false(late_line.contains("BOOKING"),
		"a booking after the cut-off triggered a ban line: " + late_line)
	PLDatabase.execute(
		"UPDATE league_discipline SET yellows = 9, yellow_mark = 5 WHERE player_id = ? "
		+ "AND competition_id = 'PL';", [pid])
	var ctx := _build(fx, sides)
	var cc := CommentaryContext.new(ctx)
	var tenth := cc.narrate("card", 3, {"player": name, "card": "yellow"})
	assert_true(tenth.contains("10TH BOOKING, MISSES NEXT LEAGUE MATCH"),
		"the tenth booking did not read as the next cut-off: " + tenth)
	PLDatabase.execute(
		"UPDATE league_discipline SET yellows = 4, yellow_mark = 5 WHERE player_id = ? "
		+ "AND competition_id = 'PL';", [pid])
	var marked_ctx := _build(fx, sides)
	var marked := CommentaryContext.new(marked_ctx)
	var marked_line := marked.narrate("card", 3, {"player": name, "card": "yellow"})
	assert_false(marked_line.contains("BOOKING"),
		"a threshold already marked triggered a ban line: " + marked_line)
	PLDatabase.execute("DELETE FROM league_discipline WHERE player_id = ? AND competition_id = 'PL';",
		[pid])


func test_context_facts_match_the_save_league_and_player_rows() -> void:
	var fx := _pending("PL")
	var sides := _sides(fx)
	var starter: Dictionary = sides["home_xi"][0]
	var pid := str(starter["id"])
	var name := str(starter["name"])
	var home_id := str(fx["home_club_id"])
	var away_id := str(fx["away_club_id"])
	assert_ne(home_id, away_id, "the fixture used the same club twice")
	PLDatabase.execute(
		"INSERT INTO league_player_stat (player_id, competition_id, club_id, season_index, "
		+ "apps, goals, assists, yellow, red) VALUES (?, 'PL', ?, 1, 12, 12, 3, 4, 0) "
		+ "ON CONFLICT(player_id, competition_id, club_id) DO UPDATE SET "
		+ "goals = 12, assists = 3, apps = 12;", [pid, home_id])
	for i in range(3):
		PLDatabase.execute(
			"INSERT INTO player_form (player_id, fixture_id, kickoff, season_index, rating, "
			+ "goals, assists, yellow, red, own_goal, result) VALUES "
			+ "(?, ?, ?, 1, 7.0, 1, 0, 0, 0, 0, 'W') ON CONFLICT(player_id, fixture_id) "
			+ "DO UPDATE SET goals = 1;",
			[pid, "form-%d" % i, "2026-12-0%d" % (i + 1)])
	PLDatabase.execute(
		"INSERT INTO player_history (player_id, season_index, club_id, competition_id, kind, "
		+ "from_date, to_date) VALUES (?, 1, ?, 'PL', 'spell', '2020-01-01', '2021-06-30') "
		+ "ON CONFLICT(player_id, season_index, club_id, kind) DO NOTHING;",
		[pid, away_id])
	var ctx := _build(fx, sides)
	var entry := {}
	for raw in ctx.get("home_starters", []):
		var item: Dictionary = raw
		if str(item.get("player_id", "")) == pid:
			entry = item
	assert_false(entry.is_empty(), "the starting XI missed the loaded player")
	assert_eq(int(entry.get("goals", 0)), 12, "the context missed the player's season goals")
	assert_eq(int(entry.get("hot_last5", 0)), 3, "the context missed the player's hot form")
	assert_eq(str((entry.get("reunion", {}) as Dictionary).get("former_club_id", "")),
		away_id, "the context missed the former-club reunion")
	var leader: Dictionary = ctx.get("scoring", {}).get("leader", {})
	if str(leader.get("player_id", "")) == pid:
		assert_eq(int(leader.get("goals", 0)), 12, "the scoring leader lost its goals")
	var golden := false
	for raw in ctx.get("subplots", []):
		var item: Dictionary = raw
		if str(item.get("category", "")) == "GOLDEN BOOT" \
				and str(item.get("entity_id", "")) == pid:
			golden = true
	assert_true(golden, "the scoring leader did not read in the briefing subplots")
	PLDatabase.execute(
		"DELETE FROM league_player_stat WHERE player_id = ? AND competition_id = 'PL';", [pid])
	PLDatabase.execute("DELETE FROM player_form WHERE player_id = ?;", [pid])
	PLDatabase.execute(
		"DELETE FROM player_history WHERE player_id = ? AND club_id = ?;", [pid, away_id])


func test_live_goal_priority_is_a_total_order() -> void:
	var fields := _goal_fields(1, 0)
	var full := CommentaryContext.new(_priority_ctx()).narrate("goal", 7, fields)
	assert_true(full.contains("AGG 2–1, HOM AHEAD"),
		"the aggregate swing did not outrank the other stakes: " + full)
	var no_agg := _priority_ctx()
	no_agg["aggregate"] = {}
	var table_line := CommentaryContext.new(no_agg).narrate("goal", 7, fields)
	assert_true(table_line.contains("HOM UP TO 1ST AS IT STANDS"),
		"the live table swing did not rank second: " + table_line)
	var no_table := no_agg.duplicate(true)
	(no_table["table"] as Dictionary)["rows"] = []
	var milestone := CommentaryContext.new(no_table).narrate("goal", 7, fields)
	assert_true(milestone.contains("10TH GOAL OF THE SEASON"),
		"the milestone did not rank third: " + milestone)
	var no_milestone := no_table.duplicate(true)
	no_milestone["milestones"] = []
	var golden := CommentaryContext.new(no_milestone).narrate("goal", 7, fields)
	assert_true(golden.contains("GOLDEN BOOT LEAD (10 GOALS)"),
		"the Golden Boot change did not rank fourth: " + golden)
	var no_scoring := no_milestone.duplicate(true)
	(no_scoring["scoring"] as Dictionary)["ranked"] = []
	var reunion := CommentaryContext.new(no_scoring).narrate("goal", 7, fields)
	assert_true(reunion.contains("AGAINST FORMER CLUB AWY"),
		"the former-club reunion did not rank fifth: " + reunion)
	var no_reunion := no_scoring.duplicate(true)
	no_reunion["reunion_by_key"] = {}
	var lifeline := CommentaryContext.new(no_reunion).narrate("goal", 7, fields)
	assert_true(lifeline.contains("LIFELINE FOR M. BOSS"),
		"the manager lifeline did not rank sixth: " + lifeline)
	var no_lifeline := no_reunion.duplicate(true)
	((no_lifeline["pressure"] as Dictionary)["home"] as Dictionary)["band"] = "secure"
	var plain := CommentaryContext.new(no_lifeline).narrate("goal", 7, fields)
	assert_eq(plain, CommentaryRender.render("goal", 7, fields),
		"a goal with no stake did not fall back to the plain line")


func test_a_booking_ranks_after_goals_and_only_when_it_bans() -> void:
	var ctx := _priority_ctx()
	var ban := CommentaryContext.new(ctx).narrate("card", 2,
		{"player": "Striker", "card": "yellow"})
	assert_true(ban.contains("5TH BOOKING, MISSES NEXT LEAGUE MATCH"),
		"the ban-triggering booking line read wrong: " + ban)
	var safe := _priority_ctx()
	((safe["discipline"] as Dictionary)["Striker"] as Dictionary)["yellows"] = 2
	var quiet := CommentaryContext.new(safe).narrate("card", 2,
		{"player": "Striker", "card": "yellow"})
	assert_eq(quiet, CommentaryRender.render("card", 2,
		{"player": "Striker", "card": "yellow"}),
		"a booking that does not ban changed the line")
	var cup := _priority_ctx()
	cup["league"] = false
	var cup_line := CommentaryContext.new(cup).narrate("card", 2,
		{"player": "Striker", "card": "yellow"})
	assert_false(cup_line.contains("BOOKING"),
		"a cup booking claimed a league ban: " + cup_line)


func test_break_lines_frame_provisional_and_settled_claims() -> void:
	var ctx := _priority_ctx()
	var half := CommentaryContext.break_line(ctx, "half_time",
		{"home_goals": 1, "away_goals": 0, "abandoned": false})
	assert_eq(half, "AS IT STANDS: HOM LEAD 2–1 ON AGG",
		"the half-time aggregate line is not framed as provisional: " + half)
	assert_false(half.contains("UNBEATEN") or half.contains("THROUGH"),
		"Half-Time printed a settled claim")
	var level := CommentaryContext.break_line(ctx, "half_time",
		{"home_goals": 0, "away_goals": 0, "abandoned": false})
	assert_eq(level, "LEVEL ON AGGREGATE", "a level aggregate did not read level")
	var et := CommentaryContext.break_line(ctx, "et_break",
		{"home_goals": 0, "away_goals": 0, "abandoned": false})
	assert_eq(et, "AGG 1–1 · EXTRA TIME DECIDES IT",
		"the extra-time break lost the aggregate state: " + et)
	var knockout := ctx.duplicate(true)
	knockout["knockout"] = true
	var through_120 := CommentaryContext.break_line(knockout, "full_time",
		{"home_goals": 1, "away_goals": 0, "pens_home": -1, "pens_away": -1,
		"shootout_done": false, "abandoned": false})
	assert_eq(through_120, "HOM THROUGH · AWY OUT",
		"the full-time knockout line read wrong: " + through_120)
	var home_pens := CommentaryContext.break_line(knockout, "full_time",
		{"home_goals": 0, "away_goals": 0, "pens_home": 3, "pens_away": 2,
		"shootout_done": true, "abandoned": false})
	assert_eq(home_pens, "HOM THROUGH · AWY OUT",
		"the shootout winner did not decide the tie: " + home_pens)
	var away_pens := CommentaryContext.break_line(knockout, "full_time",
		{"home_goals": 0, "away_goals": 0, "pens_home": 2, "pens_away": 3,
		"shootout_done": true, "abandoned": false})
	assert_eq(away_pens, "AWY THROUGH · HOM OUT",
		"the level 120-minute score won over the shootout: " + away_pens)
	var final_ctx := knockout.duplicate(true)
	final_ctx["final"] = true
	var trophy := CommentaryContext.break_line(final_ctx, "full_time",
		{"home_goals": 1, "away_goals": 0, "pens_home": -1, "pens_away": -1,
		"shootout_done": false, "abandoned": false})
	assert_eq(trophy, "HOM WIN THE TROPHY", "the final did not read as a cup win")
	assert_eq(CommentaryContext.break_line(ctx, "shootout",
		{"home_goals": 1, "away_goals": 0, "abandoned": false}), "",
		"a live shootout printed a consequence")
	assert_eq(CommentaryContext.break_line(ctx, "full_time",
		{"home_goals": 1, "away_goals": 0, "abandoned": true}), "",
		"an abandoned match printed a consequence")


func test_a_settled_streak_and_provisional_table_read_at_full_time() -> void:
	var ctx := _priority_ctx()
	ctx["aggregate"] = {}
	ctx["knockout"] = false
	ctx["streaks"] = {"home": {"kind": "unbeaten", "run": 5, "club_abbr": "HOM",
		"club_name": "Home Club", "club_id": "H1"}, "away": {}}
	var win := CommentaryContext.break_line(ctx, "full_time",
		{"home_goals": 1, "away_goals": 0, "abandoned": false})
	assert_eq(win, "HOM UNBEATEN IN 6", "the settled streak read wrong: " + win)
	var lost := CommentaryContext.break_line(ctx, "full_time",
		{"home_goals": 0, "away_goals": 1, "abandoned": false})
	assert_false(lost.contains("UNBEATEN"), "a beaten side extended its unbeaten streak")
	ctx["streaks"] = {"home": {}, "away": {}}
	var table := CommentaryContext.break_line(ctx, "full_time",
		{"home_goals": 1, "away_goals": 0, "abandoned": false})
	assert_eq(table, "AS IT STANDS: HOM 1ST",
		"a same-day league place was not framed as provisional: " + table)
	var half := CommentaryContext.break_line(ctx, "half_time",
		{"home_goals": 1, "away_goals": 0, "abandoned": false})
	assert_eq(half, "AS IT STANDS: HOM 1ST", "the half-time table line read wrong: " + half)


func test_the_kickoff_stakes_opener_replaces_only_the_first_whistle() -> void:
	var ctx := _priority_ctx()
	ctx["stakes_line"] = "2ND v 3RD · LEVEL ON AGGREGATE"
	var cc := CommentaryContext.new(ctx)
	var fields := {"team_name": "Home Club"}
	var first := cc.narrate("kickoff", 4, fields)
	assert_eq(first, "KICK-OFF: 2ND v 3RD · LEVEL ON AGGREGATE",
		"the kick-off opener lost the stakes line: " + first)
	var second := cc.narrate("kickoff", 4, fields)
	assert_eq(second, CommentaryRender.render("kickoff", 4, fields),
		"a later kickoff repeated the stakes opener")
	assert_eq(str(cc.narrate("half_time", 4,
		{"a_short": "HOM", "a_score": 1, "b_short": "AWY", "b_score": 0})),
		"AS IT STANDS: HOM LEAD 2–1 ON AGG", "the half-time ticker lost its consequence")


func test_pre_match_news_stakes_and_subplots_follow_priority() -> void:
	var ctx := _priority_ctx()
	ctx["derby"] = true
	ctx["home_position"] = 2
	ctx["away_position"] = 3
	ctx["stakes_line"] = ""
	ctx["news_tag"] = ""
	ctx["news_detail"] = ""
	ctx["subplots"] = []
	ctx["knockout"] = true
	MatchNarrativeLines.apply(ctx)
	assert_eq(str(ctx["news_tag"]), "KNOCKOUT", "a knockout tie lost the news headline")
	ctx["knockout"] = false
	MatchNarrativeLines.apply(ctx)
	assert_eq(str(ctx["news_tag"]), "DERBY", "a derby lost the news headline to the table")
	assert_true(str(ctx["stakes_line"]).contains("LEVEL ON AGGREGATE"),
		"the stakes line dropped the aggregate hook first: %s" % str(ctx["stakes_line"]))
	ctx["aggregate"] = {}
	MatchNarrativeLines.apply(ctx)
	assert_true(str(ctx["stakes_line"]).contains("DERBY DAY"),
		"the stakes line lost the derby hook: %s" % str(ctx["stakes_line"]))
	ctx["derby"] = false
	MatchNarrativeLines.apply(ctx)
	assert_eq(str(ctx["news_tag"]), "TITLE RACE", "a top-four meeting lost the headline")
	ctx["home_position"] = 18
	ctx["away_position"] = 19
	MatchNarrativeLines.apply(ctx)
	assert_eq(str(ctx["news_tag"]), "RELEGATION", "a bottom meeting lost the headline")
	ctx["home_position"] = 8
	ctx["away_position"] = 11
	MatchNarrativeLines.apply(ctx)
	assert_eq(str(ctx["news_tag"]), "HOT SEAT", "board pressure lost the headline")
	ctx["pressure"] = {"home": {"band": "secure", "club_name": "Home Club",
		"club_abbr": "HOM"}, "away": {"band": "secure", "club_name": "Away Club",
		"club_abbr": "AWY"}}
	ctx["streaks"] = {"home": {"kind": "unbeaten", "run": 6, "club_abbr": "HOM",
		"club_name": "Home Club", "club_id": "H1"}, "away": {}}
	MatchNarrativeLines.apply(ctx)
	assert_eq(str(ctx["news_tag"]), "STREAK", "a club streak lost the headline")
	assert_true(str(ctx["stakes_line"]).contains("HOM UNBEATEN IN 6"),
		"the stakes line lost the streak: %s" % str(ctx["stakes_line"]))


func test_subplots_de_dup_news_categories_players_and_unavailable_starters() -> void:
	var p1 := _starter("p1", "Striker", "H1", "HOM", {"goals": 9})
	var p2 := _starter("p2", "Rival", "A1", "AWY", {"goals": 5, "hot_last5": 4})
	var p3 := _starter("p3", "Winger", "H1", "HOM", {"reunion": {
		"former_club_id": "A1", "former_club_name": "Away Club",
		"former_club_abbr": "AWY"}})
	var p4 := _starter("p4", "Anchor", "H1", "HOM", {"tightrope": {"cards": 5,
		"ban": 1, "by": 19, "last": 38}})
	var p5 := _starter("p5", "Ghost", "H1", "HOM", {"goals": 9,
		"tightrope": {"cards": 5, "ban": 1, "by": 19, "last": 38}})
	p5["eligible"] = false
	var ctx := _priority_ctx()
	ctx["scoring"] = {"players": {
		"p1": {"player_id": "p1", "name": "Striker", "club_id": "H1",
			"team_abbr": "HOM", "goals": 9, "assists": 0},
		"p2": {"player_id": "p2", "name": "Rival", "club_id": "A1",
			"team_abbr": "AWY", "goals": 5, "assists": 0}},
		"ranked": [
			{"player_id": "p1", "name": "Striker", "club_id": "H1",
				"team_abbr": "HOM", "goals": 9, "assists": 0},
			{"player_id": "p2", "name": "Rival", "club_id": "A1",
				"team_abbr": "AWY", "goals": 5, "assists": 0}],
		"leader": {"player_id": "p1", "goals": 9}, "clear": 4}
	ctx["home_starters"] = [p1, p3, p4, p5]
	ctx["away_starters"] = [p2]
	ctx["derby"] = false
	ctx["knockout"] = false
	ctx["aggregate"] = {"has_aggregate": true, "home_goals": 1, "away_goals": 1,
		"tie_home_abbr": "HOM", "tie_away_abbr": "AWY",
		"tie_home_name": "Home Club", "tie_away_name": "Away Club"}
	ctx["news_tag"] = ""
	ctx["subplots"] = []
	ctx["stakes_line"] = ""
	MatchNarrativeLines.apply(ctx)
	var cats: Array = []
	var ids: Array = []
	for raw in ctx["subplots"]:
		var item: Dictionary = raw
		cats.append(str(item.get("category", "")))
		if str(item.get("entity_id", "")) != "":
			ids.append(str(item.get("entity_id", "")))
	assert_true(cats.has("AGGREGATE"), "a 2nd-leg aggregate did not read in the subplots")
	assert_true(cats.has("GOLDEN BOOT"), "the scoring leader did not read in the subplots")
	assert_true(cats.has("HOT FORM"), "a hot-form starter did not read in the subplots")
	assert_true(cats.has("REUNION"), "a former-club starter did not read in the subplots")
	assert_true(cats.has("BAN RISK"), "a ban-risk starter did not read in the subplots")
	assert_false(ids.has("p5"), "an ineligible player read in the subplots")
	assert_eq(cats.size(), ids.size() + 1, "a player was duplicated across subplots")
	var order := ["AGGREGATE", "GOLDEN BOOT", "MILESTONE", "HOT FORM", "REUNION",
		"BAN RISK", "HOT SEAT", "STREAK"]
	var last := -1
	for cat in cats:
		var idx := order.find(str(cat))
		assert_true(idx >= 0, "an unknown subplot category landed: %s" % str(cat))
		assert_gte(idx, last, "subplot %s read out of priority order" % str(cat))
		last = idx
	ctx["knockout"] = true
	ctx["subplots"] = []
	MatchNarrativeLines.apply(ctx)
	assert_eq(str(ctx["news_tag"]), "KNOCKOUT", "a knockout tie lost the News headline")
	for raw in ctx["subplots"]:
		assert_ne(str((raw as Dictionary).get("category", "")), "AGGREGATE",
			"an aggregate subplot repeated the knockout News headline")


func test_friendly_abandon_and_shootout_boundaries_pass_the_oracle() -> void:
	var friendly := MatchNarrativeContext.build("ENG-MUN1", "ENG-MCI1", {}, null)
	assert_true(bool(CommentaryConstraints.scan("boundary", friendly).get("ok", false)),
		"a friendly context breached the boundary invariant")
	var ctx := _priority_ctx()
	assert_true(bool(CommentaryConstraints.scan("boundary", ctx).get("ok", false)),
		"an abandoned or live-shootout consequence breached the boundary invariant")
	var truth := CommentaryConstraints.scan("truth", ctx)
	assert_true(bool(truth.get("ok", false)),
		"the break claims breached truth: %s" % str(truth.get("breaches", [])))
	var truth_knockout := ctx.duplicate(true)
	truth_knockout["knockout"] = true
	var truth2 := CommentaryConstraints.scan("truth", truth_knockout)
	assert_true(bool(truth2.get("ok", false)),
		"the knockout break claims breached truth: %s" % str(truth2.get("breaches", [])))
	var truth_final := truth_knockout.duplicate(true)
	truth_final["final"] = true
	var truth3 := CommentaryConstraints.scan("truth", truth_final)
	assert_true(bool(truth3.get("ok", false)),
		"the trophy break claims breached truth: %s" % str(truth3.get("breaches", [])))
	var truth_streak := ctx.duplicate(true)
	truth_streak["streaks"] = {"home": {"kind": "unbeaten", "run": 5,
		"club_abbr": "HOM"}, "away": {}}
	var truth4 := CommentaryConstraints.scan("truth", truth_streak)
	assert_true(bool(truth4.get("ok", false)),
		"the streak break claims breached truth: %s" % str(truth4.get("breaches", [])))
