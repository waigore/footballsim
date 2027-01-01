extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_match_storylines")
var CACHE_DIR := TestScratch.dir("cache_test_match_storylines")
const SEED := 9219

var season: LeagueSeasonReport = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeasonReport.create("Storylines", "generated", "fixture_days", SEED)
	assert_not_null(season, "the storyline season was not created")
	MatchStorylines.clear_cache()


func after_all() -> void:
	if season != null:
		season.close()
	MatchStorylines.clear_cache()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _fixture(cid: String = "PL", stage: String = "", home: String = "ENG-ARS1",
		away: String = "ENG-CHE1") -> Dictionary:
	return {"id": "story-1", "competition_id": cid, "stage": stage, "status": "pending",
		"kickoff": "2026-09-01", "kickoff_time": "15:00", "matchday": 1,
		"home_club_id": home, "away_club_id": away, "home_name": "Home", "away_name": "Away",
		"home_goals": 0, "away_goals": 0, "watched": 0, "watch_choice": "unset"}


func _table(rows: Array, rules: Dictionary = {}) -> Dictionary:
	var by := {}
	for row in rows:
		by[str((row as Dictionary)["club_id"])] = row
	var merged := {"clubs": rows.size(), "relegation_places": 3}
	merged.merge(rules, true)
	return {"tables": {"PL": {"rows": rows, "by_club": by}}, "rules_by": {"PL": merged},
		"clubs": {}, "forms": {}, "reps": {}, "pressure": {}}


func _pos(club: String, position: int, points: int) -> Dictionary:
	return {"club_id": club, "position": position, "points": points, "played": 6,
		"won": 2, "drawn": 0, "lost": 0, "gf": 6, "ga": 2}


func test_the_catalogue_shares_the_seeded_derby_pairs() -> void:
	assert_true(PreMatchCopy.derby("ENG-MUN1", "ENG-MCI1"), "the Manchester derby left")
	assert_true(MatchStorylines.is_derby("ENG-MUN1", "ENG-MCI1"), "the shared lookup lost it")
	assert_true(MatchStorylines.is_derby("ESP-RMA1", "ESP-ATM1"), "the Madrid derby left")
	assert_true(MatchStorylines.is_derby("BRA-FLA1", "BRA-FLU1"), "the Fla-Flu derby left")
	assert_false(MatchStorylines.is_derby("ENG-ARS1", "ENG-MCI1"), "a non-derby was called one")
	assert_gte(MatchStorylines.derby_pairs().size(), 33, "the catalogue shrank")


func test_pre_match_priority_is_lexicographic_and_fact_backed() -> void:
	var final := MatchStorylinesScore.pre(_fixture("FAC", "F"), {})
	assert_eq(str(final.get("tag")), "FINAL", "a cup final lost its tag")
	var semi := MatchStorylinesScore.pre(_fixture("FAC", "SF"), {})
	assert_eq(str(semi.get("tag")), "SEMI-FINAL", "a semi-final lost its tag")
	var ko := MatchStorylinesScore.pre(_fixture("FAC", "R4", "ENG-ARS1", "ENG-WOL1"), {})
	assert_eq(str(ko.get("tag")), "KNOCKOUT", "a knockout round lost its tag")
	var title := _table([_pos("ENG-ARS1", 1, 10), _pos("ENG-TOT1", 2, 9)])
	var story_signal := MatchStorylinesScore.pre(_fixture("PL", "", "ENG-ARS1", "ENG-TOT1"), title)
	assert_eq(str(story_signal.get("tag")), "TITLE RACE", "the derby outranked the title race")
	var bottom := _table([_pos("ENG-NEW1", 19, 2), _pos("ENG-SUN1", 20, 1)],
		{"clubs": 20, "relegation_places": 3})
	story_signal = MatchStorylinesScore.pre(_fixture("PL", "", "ENG-NEW1", "ENG-SUN1"), bottom)
	assert_eq(str(story_signal.get("tag")), "RELEGATION", "the derby outranked relegation")
	story_signal = MatchStorylinesScore.pre(_fixture("PL", "", "ENG-ARS1", "ENG-TOT1"),
		_table([_pos("ENG-ARS1", 8, 8), _pos("ENG-TOT1", 9, 7)]))
	assert_eq(str(story_signal.get("tag")), "DERBY", "a mid-table derby lost its tag")


func test_giant_killing_streak_and_hot_seat_read_the_same_context() -> void:
	var ctx := _table([_pos("ENG-ARS1", 8, 8), _pos("ENG-WOL1", 9, 7)])
	ctx["clubs"] = {"ENG-ARS1": {"tier": 3}, "ENG-WOL1": {"tier": 1}}
	var story_signal := MatchStorylinesScore.pre(_fixture("FAC", "R4", "ENG-ARS1", "ENG-WOL1"), ctx)
	assert_eq(str(story_signal.get("tag")), "GIANT-KILLING", "a lower-tier host lost the tag")
	var streak := _table([_pos("ENG-ARS1", 8, 8), _pos("ENG-CHE1", 9, 7)])
	streak["forms"] = {"ENG-ARS1": _marks(5, "W")}
	story_signal = MatchStorylinesScore.pre(_fixture("PL", "", "ENG-ARS1", "ENG-CHE1"), streak)
	assert_eq(str(story_signal.get("tag")), "STREAK", "a five-match run lost the tag")
	var heat := _table([_pos("ENG-ARS1", 8, 8), _pos("ENG-CHE1", 9, 7)])
	heat["pressure"] = {"ENG-ARS1": 0.8, "ENG-CHE1": 0.1}
	story_signal = MatchStorylinesScore.pre(_fixture("PL", "", "ENG-ARS1", "ENG-CHE1"), heat)
	assert_eq(str(story_signal.get("tag")), "HOT SEAT", "board pressure lost the tag")


func test_knockout_hooks_reflect_tie_legs() -> void:
	var cases := [
		["FAC", "R4", 0, 1, "KNOCKOUT", "Knockout tie · no second chances"],
		["FAC", "R4", 1, 1, "KNOCKOUT", "Knockout tie · no second chances"],
		["UCL", "Q3CH", 0, 2, "KNOCKOUT", "First leg · return leg still to come"],
		["UCL", "Q3CH", 1, 2, "KNOCKOUT", "First leg · return leg still to come"],
		["UCL", "Q3CH", 2, 2, "KNOCKOUT", "Second leg · deciding leg of the tie"],
		["FAC", "SF", 1, 1, "SEMI-FINAL", "Semi-final · a place in the final is at stake"],
		["EFLC", "SF", 1, 2, "SEMI-FINAL", "Semi-final first leg · return leg to come"],
		["EFLC", "SF", 2, 2, "SEMI-FINAL", "Semi-final second leg · decides the finalist"],
		["FAC", "F", 1, 1, "FINAL", "Cup final · one match decides the trophy"],
		["REC", "F", 1, 2, "FINAL", "Cup final first leg · return leg to come"],
		["REC", "F", 2, 2, "FINAL", "Cup final second leg · decides the trophy"],
	]
	for raw in cases:
		var row: Array = raw
		var fx := _fixture(str(row[0]), str(row[1]))
		fx["leg"] = int(row[2])
		var story_signal := MatchStorylinesScore.pre(fx, _raw_ctx())
		assert_eq(str(story_signal.get("tag", "")), str(row[4]),
			"%s %s leg %d lost its tag" % [row[0], row[1], row[2]])
		var facts: Dictionary = story_signal.get("facts", {})
		assert_eq(int(facts.get("leg", -1)), int(row[2]),
			"%s %s facts leg drifted" % [row[0], row[1]])
		assert_eq(int(facts.get("legs", -1)), int(row[3]),
			"%s %s facts legs drifted" % [row[0], row[1]])
		var entry := {"tag": str(story_signal.get("tag", "")), "fixture": fx,
			"home_name": "Home", "away_name": "Away", "facts": facts}
		assert_eq(MatchStoryCopy.hook(entry), str(row[5]),
			"%s %s leg %d hook drifted" % [row[0], row[1], row[2]])


func test_knockout_hook_fallbacks_stay_safe() -> void:
	var facts_only := {"tag": "KNOCKOUT", "facts": {"leg": 2, "legs": 2}}
	assert_eq(MatchStoryCopy.hook(facts_only), "Second leg · deciding leg of the tie",
		"facts-only knockout hook lost its leg")
	var fixture_only := {"tag": "KNOCKOUT", "fixture": _fixture("UCL", "Q3CH")}
	fixture_only["fixture"]["leg"] = 1
	assert_eq(MatchStoryCopy.hook(fixture_only), "First leg · return leg still to come",
		"fixture-only knockout hook lost its round legs")
	var bare := {"tag": "SEMI-FINAL", "facts": {}}
	assert_eq(MatchStoryCopy.hook(bare), "Semi-final · a place in the final is at stake",
		"a bare semi-final hook invented a multi-leg round")
	var empty_fixture := {"tag": "FINAL", "fixture": {}, "facts": {}}
	assert_eq(MatchStoryCopy.hook(empty_fixture), "Cup final · one match decides the trophy",
		"an empty final fixture invented a multi-leg round")
	var partial := {"tag": "KNOCKOUT", "fixture": _fixture("UCL", "Q3CH"),
		"facts": {"leg": 2}}
	assert_eq(MatchStoryCopy.hook(partial), "Second leg · deciding leg of the tie",
		"a partial facts hook lost its fixture legs")


func test_knockout_pre_reads_loaded_context_rules() -> void:
	var ctx := _raw_ctx({"rules_by": {"UCL": {"rounds": [{"id": "Q3CH", "legs": 1}]}}})
	var fx := _fixture("UCL", "Q3CH")
	var story_signal := MatchStorylinesScore.pre(fx, ctx)
	var facts: Dictionary = story_signal.get("facts", {})
	assert_eq(int(facts.get("legs", -1)), 1,
		"the pre scorer ignored loaded context round rules")
	assert_eq(MatchStoryCopy.hook({"tag": str(story_signal.get("tag", "")), "fixture": fx,
		"home_name": "Home", "away_name": "Away", "facts": facts}),
		"Knockout tie · no second chances",
		"the loaded single-leg round kept multi-leg wording")


func _marks(count: int, mark: String) -> Array:
	var out: Array = []
	for i in range(count):
		out.append({"date": "2026-08-0%d" % (i + 1), "mark": mark})
	return out


func _played(home_goals: int, away_goals: int) -> Dictionary:
	var fx := _fixture("PL", "", "ENG-ARS1", "ENG-CHE1")
	fx["status"] = "played"
	fx["home_goals"] = home_goals
	fx["away_goals"] = away_goals
	return fx


func _goal(minute: int, club: String, player: String = "P", own: int = 0,
		kind: String = "goal") -> Dictionary:
	return {"id": minute, "minute": minute, "kind": kind, "club_id": club,
		"player_id": player, "player_name": player, "own_goal": own}


func test_post_match_priority_reads_the_recorded_events() -> void:
	var fx := _played(2, 1)
	fx["pens_home"] = 4
	fx["pens_away"] = 3
	var story_signal := MatchStorylinesScore.post(fx, [], {})
	assert_eq(str(story_signal.get("tag")), "SHOOTOUT", "a shootout lost its tag")
	fx = _played(1, 1)
	fx["extra_time"] = 1
	story_signal = MatchStorylinesScore.post(fx, [], {})
	assert_eq(str(story_signal.get("tag")), "EXTRA TIME", "extra time lost its tag")
	fx = _played(2, 1)
	var events := [_goal(10, "ENG-ARS1"), _goal(50, "ENG-CHE1"), _goal(90, "ENG-ARS1")]
	story_signal = MatchStorylinesScore.post(fx, events, {})
	assert_eq(str(story_signal.get("tag")), "LATE WINNER", "a 90th-minute winner lost its tag")
	assert_eq(int((story_signal.get("facts", {}) as Dictionary).get("minute", 0)), 90,
		"the late-winner minute left the facts")
	fx = _played(1, 0)
	events = [_goal(20, "ENG-ARS1"), {"id": 40, "minute": 40, "kind": "red",
		"club_id": "ENG-ARS1", "player_id": "Q", "player_name": "Q"}]
	story_signal = MatchStorylinesScore.post(fx, events, {})
	assert_eq(str(story_signal.get("tag")), "10-MAN WIN", "a ten-man win lost its tag")
	fx = _played(2, 1)
	events = [_goal(10, "ENG-CHE1"), _goal(50, "ENG-ARS1"), _goal(80, "ENG-ARS1")]
	story_signal = MatchStorylinesScore.post(fx, events, {})
	assert_eq(str(story_signal.get("tag")), "COMEBACK", "a comeback lost its tag")
	fx = _played(3, 0)
	events = [_goal(10, "ENG-ARS1", "ST"), _goal(20, "ENG-ARS1", "ST"),
		_goal(30, "ENG-ARS1", "ST")]
	story_signal = MatchStorylinesScore.post(fx, events, {})
	assert_eq(str(story_signal.get("tag")), "HAT-TRICK", "a hat-trick lost its tag")


func test_upset_leader_and_streak_read_the_save_facts() -> void:
	var fx := _played(1, 0)
	var ctx := {"reps": {"ENG-ARS1": 10, "ENG-CHE1": 400}, "clubs": {}, "tables": {},
		"forms": {}}
	var story_signal := MatchStorylinesScore.post(fx, [_goal(20, "ENG-ARS1")], ctx)
	assert_eq(str(story_signal.get("tag")), "UPSET", "a reputation gap lost the upset tag")
	fx = _played(2, 0)
	var table := _table([_pos("ENG-ARS1", 1, 20), _pos("ENG-CHE1", 2, 18)])
	table["reps"] = {"ENG-ARS1": 300, "ENG-CHE1": 300}
	story_signal = MatchStorylinesScore.post(fx, [_goal(20, "ENG-ARS1"), _goal(60, "ENG-ARS1")],
		table)
	assert_eq(str(story_signal.get("tag")), "NEW LEADERS", "a table lead change lost its tag")
	fx = _played(1, 0)
	var snapped := _table([_pos("ENG-ARS1", 8, 8), _pos("ENG-CHE1", 9, 7)])
	snapped["forms"] = {"ENG-CHE1": _marks(5, "W")}
	story_signal = MatchStorylinesScore.post(fx, [_goal(20, "ENG-ARS1")], snapped)
	assert_eq(str(story_signal.get("tag")), "STREAK SNAPPED", "a snapped run lost its tag")


func test_real_club_tiers_resolve_pyramid_then_stored_then_unknown() -> void:
	assert_eq(MatchStorylinesContext.resolve_tier("PL", 0), 1, "PL is not tier 1")
	assert_eq(MatchStorylinesContext.resolve_tier("CH", 0), 2, "CH is not tier 2")
	assert_eq(MatchStorylinesContext.resolve_tier("UCL", 1), 1,
		"a continental stub lost its stored tier")
	assert_eq(MatchStorylinesContext.resolve_tier("FAC", 6), 6, "a cup stub lost its stored tier")
	assert_eq(MatchStorylinesContext.resolve_tier("UCL", 0), 0, "an unknown tier was invented")
	assert_eq(MatchStorylinesContext.resolve_tier("PL", 5), 1, "the pyramid lost to a stale tier")


func test_continental_stub_tiers_do_not_mint_giant_killings() -> void:
	var fx := _fixture("UCL", "Q3", "ALB-ALBR11", "ENG-ARS1")
	var equal := {"clubs": {"ALB-ALBR11": {"tier": 1}, "ENG-ARS1": {"tier": 1}},
		"tables": {}, "forms": {}, "reps": {}, "pressure": {}, "rules_by": {}}
	assert_eq(str(MatchStorylinesScore.pre(fx, equal).get("tag", "")), "KNOCKOUT",
		"an equal-tier continental tie earned GIANT-KILLING")
	assert_eq(StorylinePredicates.raw_pre(fx, "2026-09-01", equal), "KNOCKOUT",
		"raw pre gave an equal-tier continental tie GIANT-KILLING")
	var unknown_home := {"clubs": {"ALB-ALBR11": {"tier": 0}, "ENG-ARS1": {"tier": 1}},
		"tables": {}, "forms": {}, "reps": {}, "pressure": {}, "rules_by": {}}
	assert_eq(str(MatchStorylinesScore.pre(fx, unknown_home).get("tag", "")), "KNOCKOUT",
		"an unknown host tier invented GIANT-KILLING")
	assert_eq(StorylinePredicates.raw_pre(fx, "2026-09-01", unknown_home), "KNOCKOUT",
		"raw pre invented GIANT-KILLING from an unknown host tier")
	var unknown_away := {"clubs": {"ALB-ALBR11": {"tier": 3}, "ENG-ARS1": {"tier": 0}},
		"tables": {}, "forms": {}, "reps": {}, "pressure": {}, "rules_by": {}}
	assert_eq(str(MatchStorylinesScore.pre(fx, unknown_away).get("tag", "")), "KNOCKOUT",
		"an unknown visitor tier invented GIANT-KILLING")
	assert_eq(StorylinePredicates.raw_pre(fx, "2026-09-01", unknown_away), "KNOCKOUT",
		"raw pre invented GIANT-KILLING from an unknown visitor tier")
	var cup := _fixture("FAC", "R4", "ENG-BUX1", "ENG-ARS1")
	var cup_ctx := {"clubs": {"ENG-BUX1": {"tier": 6}, "ENG-ARS1": {"tier": 1}},
		"tables": {}, "forms": {}, "reps": {}, "pressure": {}, "rules_by": {}}
	var cup_signal := MatchStorylinesScore.pre(cup, cup_ctx)
	assert_eq(str(cup_signal.get("tag", "")), "GIANT-KILLING", "a tier-6 cup stub lost the tag")
	var facts: Dictionary = cup_signal.get("facts", {})
	assert_eq(int(facts.get("home_tier", 0)), 6, "the cup stub kept a fake tier")
	assert_eq(int(facts.get("away_tier", 0)), 1, "the cup visitor tier changed")
	assert_eq(StorylinePredicates.raw_pre(cup, "2026-09-01", cup_ctx), "GIANT-KILLING",
		"raw pre dropped the real cup giant-killing")


func test_continental_stub_wins_do_not_mint_upsets() -> void:
	var fx := _fixture("UCL", "Q3", "ALB-ALBR11", "ENG-ARS1")
	fx["status"] = "played"
	fx["home_goals"] = 1
	fx["away_goals"] = 0
	var events := [_goal(20, "ALB-ALBR11")]
	var equal := {"clubs": {"ALB-ALBR11": {"tier": 1}, "ENG-ARS1": {"tier": 1}},
		"tables": {}, "forms": {}, "reps": {"ALB-ALBR11": 50, "ENG-ARS1": 50},
		"pressure": {}, "rules_by": {}}
	assert_ne(str(MatchStorylinesScore.post(fx, events, equal).get("tag", "")), "UPSET",
		"an equal-tier continental win earned UPSET")
	assert_eq(StorylinePredicates.raw_post(fx, events, equal), "",
		"raw post gave an equal-tier continental win UPSET")
	var unknown := {"clubs": {"ALB-ALBR11": {"tier": 0}, "ENG-ARS1": {"tier": 1}},
		"tables": {}, "forms": {}, "reps": {"ALB-ALBR11": 50, "ENG-ARS1": 50},
		"pressure": {}, "rules_by": {}}
	assert_ne(str(MatchStorylinesScore.post(fx, events, unknown).get("tag", "")), "UPSET",
		"an unknown winner tier earned UPSET")
	assert_eq(StorylinePredicates.raw_post(fx, events, unknown), "",
		"raw post invented an upset from an unknown winner tier")
	var reversed := _fixture("UCL", "Q3", "ENG-ARS1", "ALB-ALBR11")
	reversed["status"] = "played"
	reversed["home_goals"] = 1
	reversed["away_goals"] = 0
	var reversed_events := [_goal(20, "ENG-ARS1")]
	var unknown_loser := {"clubs": {"ENG-ARS1": {"tier": 1}, "ALB-ALBR11": {"tier": 0}},
		"tables": {}, "forms": {}, "reps": {"ENG-ARS1": 50, "ALB-ALBR11": 50},
		"pressure": {}, "rules_by": {}}
	var loser_signal := MatchStorylinesScore.post(reversed, reversed_events, unknown_loser)
	assert_ne(str(loser_signal.get("tag", "")), "UPSET", "an unknown loser tier earned UPSET")
	assert_eq(StorylinePredicates.raw_post(reversed, reversed_events, unknown_loser), "",
		"raw post invented an upset from an unknown loser tier")
	var cup := _fixture("FAC", "R4", "ENG-BUX1", "ENG-ARS1")
	cup["status"] = "played"
	cup["home_goals"] = 1
	cup["away_goals"] = 0
	var cup_events := [_goal(20, "ENG-BUX1")]
	var cup_ctx := {"clubs": {"ENG-BUX1": {"tier": 6}, "ENG-ARS1": {"tier": 1}},
		"tables": {}, "forms": {}, "reps": {"ENG-BUX1": 50, "ENG-ARS1": 50},
		"pressure": {}, "rules_by": {}}
	assert_eq(str(MatchStorylinesScore.post(cup, cup_events, cup_ctx).get("tag", "")), "UPSET",
		"a tier-6 cup winner lost its upset claim")
	assert_eq(StorylinePredicates.raw_post(cup, cup_events, cup_ctx), "UPSET",
		"raw post dropped the real cup upset")


func test_context_loads_stored_stub_tiers_from_club_rows() -> void:
	var ctx := MatchStorylinesContext.load_context("2026-09-01", [
		_fixture("UCL", "Q3", "ALB-ALBR11", "ENG-ARS1"),
		_fixture("FAC", "R4", "ENG-BUX1", "ENG-ARS1")])
	var clubs: Dictionary = ctx.get("clubs", {})
	assert_eq(int((clubs.get("ALB-ALBR11", {}) as Dictionary).get("tier", 0)), 1,
		"the context missed the continental stub's stored tier")
	assert_eq(int((clubs.get("ENG-BUX1", {}) as Dictionary).get("tier", 0)), 6,
		"the context missed the cup stub's stored tier")
	assert_eq(int((clubs.get("ENG-ARS1", {}) as Dictionary).get("tier", 0)), 1,
		"the context missed the pyramid top-flight tier")


func test_playable_roundup_keeps_the_day_bounded_and_deterministic() -> void:
	var reports: Array = []
	for i in range(5):
		var fx := _fixture("PL", "", "ENG-ARS1", "ENG-CHE1")
		fx["id"] = "round-%d" % i
		fx["status"] = "played"
		fx["kickoff"] = "2026-09-01"
		fx["home_goals"] = 2
		fx["away_goals"] = 1
		var events := [_goal(10, "ENG-ARS1", "A%d" % i), _goal(50, "ENG-CHE1", "B%d" % i),
			_goal(90, "ENG-ARS1", "A%d" % i)]
		reports.append({"fixture": fx, "events": events, "score": [2, 1], "played": true})
	var first := MatchStorylines.roundup(reports)
	MatchStorylines.clear_cache()
	var second := MatchStorylines.roundup(reports)
	assert_lte((first["headlines"] as Array).size(), 3, "the strip grew past three cards")
	assert_eq(JSON.stringify(first), JSON.stringify(second), "the roundup is not deterministic")
	var ids := {}
	for entry in first["headlines"]:
		ids[str(((entry as Dictionary)["fixture"] as Dictionary)["id"])] = true
	assert_eq(ids.size(), (first["headlines"] as Array).size(), "a headline repeated a fixture")


func test_suggest_arms_the_top_picks_and_keeps_choices() -> void:
	MatchStorylines.clear_cache()
	var guard := 0
	while guard < 80 and not bool(MatchStorylines.day(str(season.save.current_date())).get(
			"has_suggestions", false)):
		season.advance()
		guard += 1
	var date := str(season.save.current_date())
	var day := MatchStorylines.day(date)
	assert_true(bool(day.get("has_suggestions", false)), "no day offered a storyline pick")
	var entries: Array = []
	for id in (day.get("entries", {}) as Dictionary).keys():
		var entry: Dictionary = (day.get("entries", {}) as Dictionary)[id]
		if str(entry.get("phase", "")) == "pre":
			entries.append(entry)
	entries.sort_custom(MatchStorylines.compare_entries)
	var top_id := str(((entries[0] as Dictionary).get("fixture", {}) as Dictionary).get("id", ""))
	for entry in entries:
		var entry_id := str(((entry as Dictionary).get("fixture", {}) as Dictionary).get(
			"id", ""))
		PLDatabase.execute(
			"UPDATE league_fixture SET watched = 0, watch_choice = 'auto' WHERE id = ?;",
			[entry_id])
	var kept := ""
	for fx in season.plan():
		if str(fx.get("id", "")) != top_id and str(fx.get("status", "")) != "played":
			kept = str(fx.get("id", ""))
			break
	if kept != "":
		PLDatabase.execute(
			"UPDATE league_fixture SET watched = 1, watch_choice = 'watch' WHERE id = ?;",
			[kept])
	var outcome := LeaguePlanner.arm(season)
	var ids: Array = outcome.get("ids", [])
	assert_gte(ids.size(), 1, "Suggest Watches picked nothing")
	assert_lte(ids.size(), LeaguePlanner.PICK_CAP, "Suggest Watches picked too many")
	var top := season.record.fixtures.one(top_id)
	assert_eq(int(top.get("watched", 0)), 0, "Suggest Watches armed an explicit AUTO")
	assert_eq(int(outcome.get("armed", -1)), 0, "an all-AUTO pick reported an armed watch")
	for id in ids:
		var fx := season.record.fixtures.one(str(id))
		assert_eq(int(fx.get("suggested", 0)), 1, "a pick lost its suggested flag")
	PLDatabase.execute(
		"UPDATE league_fixture SET watched = 0, watch_choice = 'unset' WHERE id = ?;", [top_id])
	outcome = LeaguePlanner.arm(season)
	assert_gte(int(outcome.get("armed", 0)), 1, "a fresh top pick was not armed on Watch")
	var armed_top := season.record.fixtures.one(top_id)
	assert_eq(int(armed_top.get("watched", 0)), 1, "the top pick did not flip to Watch")
	if kept != "":
		var stayed := season.record.fixtures.one(kept)
		assert_eq(int(stayed.get("watched", 0)), 1, "Suggest Watches cleared an existing watch")


func _raw_ctx(extra: Dictionary = {}) -> Dictionary:
	var base := {"tables": {}, "rules_by": {}, "clubs": {}, "forms": {}, "pressure": {},
		"reps": {}}
	base.merge(extra, true)
	return base


func test_story_copy_covers_every_tag_and_fallback() -> void:
	var fx := _fixture("PL")
	fx["home_name"] = "Home"
	fx["away_name"] = "Away"
	fx["home_goals"] = 2
	fx["away_goals"] = 1
	fx["status"] = "played"
	var tags: Array = MatchStorylines.PRE_ORDER.duplicate()
	for tag in MatchStorylines.POST_ORDER:
		if not tags.has(tag):
			tags.append(tag)
	for tag in tags:
		var entry := {"tag": str(tag), "fixture": fx, "home_name": "Home", "away_name": "Away",
			"facts": {"home_place": "1st", "away_place": "2nd", "gap": 1, "home_tier": 3,
				"away_tier": 1, "run_club_name": "Home", "run": 5, "streak_kind": "unbeaten",
				"winner_name": "Home", "loser_name": "Away", "score_text": "2–1",
				"minute": 90, "player_name": "Striker"}}
		assert_true(MatchStoryCopy.hook(entry) != "", "no hook for %s" % tag)
		assert_true(MatchStoryCopy.story(entry) != "", "no story for %s" % tag)
	assert_eq(MatchStoryCopy.hook({"tag": "WEIRD", "fixture": fx}), "", "an unknown hook printed")
	var quiet := {"tag": "WEIRD", "fixture": fx, "facts": {}}
	assert_eq(MatchStoryCopy.story(quiet), "Home beat Away 2–1.", "the quiet fallback lost the win")
	fx["home_goals"] = 1
	fx["away_goals"] = 1
	assert_eq(MatchStoryCopy.quiet_story(fx), "Home and Away drew 1–1.", "the draw blurb is wrong")
	fx["home_goals"] = 0
	fx["away_goals"] = 2
	assert_eq(MatchStoryCopy.quiet_story(fx), "Away beat Home 2–0.", "the away win is wrong")
	assert_true(MatchStoryCopy.stable_seed("abc") == MatchStoryCopy.stable_seed("abc"),
		"the scenario seed is not stable")
	assert_eq(MatchStoryCopy._pick(0, []), "", "an empty copy pool printed a line")


func test_story_copy_ordinals_and_streak_phases() -> void:
	var fx := _fixture("PL")
	fx["home_name"] = "Home"
	fx["away_name"] = "Away"
	fx["home_goals"] = 2
	fx["away_goals"] = 1
	fx["status"] = "played"
	var late := {"tag": "LATE WINNER", "fixture": fx,
		"facts": {"minute": 91, "winner_name": "Home", "loser_name": "Away"}}
	assert_true(MatchStoryCopy.story(late).contains("91st"),
		"the late winner printed a broken ordinal")
	assert_false(MatchStoryCopy.story(late).contains("91th"),
		"the late winner kept 91th")
	var pre := {"tag": "STREAK", "fixture": fx,
		"facts": {"run_club_name": "Home", "run": 5, "streak_kind": "unbeaten"}}
	assert_eq(MatchStoryCopy.hook(pre), "Home on a 5-match unbeaten run",
		"the pre-match streak hook lost its club")
	var post := {"tag": "STREAK", "fixture": fx,
		"facts": {"winner_name": "Home", "run": 6}}
	assert_eq(MatchStoryCopy.hook(post), "Home on a 6-match unbeaten run",
		"the post-match streak hook lost its winner")


func test_shootout_copy_names_the_penalty_winner_and_score() -> void:
	var fx := _played(1, 1)
	fx["id"] = "story-shootout-away"
	fx["home_name"] = "Home"
	fx["away_name"] = "Away"
	fx["pens_home"] = 2
	fx["pens_away"] = 4
	var story_signal := MatchStorylinesScore.post(fx, [], {})
	assert_eq(str(story_signal.get("tag", "")), "SHOOTOUT", "a tied shootout lost its tag")
	var facts: Dictionary = story_signal.get("facts", {})
	assert_eq(str(facts.get("winner_name", "")), "Away",
		"a shootout awarded the win to the home side")
	assert_eq(str(facts.get("loser_name", "")), "Home", "the shootout loser is wrong")
	assert_eq(int(facts.get("pens_home", -1)), 2, "the home shootout score left the facts")
	assert_eq(int(facts.get("pens_away", -1)), 4, "the away shootout score left the facts")
	var entry := {"tag": "SHOOTOUT", "fixture": fx, "home_name": "Home", "away_name": "Away",
		"facts": facts}
	var copy := MatchStoryCopy.story(entry)
	assert_false(copy.contains("Home beat Away") or copy.contains("Home edged Away"),
		"the shootout copy named the home side as the winner")
	assert_true(copy.contains("Away") and copy.contains("2–4") and copy.contains("1–1"),
		"the shootout copy left out the winner or shootout score: %s" % copy)
	var hook := MatchStoryCopy.hook(entry)
	assert_true(hook.contains("2–4") and hook.contains("1–1"),
		"the shootout hook left out the shootout score: %s" % hook)


func test_draw_copy_never_claims_a_winner() -> void:
	var fx := _played(1, 1)
	fx["id"] = "story-derby-draw"
	fx["home_name"] = "Home"
	fx["away_name"] = "Away"
	var entry := {"tag": "DERBY", "fixture": fx, "home_name": "Home", "away_name": "Away",
		"facts": {}}
	var copy := MatchStoryCopy.story(entry)
	assert_false(copy.contains("took the derby honours"),
		"a drawn derby handed the home side the honours")
	assert_true(copy.contains("draw") or copy.contains("drawing"),
		"a drawn derby lost its share-the-honours copy: %s" % copy)
	var final_entry := {"tag": "FINAL", "fixture": fx, "home_name": "Home",
		"away_name": "Away", "facts": {}}
	assert_false(MatchStoryCopy.story(final_entry).contains("won"),
		"a drawn final claimed a winner")
	var extra_entry := {"tag": "EXTRA TIME", "fixture": fx, "home_name": "Home",
		"away_name": "Away", "facts": {}}
	assert_false(MatchStoryCopy.story(extra_entry).contains("beat"),
		"a level extra-time copy claimed a winner")
	var derby_fx := _fixture("PL", "", "ENG-ARS1", "ENG-TOT1")
	derby_fx["id"] = "story-derby-draw-score"
	derby_fx["status"] = "played"
	derby_fx["home_goals"] = 1
	derby_fx["away_goals"] = 1
	derby_fx["home_name"] = "Home"
	derby_fx["away_name"] = "Away"
	var story_signal := MatchStorylinesScore.post(derby_fx, [], _table([_pos("ENG-ARS1", 8, 8),
		_pos("ENG-TOT1", 9, 7)]))
	assert_eq(str(story_signal.get("tag", "")), "DERBY", "a drawn derby lost its tag")
	var facts: Dictionary = story_signal.get("facts", {})
	assert_eq(str(facts.get("winner_name", "")), "",
		"a drawn derby assigned a winner")


func test_matchweek_one_table_signals_stay_quiet() -> void:
	var table := _table([_pos("ENG-ARS1", 1, 0), _pos("ENG-CHE1", 2, 0)])
	for row in (table["tables"]["PL"]["rows"] as Array):
		(row as Dictionary)["played"] = 0
	var fx := _fixture("PL", "", "ENG-ARS1", "ENG-CHE1")
	assert_eq(str(MatchStorylinesScore.pre(fx, table).get("tag", "")), "",
		"matchweek one invented a table race")
	assert_eq(StorylinePredicates.raw_pre(fx, "2026-09-01", table), "",
		"the raw predicate invented a table race")


func test_pre_streak_names_the_club_not_its_id() -> void:
	var ctx := _table([_pos("ENG-ARS1", 8, 8), _pos("ENG-CHE1", 9, 7)])
	ctx["forms"] = {"ENG-ARS1": _marks(5, "W")}
	var story_signal := MatchStorylinesScore.pre(
		_fixture("PL", "", "ENG-ARS1", "ENG-CHE1"), ctx)
	assert_eq(str(story_signal.get("tag", "")), "STREAK", "the pre-match streak left")
	assert_eq(str((story_signal.get("facts", {}) as Dictionary).get("run_club_name", "")),
		"Home", "the pre-match streak leaked a raw club id")


func test_raw_predicates_cover_every_signal() -> void:
	var date := "2026-09-01"
	var plain := _raw_ctx()
	assert_eq(StorylinePredicates.raw_pre(_fixture("FAC", "F"), date, plain), "FINAL",
		"raw final failed")
	assert_eq(StorylinePredicates.raw_pre(_fixture("FAC", "SF"), date, plain), "SEMI-FINAL",
		"raw semi failed")
	var tiers := _raw_ctx({"clubs": {"ENG-ARS1": {"tier": 1}, "ENG-CHE1": {"tier": 1}}})
	assert_eq(StorylinePredicates.raw_pre(_fixture("FAC", "R4"), date, tiers), "KNOCKOUT",
		"raw knockout failed")
	var giant := _raw_ctx({"clubs": {"ENG-ARS1": {"tier": 3}, "ENG-CHE1": {"tier": 1}}})
	assert_eq(StorylinePredicates.raw_pre(_fixture("FAC", "R4"), date, giant),
		"GIANT-KILLING", "raw giant-killing failed")
	var race := _raw_ctx({"tables": {"PL": {"rows": [_pos("ENG-ARS1", 1, 10),
		_pos("ENG-TOT1", 2, 9)], "by_club": {"ENG-ARS1": _pos("ENG-ARS1", 1, 10),
		"ENG-TOT1": _pos("ENG-TOT1", 2, 9)}}},
		"rules_by": {"PL": {"clubs": 20, "relegation_places": 3}},
		"clubs": {"ENG-ARS1": {"tier": 1}, "ENG-TOT1": {"tier": 1}}})
	assert_eq(StorylinePredicates.raw_pre(_fixture("PL", "", "ENG-ARS1", "ENG-TOT1"), date,
		race), "TITLE RACE", "raw title race failed")
	var top4 := _table([_pos("ENG-ARS1", 3, 8), _pos("ENG-TOT1", 4, 7)],
		{"clubs": 20, "relegation_places": 3})
	top4["clubs"] = {"ENG-ARS1": {"tier": 1}, "ENG-TOT1": {"tier": 1}}
	assert_eq(StorylinePredicates.raw_pre(_fixture("PL", "", "ENG-ARS1", "ENG-TOT1"), date,
		top4), "TOP-4 CLASH", "raw top-four failed")
	var drop := _table([_pos("ENG-NEW1", 19, 2), _pos("ENG-SUN1", 20, 1)],
		{"clubs": 20, "relegation_places": 3})
	drop["clubs"] = {"ENG-NEW1": {"tier": 1}, "ENG-SUN1": {"tier": 1}}
	assert_eq(StorylinePredicates.raw_pre(_fixture("PL", "", "ENG-NEW1", "ENG-SUN1"), date,
		drop), "RELEGATION", "raw relegation failed")
	var mid := _table([_pos("ENG-ARS1", 8, 8), _pos("ENG-TOT1", 9, 7)],
		{"clubs": 20, "relegation_places": 3})
	mid["clubs"] = {"ENG-ARS1": {"tier": 1}, "ENG-TOT1": {"tier": 1}}
	assert_eq(StorylinePredicates.raw_pre(_fixture("PL", "", "ENG-ARS1", "ENG-TOT1"), date,
		mid), "DERBY", "raw derby failed")
	mid["forms"] = {"ENG-ARS1": _marks(5, "W")}
	assert_eq(StorylinePredicates.raw_pre(_fixture("PL", "", "ENG-ARS1", "ENG-CHE1"), date,
		mid), "STREAK", "raw streak failed")
	mid["forms"] = {"ENG-CHE1": _marks(5, "L")}
	assert_eq(StorylinePredicates.raw_pre(_fixture("PL", "", "ENG-ARS1", "ENG-CHE1"), date,
		mid), "STREAK", "raw winless streak failed")
	mid["forms"] = {}
	mid["pressure"] = {"ENG-ARS1": 0.7}
	assert_eq(StorylinePredicates.raw_pre(_fixture("PL", "", "ENG-ARS1", "ENG-CHE1"), date,
		mid), "HOT SEAT", "raw hot seat failed")
	assert_eq(StorylinePredicates.raw_pre(_fixture("PL", "", "ENG-ARS1", "ENG-CHE1"), date,
		_ctx_mid()), "", "a quiet fixture earned a raw pre tag")


func _ctx_mid() -> Dictionary:
	var mid := _table([_pos("ENG-ARS1", 8, 8), _pos("ENG-CHE1", 9, 7)],
		{"clubs": 20, "relegation_places": 3})
	mid["clubs"] = {"ENG-ARS1": {"tier": 1}, "ENG-CHE1": {"tier": 1}}
	return mid


func test_raw_post_predicates_cover_every_signal() -> void:
	var date := "2026-09-01"
	var fx := _played(2, 1)
	fx["kickoff"] = date
	fx["pens_home"] = 4
	fx["pens_away"] = 3
	assert_eq(StorylinePredicates.raw_post(fx, [], _raw_ctx()), "SHOOTOUT", "raw shootout")
	fx = _played(2, 1)
	fx["kickoff"] = date
	fx["extra_time"] = 1
	assert_eq(StorylinePredicates.raw_post(fx, [], _raw_ctx()), "EXTRA TIME", "raw extra time")
	fx = _played(1, 0)
	fx["kickoff"] = date
	assert_eq(StorylinePredicates.raw_post(fx, [_goal(20, "ENG-ARS1")],
		_raw_ctx({"reps": {"ENG-ARS1": 10, "ENG-CHE1": 400}})), "UPSET", "raw upset")
	var late := [_goal(10, "ENG-ARS1"), _goal(50, "ENG-CHE1"), _goal(90, "ENG-ARS1")]
	fx = _played(2, 1)
	fx["kickoff"] = date
	assert_eq(StorylinePredicates.raw_post(fx, late, _raw_ctx()), "LATE WINNER", "raw late")
	fx = _played(1, 0)
	fx["kickoff"] = date
	var red := [_goal(20, "ENG-ARS1"), {"id": 40, "minute": 40, "kind": "red",
		"club_id": "ENG-ARS1", "player_id": "Q", "player_name": "Q"}]
	assert_eq(StorylinePredicates.raw_post(fx, red, _raw_ctx()), "10-MAN WIN", "raw ten man")
	fx = _played(2, 1)
	fx["kickoff"] = date
	var back := [_goal(10, "ENG-CHE1"), _goal(50, "ENG-ARS1"), _goal(80, "ENG-ARS1")]
	assert_eq(StorylinePredicates.raw_post(fx, back, _raw_ctx()), "COMEBACK", "raw comeback")
	fx = _played(3, 0)
	fx["kickoff"] = date
	var hat := [_goal(10, "ENG-ARS1", "ST"), _goal(20, "ENG-ARS1", "ST"),
		_goal(30, "ENG-ARS1", "ST")]
	assert_eq(StorylinePredicates.raw_post(fx, hat, _raw_ctx()), "HAT-TRICK", "raw hat-trick")
	fx = _played(2, 0)
	fx["kickoff"] = date
	var leaders := _table([_pos("ENG-ARS1", 1, 20), _pos("ENG-CHE1", 2, 18)],
		{"clubs": 20, "relegation_places": 3})
	leaders["clubs"] = {"ENG-ARS1": {"tier": 1}, "ENG-CHE1": {"tier": 1}}
	assert_eq(StorylinePredicates.raw_post(fx, [_goal(20, "ENG-ARS1"), _goal(60, "ENG-ARS1")],
		leaders), "NEW LEADERS", "raw leaders")
	fx = _played(1, 0)
	fx["kickoff"] = date
	var snapped := _ctx_mid()
	snapped["forms"] = {"ENG-CHE1": _marks(5, "W")}
	assert_eq(StorylinePredicates.raw_post(fx, [_goal(20, "ENG-ARS1")], snapped),
		"STREAK SNAPPED", "raw snapped")
	var run_ctx := _ctx_mid()
	run_ctx["forms"] = {"ENG-ARS1": _marks(4, "W")}
	assert_eq(StorylinePredicates.raw_post(fx, [_goal(20, "ENG-ARS1")], run_ctx), "STREAK",
		"raw streak")
	var final_fx := _played(1, 1)
	final_fx["competition_id"] = "FAC"
	final_fx["stage"] = "F"
	final_fx["kickoff"] = date
	assert_eq(StorylinePredicates.raw_post(final_fx, [], _raw_ctx()), "FINAL", "raw final")
	var derby_fx := _fixture("PL", "", "ENG-ARS1", "ENG-TOT1")
	derby_fx["id"] = "derby-draw"
	derby_fx["status"] = "played"
	derby_fx["home_goals"] = 1
	derby_fx["away_goals"] = 1
	derby_fx["kickoff"] = date
	assert_eq(StorylinePredicates.raw_post(derby_fx, [], _ctx_mid()), "DERBY", "raw derby")
	var quiet_fx := _played(1, 1)
	quiet_fx["kickoff"] = date
	assert_eq(StorylinePredicates.raw_post(quiet_fx, [], _ctx_mid()), "", "raw quiet")
	assert_eq(StorylinePredicates.raw_post(_fixture("PL"), [], _raw_ctx()), "",
		"raw post scored an unplayed fixture")


func test_storylines_cache_and_story_edges() -> void:
	assert_eq(MatchStorylines.day(""), MatchStorylines._empty("", "none"),
		"an empty date returned a day story")
	assert_true(MatchStorylines.is_derby("", "ENG-ARS1") == false, "empty derby")
	var junk := MatchStorylines.roundup([{}, {"fixture": "bad"}, {"fixture": {}}])
	assert_true((junk.get("headlines", []) as Array).is_empty(), "junk reports made headlines")
	var empty := MatchStorylines.roundup([])
	assert_eq(str(empty.get("phase", "")), "post", "empty roundup lost its phase")
	var forfeit := _played(1, 0)
	forfeit["id"] = "story-forfeit"
	forfeit["result_kind"] = "forfeit"
	forfeit["kickoff"] = "2026-09-01"
	assert_eq(str(MatchStorylines.story(forfeit, []).get("text", "")), "",
		"a forfeit emitted a story")
	var quiet := _played(1, 1)
	quiet["id"] = "story-quiet"
	quiet["kickoff"] = "2026-09-01"
	var quiet_story := MatchStorylines.story(quiet, [])
	assert_eq(str(quiet_story.get("tag", "")), "", "a quiet match earned a tag")
	assert_true(str(quiet_story.get("text", "")) != "", "a quiet match lost its summary")
	assert_eq(JSON.stringify(quiet_story), JSON.stringify(MatchStorylines.story(quiet, [])),
		"the story cache changed a repeated read")
	var late := _played(2, 1)
	late["id"] = "story-late"
	late["kickoff"] = "2026-09-01"
	var late_story := MatchStorylines.story(late,
		[_goal(10, "ENG-ARS1"), _goal(50, "ENG-CHE1"), _goal(90, "ENG-ARS1")])
	assert_eq(str(late_story.get("tag", "")), "LATE WINNER", "a stored story lost its tag")
	assert_true(str(late_story.get("text", "")).contains("90"), "the late story lost the minute")
	assert_eq(JSON.stringify(late_story), JSON.stringify(MatchStorylines.story(late,
		[_goal(10, "ENG-ARS1"), _goal(50, "ENG-CHE1"), _goal(90, "ENG-ARS1")])),
		"the story cache changed a tagged read")
	var date := str(season.save.current_date())
	var first := MatchStorylines.day(date)
	var again := MatchStorylines.day(date)
	assert_eq(JSON.stringify(first), JSON.stringify(again), "the day cache changed the day")
	var reports: Array = []
	for fx in season.record.fixtures.on(date):
		if str((fx as Dictionary).get("status", "")) == "played":
			reports.append(season.report(str((fx as Dictionary).get("id", ""))))
	var round_a := MatchStorylines.roundup(reports)
	var round_b := MatchStorylines.roundup(reports)
	assert_eq(JSON.stringify(round_a), JSON.stringify(round_b), "the roundup cache changed")
	assert_true(LeaguePlanner.suggest(null).is_empty(), "a null season was suggested")


func test_batched_pressure_covers_a_played_table() -> void:
	var rows := PLDatabase.rows(
		"SELECT club_id, competition_id, played, points, gf, ga FROM league_table "
		+ "WHERE competition_id = 'PL' ORDER BY club_id LIMIT 5;")
	assert_eq(rows.size(), 5, "the pressure probe needs five clubs")
	var ids: Array = []
	var before: Array = []
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		var id := str(row["club_id"])
		ids.append(id)
		before.append(row.duplicate())
		var played := 1 if i == 4 else 12
		PLDatabase.execute(
			"UPDATE league_table SET played = ?, points = ?, gf = ?, ga = ? "
			+ "WHERE club_id = ? AND competition_id = 'PL';",
			[played, 24 - i * 4, 20 - i, 10 - i, id])
	var batch := JobExitLaw.pressures(ids)
	for id in ids:
		assert_almost_eq(float(batch.get(id, 0.0)), JobExitLaw.pressure_of(str(id)), 0.0001,
			"the full-table pressure disagrees for %s" % id)
	assert_eq(int(batch.get(ids[4], -1.0) == 0.0), 1, "an unplayed club carried pressure")
	assert_eq(float(JobExitLaw.pressures(["NOPE"]).get("NOPE", -1.0)), 0.0,
		"an unknown club carried pressure")
	assert_true(JobExitLaw.pressures([]).is_empty(), "an empty pressure batch returned rows")
	for row in before:
		PLDatabase.execute(
			"UPDATE league_table SET played = ?, points = ?, gf = ?, ga = ? "
			+ "WHERE club_id = ? AND competition_id = 'PL';",
			[int(row["played"]), int(row["points"]), int(row["gf"]), int(row["ga"]),
			str(row["club_id"])])


func test_headline_score_combines_tag_competition_stage_and_stature() -> void:
	assert_eq(MatchStorylinesRank.competition_prestige("UCL", {}), 30.0, "UCL prestige")
	assert_eq(MatchStorylinesRank.competition_prestige("LIB", {}), 26.0, "LIB prestige")
	assert_eq(MatchStorylinesRank.competition_prestige("UEL", {}), 22.0, "UEL prestige")
	assert_eq(MatchStorylinesRank.competition_prestige("UECL", {}), 14.0, "UECL prestige")
	assert_eq(MatchStorylinesRank.competition_prestige("FAC", {}), 18.0, "cup prestige")
	assert_eq(MatchStorylinesRank.competition_prestige("EFLC", {}), 14.0,
		"secondary cup prestige")
	assert_eq(MatchStorylinesRank.competition_prestige("CS", {}), 20.0, "supercup prestige")
	assert_eq(MatchStorylinesRank.competition_prestige("PL", {}), 22.0, "tier one prestige")
	assert_eq(MatchStorylinesRank.competition_prestige("CH", {}), 14.0, "tier two prestige")
	assert_eq(MatchStorylinesRank.competition_prestige("L1", {}), 9.0, "tier three prestige")
	assert_eq(MatchStorylinesRank.competition_prestige("L2", {}), 6.0, "tier four prestige")
	assert_eq(MatchStorylinesRank.competition_prestige("NL", {}), 4.0, "tier five prestige")
	assert_eq(MatchStorylinesRank.competition_prestige("UCL",
		{"rules_by": {"UCL": {"kind": "continental", "prestige": 42}}}), 42.0,
		"prestige override")
	assert_eq(MatchStorylinesRank.stage_bonus("F"), 20.0, "final stage bonus")
	assert_eq(MatchStorylinesRank.stage_bonus("SF"), 14.0, "semi-final stage bonus")
	assert_eq(MatchStorylinesRank.stage_bonus("QF"), 10.0, "quarter-final stage bonus")
	assert_eq(MatchStorylinesRank.stage_bonus("R16"), 7.0, "R16 stage bonus")
	assert_eq(MatchStorylinesRank.stage_bonus("GS"), 5.0, "group stage bonus")
	assert_eq(MatchStorylinesRank.stage_bonus("R3"), 4.0, "early round stage bonus")
	assert_eq(MatchStorylinesRank.stage_bonus("POCH"), 2.0, "playoff stage bonus")
	assert_eq(MatchStorylinesRank.stage_bonus("Q3CH"), 1.0, "third qualifying bonus")
	assert_eq(MatchStorylinesRank.stage_bonus("Q2CH"), 0.5, "second qualifying bonus")
	assert_eq(MatchStorylinesRank.stage_bonus("Q1"), 0.0, "first qualifying is base")
	assert_eq(MatchStorylinesRank.stage_bonus("PS"), 0.0, "preliminary is base")
	assert_eq(MatchStorylinesRank.tag_base("TITLE RACE", "pre", {"gap": 1}), 76.5,
		"title race base")
	assert_eq(MatchStorylinesRank.tag_base("TITLE RACE", "pre", {"gap": 9}), 73.5,
		"title race gap clamp")
	assert_eq(MatchStorylinesRank.tag_base("TOP-4 CLASH", "pre",
		{"home_pos": 3, "away_pos": 4}), 64.0, "top-four base")
	assert_eq(MatchStorylinesRank.tag_base("GIANT-KILLING", "pre",
		{"gap": 2, "gap_basis": "tier"}), 75.0, "giant-killing tier bonus")
	assert_almost_eq(MatchStorylinesRank.tag_base("GIANT-KILLING", "pre",
		{"gap": 18.0, "gap_basis": "ovr"}), 75.6, 0.001, "giant-killing strength bonus")
	assert_eq(MatchStorylinesRank.tag_base("UPSET", "post",
		{"gap": 30, "gap_basis": "reputation"}), 85.0, "upset reputation bonus")
	assert_eq(MatchStorylinesRank.tag_base("LATE WINNER", "post", {"minute": 95}), 80.0,
		"late winner base")
	assert_eq(MatchStorylinesRank.tag_base("HAT-TRICK", "post", {"goals": 4}), 68.0,
		"hat-trick base")
	assert_almost_eq(MatchStorylinesRank.tag_base("STREAK SNAPPED", "post", {"run": 8}), 59.2,
		0.001, "streak snapped base")
	var title := _table([_pos("ENG-ARS1", 1, 10), _pos("ENG-TOT1", 2, 9)])
	var story_signal := MatchStorylinesScore.pre(
		_fixture("PL", "", "ENG-ARS1", "ENG-TOT1"), title)
	assert_almost_eq(float(story_signal.get("headline_score", 0.0)), 98.5, 0.001,
		"the pre signal lost its composite score")
	assert_almost_eq(float(story_signal.get("weight", -1.0)),
		float(story_signal.get("headline_score", -2.0)), 0.001,
		"the entry weight no longer mirrors headline_score")


func test_club_stature_lifts_headline_score_from_squads_reputations_and_tables() -> void:
	var fx := _fixture("PL", "", "ENG-ARS1", "ENG-CHE1")
	var squads := _raw_ctx({"clubs": {"ENG-ARS1": {"strength": 90.0},
		"ENG-CHE1": {"strength": 70.0}}})
	assert_almost_eq(MatchStorylinesRank.club_stature_bonus(fx, squads),
		(80.0 - 55.0) / 35.0 * 12.0, 0.001, "squad strength stature")
	var reps := _raw_ctx({"reps": {"ENG-ARS1": 100, "ENG-CHE1": 100}})
	assert_almost_eq(MatchStorylinesRank.club_stature_bonus(fx, reps), 12.0, 0.001,
		"reputation fallback stature")
	var rep_only := _raw_ctx({"reps": {"ENG-ARS1": 80, "ENG-CHE1": 80},
		"clubs": {"ENG-ARS1": {"strength": 0.0}, "ENG-CHE1": {"strength": 0.0}}})
	assert_almost_eq(MatchStorylinesRank.club_stature_bonus(fx, rep_only),
		9.6, 0.001, "reputation stature without squads")
	var ucl := _fixture("UCL", "Q3CH", "ENG-ARS1", "ENG-CHE1")
	var europe := _raw_ctx({"clubs": {"ENG-ARS1": {"strength": 80.0},
		"ENG-CHE1": {"strength": 80.0}},
		"uefa": {"ENG-ARS1": 70.0, "ENG-CHE1": 70.0}})
	assert_almost_eq(MatchStorylinesRank.club_stature_bonus(ucl, europe),
		(80.0 - 55.0) / 35.0 * 12.0 + 4.0, 0.001, "UEFA five-year coefficient lift")
	var lib := _fixture("LIB", "GS", "ENG-ARS1", "ENG-CHE1")
	var south := _raw_ctx({"clubs": {"ENG-ARS1": {"strength": 80.0},
		"ENG-CHE1": {"strength": 80.0}},
		"conmebol": {"ENG-ARS1": 100.0, "ENG-CHE1": 100.0}})
	assert_almost_eq(MatchStorylinesRank.club_stature_bonus(lib, south),
		(80.0 - 55.0) / 35.0 * 12.0 + 4.0, 0.001, "CONMEBOL normalized lift")
	var afc := _fixture("ACLE", "GS", "ENG-ARS1", "ENG-CHE1")
	var east := _raw_ctx({"clubs": {"ENG-ARS1": {"strength": 80.0},
		"ENG-CHE1": {"strength": 80.0}},
		"afc": {"ENG-ARS1": 100.0, "ENG-CHE1": 100.0}})
	assert_almost_eq(MatchStorylinesRank.club_stature_bonus(afc, east),
		(80.0 - 55.0) / 35.0 * 12.0 + 4.0, 0.001, "AFC slot order lift")


func test_composite_headline_order_and_shared_comparator() -> void:
	var pool: Array = []
	var title := _table([_pos("ENG-ARS1", 1, 10), _pos("ENG-TOT1", 2, 9)])
	var race := _fixture("PL", "", "ENG-ARS1", "ENG-TOT1")
	race["id"] = "story-race"
	pool.append(MatchStorylines._wrap(race, MatchStorylinesScore.pre(race, title), "pre"))
	var cup := _fixture("FAC", "R4", "ENG-ARS1", "ENG-CHE1")
	cup["id"] = "story-cup"
	pool.append(MatchStorylines._wrap(cup,
		MatchStorylinesScore.pre(cup, _raw_ctx()), "pre"))
	var heads := MatchStorylines._headlines(pool)
	assert_eq(str(((heads[0] as Dictionary)["fixture"] as Dictionary)["id"]), "story-race",
		"composite score did not outrank a cup round")
	assert_true(MatchStorylines.compare_entries(pool[0], pool[1]),
		"the shared comparator disagreed with the headline order")
	var first := {"headline_score": 80.0, "rank": 4, "fixture": {"id": "a"}}
	var second := {"headline_score": 80.0, "rank": 3, "fixture": {"id": "b"}}
	assert_true(MatchStorylines.compare_entries(second, first), "rank tie-break failed")
	var third := {"headline_score": 80.0, "rank": 3, "fixture": {"id": "a"}}
	assert_true(MatchStorylines.compare_entries(third, second), "fixture id tie-break failed")
	assert_false(MatchStorylines.compare_entries(first, second), "comparator order flipped")


func test_giant_killing_and_upset_are_bidirectional_and_fact_backed() -> void:
	var away_underdog := _fixture("FAC", "R4", "ENG-ARS1", "ENG-WOL1")
	var ctx := _raw_ctx({"clubs": {"ENG-ARS1": {"tier": 1}, "ENG-WOL1": {"tier": 3}}})
	var story_signal := MatchStorylinesScore.pre(away_underdog, ctx)
	assert_eq(str(story_signal.get("tag", "")), "GIANT-KILLING", "away underdog lost its tag")
	var facts: Dictionary = story_signal.get("facts", {})
	assert_eq(str(facts.get("underdog_id", "")), "ENG-WOL1", "underdog id")
	assert_eq(str(facts.get("underdog_side", "")), "away", "underdog side")
	assert_eq(str(facts.get("giant_id", "")), "ENG-ARS1", "giant id")
	assert_eq(str(facts.get("underdog_name", "")), "Away", "underdog name")
	assert_eq(str(facts.get("giant_name", "")), "Home", "giant name")
	assert_eq(str(facts.get("reason", "")), "tier_gap", "tier gap reason")
	assert_eq(str(facts.get("gap_basis", "")), "tier", "tier gap basis")
	assert_eq(int(facts.get("gap", 0)), 2, "tier gap size")
	assert_eq(int(facts.get("underdog_tier", 0)), 3, "underdog tier fact")
	assert_eq(int(facts.get("giant_tier", 0)), 1, "giant tier fact")
	assert_eq(int(facts.get("home_tier", 0)), 1, "home tier fact")
	assert_eq(int(facts.get("away_tier", 0)), 3, "away tier fact")
	assert_eq(StorylinePredicates.raw_pre(away_underdog, "2026-09-01", ctx), "GIANT-KILLING",
		"raw pre dropped the away underdog")
	var strength_ctx := _raw_ctx({"clubs": {"ENG-ARS1": {"tier": 1, "strength": 68.0},
		"ENG-WOL1": {"tier": 1, "strength": 80.0}}})
	story_signal = MatchStorylinesScore.pre(away_underdog, strength_ctx)
	assert_eq(str(story_signal.get("tag", "")), "GIANT-KILLING", "squad-strength giant-killing")
	facts = story_signal.get("facts", {})
	assert_eq(str(facts.get("reason", "")), "strength_gap", "strength gap reason")
	assert_eq(str(facts.get("gap_basis", "")), "ovr", "strength gap basis")
	assert_almost_eq(float(facts.get("gap", 0.0)), 12.0, 0.001, "strength gap size")
	assert_eq(str(facts.get("underdog_side", "")), "home", "home underdog side")
	assert_eq(StorylinePredicates.raw_pre(away_underdog, "2026-09-01", strength_ctx),
		"GIANT-KILLING", "raw pre dropped the squad-strength mismatch")
	var even := _raw_ctx({"clubs": {"ENG-ARS1": {"tier": 1, "strength": 80.0},
		"ENG-WOL1": {"tier": 1, "strength": 75.0}},
		"reps": {"ENG-ARS1": 10, "ENG-WOL1": 95}})
	assert_eq(str(MatchStorylinesScore.pre(away_underdog, even).get("tag", "")), "KNOCKOUT",
		"reputation overrode known squad strengths")
	assert_eq(StorylinePredicates.raw_pre(away_underdog, "2026-09-01", even), "KNOCKOUT",
		"raw pre let reputation override known squad strengths")
	var rep_ctx := _raw_ctx({"clubs": {"ENG-ARS1": {"tier": 1, "strength": 0.0},
		"ENG-WOL1": {"tier": 1, "strength": 0.0}},
		"reps": {"ENG-ARS1": 40, "ENG-WOL1": 90}})
	story_signal = MatchStorylinesScore.pre(away_underdog, rep_ctx)
	assert_eq(str(story_signal.get("tag", "")), "GIANT-KILLING", "reputation fallback lost tag")
	assert_eq(str((story_signal.get("facts", {}) as Dictionary).get("gap_basis", "")),
		"reputation", "reputation fallback basis")
	assert_eq(StorylinePredicates.raw_pre(away_underdog, "2026-09-01", rep_ctx),
		"GIANT-KILLING", "raw pre dropped the reputation fallback")
	var upset_fx := _fixture("UCL", "Q3", "ENG-ARS1", "ENG-BUX1")
	upset_fx["status"] = "played"
	upset_fx["home_goals"] = 0
	upset_fx["away_goals"] = 1
	var upset_ctx := _raw_ctx({"clubs": {"ENG-ARS1": {"tier": 1}, "ENG-BUX1": {"tier": 6}}})
	var upset := MatchStorylinesScore.post(upset_fx, [_goal(20, "ENG-BUX1")], upset_ctx)
	assert_eq(str(upset.get("tag", "")), "UPSET", "away cup upset lost its tag")
	var upset_facts: Dictionary = upset.get("facts", {})
	assert_eq(str(upset_facts.get("underdog_id", "")), "ENG-BUX1", "upset underdog id")
	assert_eq(str(upset_facts.get("underdog_side", "")), "away", "upset underdog side")
	assert_eq(str(upset_facts.get("giant_id", "")), "ENG-ARS1", "upset giant id")
	assert_eq(str(upset_facts.get("reason", "")), "tier_gap", "upset tier reason")
	assert_eq(int(upset_facts.get("gap", 0)), 5, "upset tier gap")
	assert_eq(int(upset_facts.get("underdog_tier", 0)), 6, "upset underdog tier")
	assert_eq(int(upset_facts.get("giant_tier", 0)), 1, "upset giant tier")
	assert_eq(StorylinePredicates.raw_post(upset_fx, [], upset_ctx), "UPSET",
		"raw post dropped the away upset")
	var strength_upset := _fixture("PL", "", "ENG-ARS1", "ENG-CHE1")
	strength_upset["status"] = "played"
	strength_upset["home_goals"] = 0
	strength_upset["away_goals"] = 1
	var su_ctx := _raw_ctx({"clubs": {"ENG-ARS1": {"tier": 1, "strength": 82.0},
		"ENG-CHE1": {"tier": 1, "strength": 70.0}}})
	upset = MatchStorylinesScore.post(strength_upset, [], su_ctx)
	assert_eq(str(upset.get("tag", "")), "UPSET", "squad-strength upset lost its tag")
	assert_eq(str((upset.get("facts", {}) as Dictionary).get("gap_basis", "")), "ovr",
		"squad-strength upset basis")
	assert_almost_eq(float((upset.get("facts", {}) as Dictionary).get("gap", 0.0)), 12.0,
		0.001, "squad-strength upset gap")
	assert_eq(StorylinePredicates.raw_post(strength_upset, [], su_ctx), "UPSET",
		"raw post dropped the squad-strength upset")
	var giant_win := _fixture("FAC", "R4", "ENG-ARS1", "ENG-BUX1")
	giant_win["status"] = "played"
	giant_win["home_goals"] = 1
	giant_win["away_goals"] = 0
	var giant_ctx := _raw_ctx({"clubs": {"ENG-ARS1": {"tier": 1, "strength": 60.0},
		"ENG-BUX1": {"tier": 6, "strength": 90.0}}})
	assert_ne(str(MatchStorylinesScore.post(giant_win, [_goal(20, "ENG-ARS1")],
		giant_ctx).get("tag", "")), "UPSET", "a giant win was called an upset")
	assert_eq(StorylinePredicates.raw_post(giant_win, [], giant_ctx), "",
		"raw post called a giant win an upset")
	var rep_upset := _fixture("PL", "", "ENG-ARS1", "ENG-CHE1")
	rep_upset["status"] = "played"
	rep_upset["home_goals"] = 0
	rep_upset["away_goals"] = 1
	var ru_ctx := _raw_ctx({"clubs": {"ENG-ARS1": {"tier": 1, "strength": 0.0},
		"ENG-CHE1": {"tier": 1, "strength": 0.0}},
		"reps": {"ENG-ARS1": 80, "ENG-CHE1": 40}})
	upset = MatchStorylinesScore.post(rep_upset, [], ru_ctx)
	assert_eq(str(upset.get("tag", "")), "UPSET", "reputation upset lost its tag")
	assert_eq(str((upset.get("facts", {}) as Dictionary).get("gap_basis", "")), "reputation",
		"reputation upset basis")
	assert_eq(StorylinePredicates.raw_post(rep_upset, [], ru_ctx), "UPSET",
		"raw post dropped the reputation upset")


func test_context_loads_squad_strength_and_continental_stature() -> void:
	var fixtures := [
		{"id": "ctx-ucl", "competition_id": "UCL", "stage": "GS", "date": "2026-08-01",
			"home_club_id": "ENG-ARS1", "away_club_id": "ENG-CHE1"},
		{"id": "ctx-lib", "competition_id": "LIB", "stage": "GS", "date": "2026-08-01",
			"home_club_id": "BRA-PAL1", "away_club_id": "ENG-ARS1"},
		{"id": "ctx-afc", "competition_id": "ACLE", "stage": "GS", "date": "2026-08-01",
			"home_club_id": "KSA-HIL1", "away_club_id": "ENG-ARS1"},
	]
	var context := MatchStorylinesContext.load_context("2026-08-01", fixtures)
	var clubs: Dictionary = context.get("clubs", {})
	assert_true(float((clubs.get("ENG-ARS1", {}) as Dictionary).get("strength", 0.0)) > 0.0,
		"context did not load top-11 squad strength")
	assert_true(float((clubs.get("KSA-HIL1", {}) as Dictionary).get("strength", 0.0)) > 0.0,
		"context did not load AFC club strength")
	var uefa: Dictionary = context.get("uefa", {})
	assert_true(uefa.has("ENG-ARS1"), "UEFA five-year table not loaded")
	var conmebol: Dictionary = context.get("conmebol", {})
	assert_true(conmebol.has("BRA-PAL1"), "CONMEBOL ranking not loaded")
	assert_true(float(conmebol.get("BRA-PAL1", 0.0)) > 0.0, "CONMEBOL club not normalized")
	assert_almost_eq(float(conmebol.get("ENG-ARS1", -1.0)), 0.0, 0.001, "unranked club not zero")
	var afc: Dictionary = context.get("afc", {})
	assert_true(afc.has("KSA-HIL1"), "AFC slot order not loaded")
	assert_true(float(afc.get("KSA-HIL1", 0.0)) > 0.0, "AFC club slot not normalized")
	assert_almost_eq(float(afc.get("ENG-ARS1", -1.0)), 0.0, 0.001, "unranked AFC club not zero")
	var ucl_context := MatchStorylinesContext.load_context("2026-08-01",
		[{"id": "ctx-only-ucl", "competition_id": "UCL", "stage": "GS",
			"date": "2026-08-01", "home_club_id": "ENG-ARS1", "away_club_id": "ENG-CHE1"}])
	assert_false((ucl_context.get("conmebol", {}) as Dictionary).has("ENG-ARS1"),
		"CONMEBOL lookup ran for a non-CONMEBOL day")
