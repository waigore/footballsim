extends GdToolsTest


func test_the_v1_template_is_this_league() -> void:
	var r := LeagueRules.defaults()
	assert_eq(int(r["win_points"]), 3, "a win is not three points")
	assert_eq(int(r["draw_points"]), 1, "a draw is not one point")
	assert_eq(int(r["ucl_places"]), 4, "UCL does not start at four places")
	assert_eq(int(r["uel_places"]), 1, "UEL is not the fifth place")
	assert_eq(int(r["uecl_places"]), 1, "UECL is not the sixth place")
	assert_eq(int(r["relegation_places"]), 3, "the drop is not three clubs")
	assert_eq(int(r["matchdays"]), 38, "a PL season is not 38 gameweeks")

func test_points_come_from_the_saved_rules() -> void:
	var r := LeagueRules.defaults()
	assert_eq(LeagueRules.points(2, 1, r), 3, "a win did not pay three")
	assert_eq(LeagueRules.points(1, 1, r), 1, "a draw did not pay one")
	assert_eq(LeagueRules.points(0, 2, r), 0, "a defeat paid something")
	var old := r.duplicate(true)
	old["win_points"] = 2
	old["draw_points"] = 1
	assert_eq(LeagueRules.points(2, 1, old), 2, "a save's own win value was ignored")

func test_table_bands_follow_the_places() -> void:
	var r := LeagueRules.defaults()
	assert_eq(LeagueRules.zone(1, r), "ucl", "1st is not a Champions League place")
	assert_eq(LeagueRules.zone(4, r), "ucl", "4th is not a Champions League place")
	assert_eq(LeagueRules.zone(5, r), "uel", "5th is not a Europa League place")
	assert_eq(LeagueRules.zone(6, r), "uecl", "6th is not a Conference League place")
	assert_eq(LeagueRules.zone(7, r), "", "7th is in Europe")
	assert_eq(LeagueRules.zone(17, r), "", "17th is already relegated")
	assert_eq(LeagueRules.zone(18, r), "relegation", "18th is not relegated")
	assert_eq(LeagueRules.zone(20, r), "relegation", "20th is not relegated")
	assert_eq(LeagueRules.zone_label("ucl"), "UCL", "the UCL band has no label")
	assert_eq(LeagueRules.zone_label("uel"), "UEL", "the UEL band has no label")
	assert_eq(LeagueRules.zone_label("uecl"), "UECL", "the UECL band has no label")
	assert_eq(LeagueRules.zone_label(""), "", "a neutral band invented a label")
	var places := LeagueRules.places(r)
	assert_eq(int(places["europe"]), 6, "the v1 European cut is not six clubs")


func test_a_stored_row_overlays_the_competition_template() -> void:
	var merged := LeagueRules.template_from("CH", {"weekend_bias": 0.5, "matchdays": 40})
	assert_eq(int(merged["clubs"]), 24, "the Championship club count was lost")
	assert_eq(int(merged["matchdays"]), 40, "the stored matchday count did not win")
	assert_almost_eq(float(merged["weekend_bias"]), 0.5, 0.001, "the stored weekend bias did not win")
	assert_eq(str(merged["playoff_format"]), "six_two_leg", "the Championship play-off format was lost")


func test_normalising_a_partial_row_keeps_the_template() -> void:
	var row := {"win_points": "2", "season_start": "2027-08-14", "weekend_bias": "0.9"}
	var rules := LeagueRules.normalize(row)
	assert_eq(int(rules["win_points"]), 2, "an override did not take")
	assert_eq(str(rules["season_start"]), "2027-08-14", "the window override did not take")
	assert_almost_eq(float(rules["weekend_bias"]), 0.9, 0.001, "the weekend bias did not take")
	assert_eq(int(rules["relegation_places"]), 3, "a missing field lost its default")

func test_setup_choices_are_validated() -> void:
	var r := LeagueRules.defaults("real")
	assert_eq(str(r["calendar_mode"]), "real", "a real setup was dropped")
	var bad := LeagueRules.defaults("nonsense")
	assert_eq(str(bad["calendar_mode"]), "generated", "a bad calendar mode was kept")


func _xi() -> Array:
	return LineupSelection.pick(TeamData.get_team("ENG-MCI1"))

func test_a_report_is_seeded_and_repeatable() -> void:
	var xi := _xi()
	var a := MatchEvents.side(77, "gw01-MCI-BUR", "ENG-MCI1", xi, 3)
	var b := MatchEvents.side(77, "gw01-MCI-BUR", "ENG-MCI1", xi, 3)
	var c := MatchEvents.side(78, "gw01-MCI-BUR", "ENG-MCI1", xi, 3)
	assert_eq(a.size(), b.size(), "one seed produced two reports")
	for i in range(a.size()):
		assert_eq(int(a[i]["minute"]), int(b[i]["minute"]), "the minutes drifted")
		assert_eq(str(a[i]["player_id"]), str(b[i]["player_id"]), "the players drifted")
	var same := true
	for i in range(a.size()):
		if str(a[i]["player_id"]) != str(c[i]["player_id"]) or int(a[i]["minute"]) != int(c[i]["minute"]):
			same = false
			break
	assert_false(same, "a different seed produced the same report")

func test_goals_become_goal_events() -> void:
	var events := MatchEvents.side(11, "gw02-LIV-MUN", "ENG-LIV1", _xi(), 4)
	var goals := 0
	for e in events:
		if str(e["kind"]) == "goal":
			goals += 1
			assert_eq(str(e["club_id"]), "ENG-LIV1", "a goal was credited to another club")
			assert_true(str(e["player_id"]) != "", "a goal has no scorer")
			assert_gte(int(e["minute"]), 1, "a goal came before kick-off")
			assert_lte(int(e["minute"]), 90, "a goal came after full time")
	assert_eq(goals, 4, "the scoreline did not reach the report")

func test_scorers_follow_the_position_priors() -> void:
	var xi := _xi()
	var forwards := 0
	var defenders := 0
	var goals := 0
	for seed in range(1, 41):
		for e in MatchEvents.side(seed, "gw03-MCI-MUN", "ENG-MCI1", xi, 6):
			if str(e["kind"]) != "goal":
				continue
			goals += 1
			var role := _role_of(xi, str(e["player_id"]))
			if role in ["ST", "LW", "RW", "CAM"]:
				forwards += 1
			elif role in ["RCB", "LCB", "CB", "RB", "LB"]:
				defenders += 1
	assert_gt(goals, 0, "no goals were generated at all")
	assert_gt(forwards, defenders * 3, "goals do not favour the front line")

func test_cards_favour_the_physical_roles() -> void:
	var xi := _xi()
	var cards := 0
	var back := 0
	for seed in range(1, 41):
		for e in MatchEvents.side(seed, "gw04-BUR-MCI", "BUR", xi, 0):
			if str(e["kind"]) not in ["yellow", "red"]:
				continue
			cards += 1
			if _role_of(xi, str(e["player_id"])) in ["RDM", "LDM", "CM", "RCB", "LCB", "RB", "LB"]:
				back += 1
	assert_gt(cards, 40, "the report has almost no cards")
	assert_gt(back, cards / 2, "cards do not favour the defensive roles")

func test_a_clean_sheet_still_reports_cards() -> void:
	var events := MatchEvents.side(5, "gw05-EVE-FUL", "ENG-EVE1", _xi(), 0)
	var goals := 0
	for e in events:
		if str(e["kind"]) == "goal":
			goals += 1
	assert_eq(goals, 0, "a 0-goal side reported goals")
	assert_gt(events.size(), 0, "a 0-0 side produced no events at all")

func test_every_event_names_a_player_from_the_xi() -> void:
	var xi := _xi()
	var known := {}
	for p in xi:
		known[str(p["id"])] = true
	for e in MatchEvents.side(3, "gw06-MCI-ARS", "ENG-MCI1", xi, 2):
		assert_true(known.has(str(e["player_id"])), "an event names a player outside the XI")
		assert_eq(str(e["fixture_id"]), "gw06-MCI-ARS", "an event lost its fixture")
		assert_gte(int(e["minute"]), 1, "an event came before kick-off")
		assert_lte(int(e["minute"]), 90, "an event came after full time")

func test_empty_sides_and_zero_weights_are_safe() -> void:
	var empty := MatchEvents.side(1, "gw07-X-Y", "X", [], 3)
	assert_eq(empty.size(), 0, "an empty XI produced events")
	assert_eq(MatchEvents.scored(empty, "X"), 0, "an empty XI still counted a goal")
	assert_eq(MatchEvents.reduce_score(Vector2i(3, 0), empty, "X", "Y").x, 0,
		"an empty side kept a score the report cannot attribute")
	assert_eq(MatchEvents.side(1, "gw07-X-Y", "X", _xi(), 0).size() >= 0, true, "zero goals broke the report")
	var rng := RandomNumberGenerator.new()
	assert_true(MatchEventDraw.pick([], MatchEvents.GOAL_SHARE, "sho", rng).is_empty(),
		"an empty XI returned a scorer")


func test_a_goal_after_the_side_has_left_is_drawn_earlier() -> void:
	var xi := [{"id": "p1", "role": "ST", "sho": 80, "pas": 60, "name": "Lone"}]
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	MatchEventDraw._draw_goal(rng, "fx-short", "X", xi, {"p1": 10}, 55, false, out)
	var goals := MatchEvents.scored(out, "X")
	assert_eq(goals, 1, "a lone striker who left at 10' still had a goal at 55'")
	for e in out:
		if str(e["kind"]) != "goal":
			continue
		assert_eq(str(e["player_id"]), "p1", "the drawn goal named another player")
		assert_lt(int(e["minute"]), 10, "the goal was stamped after the only player left")


func test_a_short_side_keeps_every_goal_attributable() -> void:
	var xi := _xi().slice(0, 3)
	for seed in range(1, 41):
		var events := MatchEvents.side(seed, "short-%d" % seed, "ENG-MCI1", xi, 6)
		var exit_at := _exit_minutes(events)
		for e in events:
			if str(e["kind"]) != "goal":
				continue
			var id := str(e["player_id"])
			if exit_at.has(id):
				assert_lt(int(e["minute"]), int(exit_at[id]),
					"seed %d stamped a goal after the scorer left" % seed)
		var count := MatchEvents.scored(events, "ENG-MCI1")
		var reduced := MatchEvents.reduce_score(Vector2i(6, 0), events, "ENG-MCI1", "X")
		assert_eq(reduced.x, count, "the reduced score drifted from the goal events at seed %d" % seed)
		if _all_left_by_first_minute(xi, exit_at):
			assert_lte(reduced.x, 6, "an emptied side invented a goal at seed %d" % seed)
		else:
			assert_eq(count, 6, "a side still on the pitch dropped a goal at seed %d" % seed)


func _all_left_by_first_minute(xi: Array, exit_at: Dictionary) -> bool:
	for p in xi:
		if int(exit_at.get(str(p["id"]), 999)) > 1:
			return false
	return true


func _exit_minutes(events: Array) -> Dictionary:
	var out := {}
	for e in events:
		var kind := str(e["kind"])
		if kind != "red" and kind != "injury":
			continue
		var id := str(e["player_id"])
		if not out.has(id):
			out[id] = int(e["minute"])
	return out


func test_penalty_goals_are_tagged_and_carry_no_assist() -> void:
	var xi := _xi()
	var goals := 0
	var penalties := 0
	for seed in range(1, 61):
		for e in MatchEvents.side(seed, "gw08-MCI-MUN", "ENG-MCI1", xi, 6):
			if str(e["kind"]) != "goal":
				continue
			goals += 1
			if not bool(e.get("penalty", false)):
				continue
			penalties += 1
			assert_false(e.has("assist_id"), "a penalty carried an assist")
			assert_false(e.has("assist_name"), "a penalty carried an assist")
	assert_gt(penalties, 0, "not one synthetic goal was a penalty")
	var share := float(penalties) / float(goals)
	assert_between(share, 0.02, 0.20, "the penalty share is off the engine's own")


func test_penalty_tags_never_change_the_goal_count() -> void:
	var xi := _xi()
	for seed in range(1, 41):
		var goals := 0
		for e in MatchEvents.side(seed, "gw10-BUR-MCI", "BUR", xi, 5):
			if str(e["kind"]) == "goal":
				goals += 1
		assert_eq(goals, 5, "a tagged report lost or added a goal at seed %d" % seed)


func test_penalty_tags_are_seeded_with_the_report() -> void:
	var xi := _xi()
	var a := MatchEvents.side(171, "gw09-MCI-ARS", "ENG-MCI1", xi, 5)
	var b := MatchEvents.side(171, "gw09-MCI-ARS", "ENG-MCI1", xi, 5)
	assert_eq(a.size(), b.size(), "one seed produced two reports")
	for i in range(a.size()):
		assert_eq(bool(a[i].get("penalty", false)), bool(b[i].get("penalty", false)),
			"a penalty tag drifted between replays")
		assert_eq(str(a[i]["player_id"]), str(b[i]["player_id"]), "a scorer drifted between replays")


func test_a_player_who_leaves_takes_no_further_part() -> void:
	var xi := _xi()
	var exits_seen := 0
	for seed in range(1, 81):
		for goals in [0, 3, 5]:
			var events := MatchEvents.side(seed, "gw11-MCI-BUR", "ENG-MCI1", xi, goals)
			var exit_at := {}
			for e in events:
				var kind := str(e["kind"])
				if kind != "injury" and kind != "red":
					continue
				var id := str(e["player_id"])
				if exit_at.has(id):
					assert_eq(int(e["minute"]), int(exit_at[id]),
						"one body left at two different minutes at seed %d" % seed)
					continue
				exit_at[id] = int(e["minute"])
			exits_seen += exit_at.size()
			for e in events:
				var kind := str(e["kind"])
				if kind == "injury" or kind == "red":
					continue
				var id := str(e["player_id"])
				if not exit_at.has(id):
					continue
				assert_lt(int(e["minute"]), int(exit_at[id]),
					"a %s at %d' names a player who left at %d' (seed %d, %d goals)" % [
						kind, int(e["minute"]), int(exit_at[id]), seed, goals])
	assert_gt(exits_seen, 40, "the sweep never saw a player leave the pitch")


func test_an_exit_never_costs_the_report_a_goal() -> void:
	var xi := _xi()
	var injury_reports := 0
	for seed in range(1, 61):
		var events := MatchEvents.side(seed, "gw12-MCI-ARS", "ENG-MCI1", xi, 4)
		var goals := 0
		var hurt := false
		for e in events:
			var kind := str(e["kind"])
			if kind == "goal":
				goals += 1
			elif kind == "injury":
				hurt = true
		assert_eq(goals, 4, "seed %d lost or added a goal" % seed)
		if hurt:
			injury_reports += 1
	assert_gt(injury_reports, 0, "the sweep never injured a body")


func test_a_watched_match_takes_an_injured_player_out_of_play() -> void:
	var eng := MatchEngine.new(321, "ENG-MUN1", "ENG-MCI1")
	var hurt = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			hurt = p
			break
	assert_not_null(hurt, "the engine fielded no outfield player")
	eng._injure(hurt)
	assert_true(bool(hurt.injured), "the knock did not take")
	var still_named: bool = eng.by_id.has(int(hurt.id))
	assert_true(bool(hurt.sent_off) or not still_named,
		"an injured player stayed available to the engine")

func test_a_red_and_an_injury_keep_one_exit_minute() -> void:
	var rows := [
		{"player_id": "p1", "minute": 61, "kind": "injury"},
		{"player_id": "p1", "minute": 24, "kind": "red"},
	]
	var kept := MatchEvents.collapse_exits(rows)
	assert_eq(kept.size(), 2, "the later exit outcome was dropped")
	for row in kept:
		assert_eq(int(row["minute"]), 24, "the exit outcomes do not share the earlier minute")


func _own_goal_sides() -> Dictionary:
	return {
		"home": LineupSelection.pick(TeamData.get_team("ENG-MCI1")),
		"away": LineupSelection.pick(TeamData.get_team("ENG-BUR1")),
	}


func _draw_own_goals(seed: int, fixture_id: String) -> Array:
	var sides := _own_goal_sides()
	var events: Array = []
	events.append_array(MatchEvents.side(seed + 11, fixture_id, "ENG-MCI1",
		sides["home"], 4))
	events.append_array(MatchEvents.side(seed + 23, fixture_id, "ENG-BUR1",
		sides["away"], 3))
	return MatchEvents.promote_own_goals(events, seed, fixture_id, "ENG-MCI1", "ENG-BUR1",
		sides["home"], sides["away"])


func test_an_own_goal_is_a_goal_for_the_side_that_gained_it() -> void:
	var marked := 0
	for seed in range(1, 61):
		var events := _draw_own_goals(seed, "og-%d" % seed)
		var goals := 0
		for e in events:
			if str(e["kind"]) != "goal":
				continue
			goals += 1
			if not bool(e.get("own_goal", false)):
				continue
			marked += 1
			assert_false(bool(e.get("penalty", false)), "an own goal was also a penalty at seed %d" % seed)
		assert_eq(goals, 7, "seed %d lost or added a goal to the tag" % seed)
	assert_gt(marked, 0, "not one synthetic goal was marked an own goal")


func test_an_own_goal_names_a_defender_on_the_conceding_side() -> void:
	var sides := _own_goal_sides()
	var roles := {}
	var clubs := {}
	for p in sides["home"] + sides["away"]:
		roles[str(p["id"])] = str(p["role"])
		clubs[str(p["id"])] = "ENG-MCI1" if sides["home"].has(p) else "ENG-BUR1"
	var marked := 0
	for seed in range(1, 61):
		for e in _draw_own_goals(seed, "og-role-%d" % seed):
			if str(e["kind"]) != "goal" or not bool(e.get("own_goal", false)):
				continue
			marked += 1
			var id := str(e["player_id"])
			var gaining := str(e["club_id"])
			var conceding := "ENG-BUR1" if gaining == "ENG-MCI1" else "ENG-MCI1"
			assert_eq(str(clubs.get(id, "")), conceding,
				"the tagged man does not play for the conceding side at seed %d" % seed)
			assert_in(str(roles.get(id, "")), ["GK", "CB", "LCB", "RCB", "LB", "RB"],
				"the tagged man is not a defender at seed %d" % seed)
	assert_gt(marked, 0, "not one synthetic goal was marked an own goal")


func test_an_own_goal_assist_belongs_to_the_benefiting_side() -> void:
	var sides := _own_goal_sides()
	var clubs := {}
	for p in sides["home"]:
		clubs[str(p["id"])] = "ENG-MCI1"
	for p in sides["away"]:
		clubs[str(p["id"])] = "ENG-BUR1"
	var assisted := 0
	for seed in range(1, 61):
		for e in _draw_own_goals(seed, "og-assist-%d" % seed):
			if str(e["kind"]) != "goal" or not bool(e.get("own_goal", false)):
				continue
			var helper := str(e.get("assist_id", ""))
			if helper == "":
				continue
			assisted += 1
			assert_ne(helper, str(e["player_id"]), "the tagged defender assisted himself at seed %d" % seed)
			assert_eq(str(clubs.get(helper, "")), str(e["club_id"]),
				"the own-goal assist came from the wrong side at seed %d" % seed)
	assert_gt(assisted, 0, "no own goal carried an assist to check")


func test_the_same_seed_rebuilds_the_same_own_goal_mark() -> void:
	var a := _draw_own_goals(77, "og-replay")
	var b := _draw_own_goals(77, "og-replay")
	assert_eq(a.size(), b.size(), "one seed produced two reports")
	for i in range(a.size()):
		assert_eq(bool(a[i].get("own_goal", false)), bool(b[i].get("own_goal", false)),
			"an own-goal tag drifted between replays")
		assert_eq(str(a[i]["player_id"]), str(b[i]["player_id"]), "a player drifted between replays")


func test_own_goals_never_change_the_scoreline() -> void:
	var sides := _own_goal_sides()
	for seed in range(1, 41):
		var plain: Array = []
		plain.append_array(MatchEvents.side(seed + 11, "og-score", "ENG-MCI1", sides["home"], 4))
		plain.append_array(MatchEvents.side(seed + 23, "og-score", "ENG-BUR1", sides["away"], 3))
		var tagged := MatchEvents.promote_own_goals(plain.duplicate(true), seed, "og-score",
			"ENG-MCI1", "ENG-BUR1", sides["home"], sides["away"])
		var before := MatchEvents.reduce_score(Vector2i(4, 3), plain, "ENG-MCI1", "ENG-BUR1")
		var after := MatchEvents.reduce_score(Vector2i(4, 3), tagged, "ENG-MCI1", "ENG-BUR1")
		assert_eq(after, before, "seed %d moved the scoreline on an own-goal tag" % seed)


func test_extra_time_goals_are_stamped_after_90() -> void:
	var xi := _xi()
	for seed in range(1, 31):
		var events := MatchEvents.side(seed, "et1-MCI-BUR", "ENG-MCI1", xi, 4, 2)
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
			assert_between(minute, 1, 120, "an event minute left the match window")
		assert_eq(goals, 4, "the scoreline did not reach the report at seed %d" % seed)
		assert_eq(beyond, 2, "the extra-time goals were not stamped after 90 at seed %d" % seed)

func test_extra_time_goals_never_exceed_the_score() -> void:
	var xi := _xi()
	for seed in range(1, 21):
		var events := MatchEvents.side(seed, "et2-MCI-ARS", "ENG-MCI1", xi, 2, 9)
		var goals := 0
		for e in events:
			if str(e["kind"]) == "goal":
				goals += 1
		assert_eq(goals, 2, "a clamped extra-time count added goals at seed %d" % seed)

func _role_of(xi: Array, player_id: String) -> String:
	for p in xi:
		if str(p["id"]) == player_id:
			return str(p["role"])
	return ""

func test_a_single_row_rules_table_is_lifted_per_competition() -> void:

	PLDatabase.execute("DROP TABLE IF EXISTS league_rules;")
	PLDatabase.execute(
		"CREATE TABLE league_rules (id INTEGER PRIMARY KEY, win_points INTEGER NOT NULL, "
		+ "draw_points INTEGER NOT NULL, relegation_places INTEGER NOT NULL, "
		+ "ucl_places INTEGER NOT NULL, uel_places INTEGER NOT NULL, "
		+ "uecl_places INTEGER NOT NULL, matchdays INTEGER NOT NULL, "
		+ "season_start TEXT NOT NULL, season_end TEXT NOT NULL, weekend_bias REAL NOT NULL, "
		+ "midweek_matchdays INTEGER NOT NULL, advance_mode TEXT NOT NULL, "
		+ "calendar_mode TEXT NOT NULL);")
	PLDatabase.execute(
		"INSERT INTO league_rules (id, win_points, draw_points, relegation_places, "
		+ "ucl_places, uel_places, uecl_places, matchdays, season_start, season_end, "
		+ "weekend_bias, midweek_matchdays, advance_mode, calendar_mode) "
		+ "VALUES (1, 3, 1, 3, 4, 1, 1, 38, '2026-08-15', '2027-05-23', 0.9, 4, "
		+ "'every_day', 'real');")
	LeagueRules.migrate("LL")
	var columns := {}
	for row in PLDatabase.rows("PRAGMA table_info(league_rules);"):
		columns[str(row["name"])] = true
	assert_true(columns.has("competition_id"), "the migrated table has no competition column")
	assert_false(columns.has("id"), "the legacy id column survived the migration")
	var lifted := LeagueRules.read("LL")
	assert_eq(int(lifted["midweek_matchdays"]), 4, "the save's own rule row was not copied")
	assert_eq(str(lifted["calendar_mode"]), "real", "the saved calendar mode was not copied")
	assert_eq(PLDatabase.rows("SELECT * FROM league_rules;").size(), 1,
		"the migration invented a second competition")

func test_a_competition_keyed_table_gains_its_new_columns_on_migrate() -> void:
	PLDatabase.execute("DROP TABLE IF EXISTS league_rules;")
	PLDatabase.execute(
		"CREATE TABLE league_rules (competition_id TEXT NOT NULL, win_points INTEGER NOT NULL, "
		+ "draw_points INTEGER NOT NULL, relegation_places INTEGER NOT NULL, "
		+ "ucl_places INTEGER NOT NULL, uel_places INTEGER NOT NULL, "
		+ "uecl_places INTEGER NOT NULL, matchdays INTEGER NOT NULL, "
		+ "season_start TEXT NOT NULL, season_end TEXT NOT NULL, weekend_bias REAL NOT NULL, "
		+ "midweek_matchdays INTEGER NOT NULL, advance_mode TEXT NOT NULL, "
		+ "calendar_mode TEXT NOT NULL, period_rounds TEXT NOT NULL DEFAULT '', "
		+ "wins_before_gd INTEGER NOT NULL DEFAULT 0, playoff_format TEXT NOT NULL DEFAULT '', "
		+ "europe_playoff_places INTEGER NOT NULL DEFAULT 0, floor_places INTEGER NOT NULL DEFAULT 0, "
		+ "clubs INTEGER NOT NULL DEFAULT 20, promotion_places INTEGER NOT NULL DEFAULT 0, "
		+ "promotion_playoff_places INTEGER NOT NULL DEFAULT 0, "
		+ "relegation_playoff_places INTEGER NOT NULL DEFAULT 0, "
		+ "promotion_skip_gap INTEGER NOT NULL DEFAULT 0, playout_places INTEGER NOT NULL DEFAULT 0);")
	PLDatabase.execute(
		"INSERT INTO league_rules (competition_id, win_points, draw_points, relegation_places, "
		+ "ucl_places, uel_places, uecl_places, matchdays, season_start, season_end, "
		+ "weekend_bias, midweek_matchdays, advance_mode, calendar_mode) "
		+ "VALUES ('LL', 3, 1, 3, 4, 1, 1, 38, '2026-08-15', '2027-05-23', 0.9, 4, "
		+ "'every_day', 'real');")
	LeagueRules.migrate("LL")
	var columns := {}
	for row in PLDatabase.rows("PRAGMA table_info(league_rules);"):
		columns[str(row["name"])] = true
	assert_true(columns.has("groups"), "the migrated table has no groups column")
	assert_true(columns.has("permanence_places"), "the migrated table has no permanence column")
	var lifted := LeagueRules.read("LL")
	assert_eq(int(lifted["groups"]), 1, "the added groups column did not default to one group")
	assert_eq(int(lifted["permanence_places"]), 0,
		"the added permanence column did not default to zero")

func test_a_non_positive_groups_read_is_clamped_to_one() -> void:
	var clamped := LeagueRules.normalize({"groups": 0})
	assert_eq(int(clamped["groups"]), 1, "a zero groups read did not clamp to one")
	var negative := LeagueRules.normalize({"groups": -3})
	assert_eq(int(negative["groups"]), 1, "a negative groups read did not clamp to one")
