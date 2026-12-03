extends GdToolsTest


const SEEDS := 60

var SAVE_DIR := TestScratch.dir("saves_match_report_fuzz_693")
var CACHE_DIR := TestScratch.dir("cache_match_report_fuzz_693")
const CLIP_SEED := 6693

var pristine_ready := false
var opened: Array = []


func before_all() -> void:
	MatchReportConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_report_fuzz_pristine", "generated", "fixture_days",
		CLIP_SEED, ["PL"], false)
	assert_not_null(built, "the report fuzz pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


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


func _fresh(name: String) -> LeagueSeason:
	assert_true(pristine_ready, "the report fuzz pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _xi() -> Array:
	return StrongestXI.pick(TeamData.get_team("ENG-MCI1"))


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


func test_a_short_or_empty_side_keeps_every_goal_attributable() -> void:
	for size in [0, 1, 3, 5]:
		var xi := _xi().slice(0, size)
		for seed in range(1, 41):
			var events := MatchEvents.side(seed, "short-%d-%d" % [size, seed], "ENG-MCI1", xi, 6)
			var exit_at := {}
			for e in events:
				var kind := str(e["kind"])
				if kind != "red" and kind != "injury":
					continue
				var id := str(e["player_id"])
				if not exit_at.has(id):
					exit_at[id] = int(e["minute"])
			for e in events:
				if str(e["kind"]) != "goal":
					continue
				var id := str(e["player_id"])
				if exit_at.has(id):
					assert_lt(int(e["minute"]), int(exit_at[id]),
						"size %d seed %d stamped a goal after the scorer left" % [size, seed])
			var count := MatchEvents.scored(events, "ENG-MCI1")
			var reduced := MatchEvents.reduce_score(Vector2i(6, 0), events, "ENG-MCI1", "X")
			assert_eq(reduced.x, count,
				"size %d seed %d reduced the score past its goal events" % [size, seed])


func test_a_full_side_never_loses_a_goal_to_the_score_reduction() -> void:
	var xi := _xi()
	for seed in range(1, 61):
		var events := MatchEvents.side(seed, "full-%d" % seed, "ENG-MCI1", xi, 6)
		var reduced := MatchEvents.reduce_score(Vector2i(6, 0), events, "ENG-MCI1", "X")
		assert_eq(reduced.x, 6, "seed %d lost a goal on a full side" % seed)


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


func test_the_auto_clips_always_number_the_saved_score() -> void:
	var away := "ENG-BUR1"
	for seed in range(1, 31):
		var home_goals := seed % 5
		var away_goals := (seed * 3) % 4
		var events: Array = []
		events.append_array(MatchEvents.side(seed + 11, "fuzz-CLIP", "ENG-MCI1", _xi(),
			home_goals))
		events.append_array(MatchEvents.side(seed + 23, "fuzz-CLIP", away,
			StrongestXI.pick(TeamData.get_team(away)), away_goals))
		var clips := _build_clips("fuzz-CLIP", events, "ENG-MCI1")
		var goal_events := 0
		for e in events:
			if str(e.get("kind", "")) == "goal":
				goal_events += 1
		assert_eq(clips.size(), goal_events, "seed %d clips do not cover its goals" % seed)
		assert_eq(clips.size(), home_goals + away_goals,
			"seed %d clips do not cover its score" % seed)
		var score := [0, 0]
		var minute := -1
		for row in clips:
			assert_gte(int(row["minute"]), minute, "seed %d clips are out of order" % seed)
			minute = int(row["minute"])
			if str(row["club_id"]) == "ENG-MCI1":
				score[0] += 1
			else:
				score[1] += 1
		assert_eq(score[0], home_goals, "seed %d running home score drifted" % seed)
		assert_eq(score[1], away_goals, "seed %d running away score drifted" % seed)
		var breaches := MatchReportClips.evaluate(events, clips, "ENG-MCI1", away,
			home_goals, away_goals)
		assert_eq(breaches.size(), 0,
			"seed %d reported %s" % [seed, JSON.stringify(breaches)])


func test_a_short_clip_list_is_caught_at_every_seed() -> void:
	var away := "ENG-BUR1"
	for seed in range(1, 21):
		var events: Array = []
		events.append_array(MatchEvents.side(seed + 11, "fuzz-SHORT", "ENG-MCI1", _xi(), 3))
		events.append_array(MatchEvents.side(seed + 23, "fuzz-SHORT", away,
			StrongestXI.pick(TeamData.get_team(away)), 2))
		var clips := _build_clips("fuzz-SHORT", events, "ENG-MCI1")
		clips.pop_back()
		var breaches := MatchReportClips.evaluate(events, clips, "ENG-MCI1", away, 3, 2)
		var ids: Array = []
		for item in breaches:
			ids.append(str(item.get("id", "")))
		assert_true(ids.has(MatchReportConstraints.ID_CLIP_COUNT),
			"seed %d missed a short clip list (got %s)" % [seed, str(ids)])
		assert_true(ids.has(MatchReportConstraints.ID_CLIP_SCORE),
			"seed %d missed the score shortfall (got %s)" % [seed, str(ids)])


func test_seeded_auto_fixtures_keep_their_clips_on_the_scoreline() -> void:
	var season := _fresh("clips_fuzz")
	var days := 0
	while days < 2 and season.matches_remaining() > 0:
		var settled := season.advance()
		if bool(settled.get("complete", false)):
			break
		days += 1
	var report := MatchReportConstraints.scan("clips")
	assert_true(bool(report.get("ok", false)),
		"the settled save reported %s" % JSON.stringify(report.get("breaches")))
	var played := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status = 'played';").get("n", 0))
	assert_gt(played, 0, "the fuzz settled no fixtures to check")


func _build_clips(fixture_id: String, events: Array, home: String) -> Array:
	var rows: Array = []
	var score := [0, 0]
	for e in LeagueHighlights.goal_rows(events):
		if str(e.get("club_id", "")) == home:
			score[0] += 1
		else:
			score[1] += 1
		rows.append({
			"fixture_id": fixture_id, "goal_index": rows.size(),
			"minute": int(e.get("minute", 0)), "club_id": str(e.get("club_id", "")),
			"score": [int(score[0]), int(score[1])],
		})
	return rows


func test_a_tie_leg_draws_its_goals_and_extra_time_like_any_auto_fixture() -> void:
	var xi := _xi()
	for seed in range(1, SEEDS + 1):
		for extra in [0, 1, 2]:
			var goals := 3
			var events := MatchEvents.side(seed, "fuzz-TIE", "ENG-MCI1", xi, goals, extra)
			var counted := 0
			var beyond := 0
			var known := {}
			for p in xi:
				known[str(p["id"])] = true
			for e in events:
				assert_true(known.has(str(e["player_id"])),
					"a tie event named an outsider at seed %d" % seed)
				if str(e["kind"]) == "goal":
					counted += 1
					if int(e["minute"]) > 90:
						beyond += 1
			assert_eq(counted, goals, "the tie leg's goals do not number its score at seed %d" % seed)
			assert_eq(beyond, extra, "the tie leg's extra-time goals were mis-stamped at seed %d" % seed)


func _own_goal_pair() -> Dictionary:
	return {
		"home": "ENG-MCI1", "away": "ENG-BUR1",
		"hxi": StrongestXI.pick(TeamData.get_team("ENG-MCI1")),
		"axi": StrongestXI.pick(TeamData.get_team("ENG-BUR1")),
	}


func _own_goal_report(seed: int, pair: Dictionary, fixture_id: String) -> Array:
	var events: Array = []
	events.append_array(MatchEvents.side(seed + 11, fixture_id, str(pair["home"]),
		pair["hxi"], 4))
	events.append_array(MatchEvents.side(seed + 23, fixture_id, str(pair["away"]),
		pair["axi"], 3))
	return MatchEvents.promote_own_goals(events, seed, fixture_id, str(pair["home"]),
		str(pair["away"]), pair["hxi"], pair["axi"])


func test_every_seeded_own_goal_tag_is_lawful() -> void:
	var pair := _own_goal_pair()
	var marked := 0
	var roles := {}
	var clubs := {}
	for p in pair["hxi"]:
		roles[str(p["id"])] = str(p["role"])
		clubs[str(p["id"])] = str(pair["home"])
	for p in pair["axi"]:
		roles[str(p["id"])] = str(p["role"])
		clubs[str(p["id"])] = str(pair["away"])
	for seed in range(1, SEEDS + 1):
		var events := _own_goal_report(seed, pair, "fuzz-OG")
		var goals := 0
		for e in events:
			if str(e["kind"]) != "goal":
				continue
			goals += 1
			if not bool(e.get("own_goal", false)):
				continue
			marked += 1
			var gaining := str(e["club_id"])
			var conceding := str(pair["away"]) if gaining == str(pair["home"]) \
				else str(pair["home"])
			assert_false(bool(e.get("penalty", false)),
				"an own goal was also a penalty at seed %d" % seed)
			assert_in(str(roles.get(str(e["player_id"]), "")),
				["GK", "CB", "LCB", "RCB", "LB", "RB"],
				"the tagged man was not a defender at seed %d" % seed)
			assert_eq(str(clubs.get(str(e["player_id"]), "")), conceding,
				"the tagged man did not play for the conceding side at seed %d" % seed)
		assert_eq(goals, 7, "an own-goal tag moved the goal count at seed %d" % seed)
	assert_gt(marked, 0, "no seed ever marked an own goal")


func test_every_seeded_own_goal_tag_is_repeatable() -> void:
	var pair := _own_goal_pair()
	for seed in range(1, SEEDS + 1):
		var a := _own_goal_report(seed, pair, "fuzz-OG-REPLAY")
		var b := _own_goal_report(seed, pair, "fuzz-OG-REPLAY")
		assert_eq(a.size(), b.size(), "one seed produced two reports at seed %d" % seed)
		for i in range(mini(a.size(), b.size())):
			assert_eq(bool(a[i].get("own_goal", false)), bool(b[i].get("own_goal", false)),
				"an own-goal tag drifted at seed %d" % seed)
			assert_eq(str(a[i]["player_id"]), str(b[i]["player_id"]),
				"the tagged man drifted at seed %d" % seed)


func test_every_seeded_own_goal_assist_belongs_to_the_benefiting_side() -> void:
	var pair := _own_goal_pair()
	var clubs := {}
	for p in pair["hxi"]:
		clubs[str(p["id"])] = str(pair["home"])
	for p in pair["axi"]:
		clubs[str(p["id"])] = str(pair["away"])
	var assisted := 0
	for seed in range(1, SEEDS + 1):
		for e in _own_goal_report(seed, pair, "fuzz-OG-ASSIST"):
			if str(e["kind"]) != "goal" or not bool(e.get("own_goal", false)):
				continue
			var helper := str(e.get("assist_id", ""))
			if helper == "":
				continue
			assisted += 1
			assert_eq(str(clubs.get(helper, "")), str(e["club_id"]),
				"the own-goal assist came from the wrong side at seed %d" % seed)
	assert_gt(assisted, 0, "no own goal carried an assist to check")
