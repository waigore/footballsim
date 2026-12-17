extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_match_storylines")
var CACHE_DIR := TestScratch.dir("cache_test_match_storylines")
const SEED := 9219

var season: LeagueSeason = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeason.create("Storylines", "generated", "fixture_days", SEED)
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
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := int(a.get("rank", 99))
		var rb := int(b.get("rank", 99))
		if ra != rb:
			return ra < rb
		var wa := float(a.get("weight", 0.0))
		var wb := float(b.get("weight", 0.0))
		if not is_equal_approx(wa, wb):
			return wa > wb
		return str((a.get("fixture", {}) as Dictionary).get("id", "")) \
			< str((b.get("fixture", {}) as Dictionary).get("id", "")))
	var top_id := str(((entries[0] as Dictionary).get("fixture", {}) as Dictionary).get("id", ""))
	PLDatabase.execute(
		"UPDATE league_fixture SET watched = 0, watch_choice = 'auto' WHERE id = ?;", [top_id])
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
