extends GdToolsTest


const SEEDS := 60
const CLIP_SEEDS := [6693, 7101, 7102, 7103, 7104, 7105, 7106, 7107]

var SAVE_DIR := TestScratch.dir("saves_match_report_fuzz_693")
var CACHE_DIR := TestScratch.dir("cache_match_report_fuzz_693")
var opened: Array = []


func before_all() -> void:
	MatchReportConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func after_all() -> void:
	MatchReportConstraints.assert_on_breach = true
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _xi() -> Array:
	return StrongestXI.pick(TeamData.get_team("ENG-MCI1"))


func _season(seed: int) -> LeagueSeason:
	var season := LeagueSeason.create("_match_report_fuzz_%d" % seed, "generated",
		"fixture_days", seed, ["PL"], false)
	assert_not_null(season, "seed %d did not create a season" % seed)
	opened.append(season)
	return season


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func test_penalty_goals_carry_no_assist_and_never_share_a_scorer() -> void:
	var xi := _xi()
	for seed in range(1, SEEDS + 1):
		var events := MatchEvents.side(seed, "fuzz-MCI-BUR", "ENG-MCI1", xi, 6)
		var scorers := {}
		for e in events:
			if str(e["kind"]) != "goal":
				continue
			scorers[int(e["minute"])] = str(e["player_id"])
			if bool(e.get("penalty", false)):
				assert_false(e.has("assist_id"), "a penalty carried an assist at seed %d" % seed)
		for e in events:
			if str(e["kind"]) != "assist":
				continue
			var minute := int(e["minute"])
			assert_true(scorers.has(minute), "an assist had no goal at seed %d" % seed)
			if scorers.has(minute):
				assert_ne(str(e["player_id"]), str(scorers[minute]),
					"an assist scored the goal at seed %d" % seed)


func test_events_name_the_selection_and_sit_in_the_window() -> void:
	var xi := _xi()
	var known := {}
	for p in xi:
		known[str(p["id"])] = true
	for seed in range(1, SEEDS + 1):
		for e in MatchEvents.side(seed, "fuzz-MCI-ARS", "ENG-MCI1", xi, 4):
			assert_true(known.has(str(e["player_id"])), "an event named an outsider at seed %d" % seed)
			assert_between(int(e["minute"]), 1, 90, "an event left the regulation window")


func test_extra_time_goals_are_split_and_stamped_after_90() -> void:
	var xi := _xi()
	for seed in range(1, SEEDS + 1):
		for extra in [1, 2, 3]:
			var events := MatchEvents.side(seed, "fuzz-ET", "ENG-MCI1", xi, 5, extra)
			var goals := 0
			var beyond := 0
			for e in events:
				var minute := int(e["minute"])
				if str(e["kind"]) == "goal":
					goals += 1
					if minute > 90:
						beyond += 1
				elif str(e["kind"]) != "assist":
					assert_lte(minute, 90, "a card or exit landed in extra time at seed %d" % seed)
			assert_eq(goals, 5, "the scoreline did not reach the report at seed %d" % seed)
			assert_eq(beyond, extra, "the extra-time goals were mis-stamped at seed %d" % seed)


func test_a_report_is_seeded_and_repeatable_including_penalties() -> void:
	var xi := _xi()
	for seed in range(1, 31):
		var a := MatchEvents.side(seed, "fuzz-REPLAY", "ENG-MCI1", xi, 4, 1)
		var b := MatchEvents.side(seed, "fuzz-REPLAY", "ENG-MCI1", xi, 4, 1)
		assert_eq(a.size(), b.size(), "one seed produced two reports at seed %d" % seed)
		for i in range(mini(a.size(), b.size())):
			assert_eq(int(a[i]["minute"]), int(b[i]["minute"]), "the minutes drifted")
			assert_eq(str(a[i]["player_id"]), str(b[i]["player_id"]), "the players drifted")
			assert_eq(bool(a[i].get("penalty", false)), bool(b[i].get("penalty", false)),
				"a penalty tag drifted")


func test_a_player_has_one_exit_minute_and_leaves_before_later_events() -> void:
	var xi := _xi()
	for seed in range(1, SEEDS + 1):
		for goals in [0, 3, 5]:
			var events := MatchEvents.side(seed, "fuzz-EXIT", "ENG-MCI1", xi, goals, 1)
			var exit_at := {}
			for e in events:
				var kind := str(e["kind"])
				if kind != "injury" and kind != "red":
					continue
				var id := str(e["player_id"])
				assert_eq(int(e["minute"]), int(exit_at.get(id, e["minute"])),
					"one player left at two minutes at seed %d" % seed)
				exit_at[id] = int(e["minute"])
			for e in events:
				var kind := str(e["kind"])
				if kind == "injury" or kind == "red":
					continue
				var id := str(e["player_id"])
				if exit_at.has(id):
					assert_lt(int(e["minute"]), int(exit_at[id]),
						"a %s named an exited player at seed %d" % [kind, seed])


func test_a_red_and_an_injury_on_one_player_both_survive() -> void:
	var rows := [
		{"player_id": "p1", "minute": 17, "kind": "red"},
		{"player_id": "p1", "minute": 72, "kind": "injury"},
	]
	var kept := MatchEvents.collapse_exits(rows)
	assert_eq(kept.size(), 2, "the later exit outcome was dropped")
	var seen := {}
	for row in kept:
		assert_eq(int(row["minute"]), 17, "the exit outcomes do not share the earlier minute")
		seen[str(row["kind"])] = true
	assert_true(seen.has("red") and seen.has("injury"), "an exit outcome went missing")


func test_a_clean_sweep_never_reports_a_second_exit_minute() -> void:
	var xi := _xi()
	for seed in range(1, SEEDS + 1):
		var events := MatchEvents.side(seed, "fuzz-SWEEP", "ENG-MCI1", xi, 3)
		var minutes := {}
		for e in events:
			var kind := str(e["kind"])
			if kind != "injury" and kind != "red":
				continue
			var id := str(e["player_id"])
			if minutes.has(id):
				assert_eq(int(e["minute"]), int(minutes[id]),
					"two exit minutes for one player at seed %d" % seed)
			minutes[id] = int(e["minute"])


func test_every_seeded_auto_day_keeps_the_clip_invariants() -> void:
	for seed in CLIP_SEEDS:
		var season := _season(seed)
		season.advance()
		var report := MatchReportConstraints.scan("clips")
		assert_true(bool(report.get("ok", false)),
			"seed %d reported %s" % [seed, JSON.stringify(report.get("breaches"))])


func test_the_clip_list_always_matches_the_report_events() -> void:
	for seed in CLIP_SEEDS:
		var season := _season(seed)
		season.advance()
		for fx in season.record.fixtures.all():
			var fixture_id := str(fx["id"])
			if str(fx.get("status", "")) != "played":
				continue
			var goals := 0
			for e in season.record.report.events(fixture_id):
				if str(e.get("kind", "")) == "goal":
					goals += 1
			assert_eq(season.record.clips.list(fixture_id).size(), goals,
				"seed %d, %s: clips and goal events disagree" % [seed, fixture_id])


func test_a_dropped_goal_event_is_caught_at_every_seed() -> void:
	for seed in CLIP_SEEDS:
		var season := _season(seed)
		season.advance()
		var target := PLDatabase.row(
			"SELECT e.fixture_id AS fixture_id FROM match_event e "
			+ "WHERE e.kind = 'goal' ORDER BY e.fixture_id, e.id LIMIT 1;")
		assert_false(target.is_empty(), "seed %d reported no goal at all" % seed)
		var fixture_id := str(target["fixture_id"])
		var before := _ids(MatchReportConstraints.scan("clips"))
		assert_false(before.has(MatchReportConstraints.ID_CLIP_EVENTS),
			"seed %d was already short before the plant" % seed)
		PLDatabase.execute(
			"DELETE FROM match_event WHERE id = (SELECT id FROM match_event "
			+ "WHERE fixture_id = ? AND kind = 'goal' ORDER BY id LIMIT 1);", [fixture_id])
		var after := _ids(MatchReportConstraints.scan("clips"))
		assert_true(after.has(MatchReportConstraints.ID_CLIP_EVENTS),
			"seed %d did not catch a dropped goal event (got %s)" % [seed, str(after)])


func test_a_dropped_clip_is_caught_at_every_seed() -> void:
	for seed in CLIP_SEEDS:
		var season := _season(seed)
		season.advance()
		var target := PLDatabase.row(
			"SELECT fixture_id FROM goal_highlight ORDER BY fixture_id, goal_index LIMIT 1;")
		assert_false(target.is_empty(), "seed %d stored no clip at all" % seed)
		var before := _ids(MatchReportConstraints.scan("clips"))
		assert_false(before.has(MatchReportConstraints.ID_CLIP_SCORE),
			"seed %d was already short before the plant" % seed)
		PLDatabase.execute(
			"DELETE FROM goal_highlight WHERE rowid = (SELECT rowid FROM goal_highlight "
			+ "WHERE fixture_id = ? ORDER BY goal_index LIMIT 1);", [str(target["fixture_id"])])
		var after := _ids(MatchReportConstraints.scan("clips"))
		assert_true(after.has(MatchReportConstraints.ID_CLIP_SCORE),
			"seed %d did not catch a dropped clip (got %s)" % [seed, str(after)])
