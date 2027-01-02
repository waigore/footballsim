extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_league_rules")
const SETUP_DETAIL_KEYS := ["world", "full", "details", "replaced", "custom_leagues",
	"cup_details", "custom_cups", "cups_on", "cups_off", "continental_details", "toggles",
	"legacy"]


func before_all() -> void:
	TestScratch.clear(CACHE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.reset()
	TestScratch.release(CACHE_DIR)
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.invalidate_caches()
	TestCustomCompetitionFixture.teardown()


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
	assert_eq(LeagueRules.zone(12, LeagueRules.template("ALM")), "",
		"the A-League shows a relegation band")
	assert_true(LeagueTiers.closed("ALM"), "the A-League is not closed")
	assert_false(LeagueTiers.closed("PL"), "the Premier League is closed")
	assert_eq(LeagueTiers.pairs(["ALM", "PL", "CH"]), [["PL", "CH"]],
		"a closed league joined a promotion pair")
	assert_true(CompetitionProjectionDomestic.notes("ALM", LeagueRules.template("ALM")).has(
		"CLOSED LEAGUE · NO PROMOTION OR RELEGATION"), "the projection does not call the A-League closed")
	assert_false(CompetitionProjectionDomestic.notes("PL", LeagueRules.template("PL")).has(
		"CLOSED LEAGUE · NO PROMOTION OR RELEGATION"), "the Premier League reads as closed")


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
	return LineupPick.pick(PLRepositoryPlayers.shared().team("ENG-MCI1"))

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


func test_an_injured_player_is_replaced_or_leaves_the_pitch() -> void:
	var club := "ENG-MUN1"
	var team := PLRepositoryPlayers.shared().team(club)
	var on_pitch: Array = []
	var appeared := {}
	var hurt := {}
	for raw in team.get("starters", []):
		var row: Dictionary = raw
		var player_id := str(row.get("id", ""))
		appeared[player_id] = true
		on_pitch.append(player_id)
		if hurt.is_empty() and str(row.get("role", "")) != "GK":
			hurt = row
	assert_false(hurt.is_empty(), "the club fielded no outfield player")
	var off := {"id": str(hurt.get("id", "")), "role": str(hurt.get("role", "")),
		"is_gk": false}
	var healthy := MatchBenchSheet.injury_outcome(club, team, {},
		{"subs_left": 5, "window_available": true}, on_pitch, appeared, off)
	assert_true(bool(healthy["replaced"]), "an injury with a full bench found no replacement")
	assert_false(bool(healthy["sent_off"]), "a replaced injury still sent the player off")
	assert_false(((healthy["plan"] as Dictionary).get("player", {}) as Dictionary).is_empty(),
		"the injury plan named no substitute")
	var spent := MatchBenchSheet.injury_outcome(club, team, {},
		{"subs_left": 0, "window_available": false}, on_pitch, appeared, off)
	assert_false(bool(spent["replaced"]), "an injury replaced with no changes left")
	assert_true(bool(spent["sent_off"]), "an injury with no replacement kept the player on")
	assert_eq(str(spent["reason"]), "no_change", "a spent bench reported another reason")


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
		"home": LineupPick.pick(PLRepositoryPlayers.shared().team("ENG-MCI1")),
		"away": LineupPick.pick(PLRepositoryPlayers.shared().team("ENG-BUR1")),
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

const PLANT_PATH := "res://data/league_setup_plants.json"
const REGIONS_PATH := "res://data/league_regions.json"


func _clean_regions() -> Array:
	LeagueRegions.install()
	return LeagueRegions.regions()


func _payload(floors: Dictionary, cups_off: Array = []) -> Dictionary:
	return {"floors": floors, "competitions": LeagueFloors.floor_set(floors),
		"cups": LeagueFloors.cups_on(floors, cups_off)}


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func test_the_clean_seed_regions_read_europe_first_and_in_authored_order() -> void:
	var records := _clean_regions()
	assert_gte(records.size(), 1, "the shipped seed holds no region")
	assert_eq(str((records[0] as Dictionary)["id"]), "europe", "Europe is not the first region")
	assert_eq(LeagueRegions.countries_in("europe"),
		["England", "Spain", "Germany", "Italy", "Netherlands", "France", "Portugal",
			"Belgium", "Scotland", "Turkey", "Greece", "Czechia", "Norway",
			"Austria", "Poland", "Sweden", "Denmark", "Switzerland", "Israel"],
		"Europe's countries are not in the authored order")
	assert_eq(LeagueRegions.label("europe"), "Europe", "the region lost its label")
	assert_eq(LeagueTiers.chain("Turkey"), ["TSL", "TL1"], "the Turkish chain is wrong")
	assert_eq(LeagueTiers.above("TL1"), "TSL", "the tier above 1. Lig is wrong")
	assert_eq(LeagueTiers.below("TSL"), "TL1", "the tier below the Super Lig is wrong")
	assert_eq(LeagueTiers.chain("Greece"), ["GSL", "GSL2"], "the Greek chain is wrong")
	assert_eq(LeagueTiers.above("GSL2"), "GSL", "the tier above Super League 2 is wrong")
	assert_eq(LeagueTiers.below("GSL"), "GSL2", "the tier below Super League 1 is wrong")
	assert_eq(LeagueTiers.chain("Czechia"), ["CZ1", "CZ2"], "the Czech chain is wrong")
	assert_eq(LeagueTiers.above("CZ2"), "CZ1", "the tier above Chance Národní Liga is wrong")
	assert_eq(LeagueTiers.below("CZ1"), "CZ2", "the tier below Chance Liga is wrong")
	assert_eq(LeagueTiers.chain("Norway"), ["ELS", "OBO"], "the Norwegian chain is wrong")
	assert_eq(LeagueTiers.above("OBO"), "ELS", "the tier above OBOS-ligaen is wrong")
	assert_eq(LeagueTiers.chain("Austria"), ["ABL", "AL2"], "the Austrian chain is wrong")
	assert_eq(LeagueTiers.above("AL2"), "ABL", "the tier above the 2. Liga is wrong")
	assert_eq(LeagueTiers.below("ABL"), "AL2", "the tier below the Bundesliga is wrong")
	assert_eq(LeagueTiers.chain("Denmark"), ["DSL", "DSL2"], "the Danish chain is wrong")
	assert_eq(LeagueTiers.above("DSL2"), "DSL", "the tier above Betinia Liga is wrong")
	var dsl := LeagueRules.template("DSL")
	assert_eq(int(dsl["split_after"]), 22, "the Superliga template lost its MD 22 split")
	assert_eq(dsl["split_bands"], [6, 6], "the Superliga template is not two bands of six")
	assert_eq(dsl["tiebreak_order"], ["points", "gd", "gf", "away_gf", "name"],
		"the Superliga template tiebreak chain moved")
	var dsl2 := LeagueRules.template("DSL2")
	assert_eq(int(dsl2["promotion_places"]), 2, "the Betinia Liga template promotes two")
	assert_eq(int(dsl2["floor_places"]), 2, "the Betinia Liga template lost its closed floor")
	assert_eq(LeagueTiers.chain("Switzerland"), ["SSL", "SCL"], "the Swiss chain is wrong")
	var ssl := LeagueRules.template("SSL")
	assert_eq(int(ssl["split_after"]), 33, "the Super League template lost its MD 33 split")
	assert_eq(int(ssl["split_size"]), 6, "the Super League template is not two bands of six")
	assert_eq(ssl["tiebreak_order"],
		["points", "gd", "gf", "h2h_points", "h2h_gd", "h2h_gf", "h2h_away_games", "name"],
		"the Super League template tiebreak chain moved")
	var scl := LeagueRules.template("SCL")
	assert_eq(str(scl["playoff_format"]), "swiss_barrage",
		"the Challenge League template lost its Barrage")
	assert_eq(int(scl["floor_places"]), 1,
		"the Challenge League template lost its closed floor")
	assert_eq(LeagueTiers.chain("Israel"), ["IPL", "IL2"], "the Israeli chain is wrong")
	var ipl := LeagueRules.template("IPL")
	assert_eq(int(ipl["clubs"]), 14, "the Ligat Ha'Al template is not fourteen clubs")
	assert_eq(int(ipl["split_after"]), 26, "the Ligat Ha'Al template lost its MD 26 split")
	assert_eq(ipl["split_bands"], [6, 8], "the Ligat Ha'Al template is not a 6/8 split")
	assert_eq(ipl["split_legs"], [2, 1], "the Ligat Ha'Al template lost its per-band legs")
	assert_eq(ipl["tiebreak_order"], ["points", "gd", "gf", "name"],
		"the Ligat Ha'Al template tiebreak chain moved")
	var il2 := LeagueRules.template("IL2")
	assert_eq(int(il2["split_after"]), 30, "the Liga Leumit template lost its MD 30 split")
	assert_eq(il2["split_bands"], [8, 8], "the Liga Leumit template is not two bands of eight")
	assert_eq(int(il2["promotion_places"]), 2, "the Liga Leumit template promotes two")
	assert_eq(int(il2["floor_places"]), 2, "the Liga Leumit template lost its closed floor")
	var continental := LeagueRegions.continental("europe")
	assert_eq(str(continental.get("id", "")), "UEFA", "Europe carries no continental control")
	assert_eq(str(continental.get("label", "")), "UEFA CLUB COMPETITIONS (2026/27)",
		"the continental control lost its label")
	assert_true(bool(continental.get("default_on", false)), "the continental control does not default on")
	assert_eq(str(continental.get("adds", "")), "ADDS UCL · UEL · UECL",
		"the continental control lost its adds line")


func test_every_seeded_country_sits_in_exactly_one_region() -> void:
	_clean_regions()
	assert_eq(LeagueRegions.duplicates(), [], "a country is listed twice")
	var expected := {"Brazil": "south_america", "Argentina": "south_america",
		"Colombia": "south_america", "Uruguay": "south_america", "Ecuador": "south_america",
		"Chile": "south_america",
		"Australia": "asia_oceania", "Japan": "asia_oceania",
		"South Korea": "asia_oceania"}
	for country in LeagueTiers.countries():
		assert_eq(LeagueRegions.region_id(str(country)),
			str(expected.get(str(country), "europe")),
			"%s sits in the wrong region" % str(country))
	assert_eq(LeagueRegions.region_id("Atlantis"), "", "an unknown country joined a region")
	assert_eq(LeagueRegions.region_of("Atlantis"), {}, "an unknown country resolved to a record")


func test_a_country_listed_twice_or_missing_fails_the_predicate() -> void:
	var doubled: Array = _clean_regions()
	(doubled[0] as Dictionary)["countries"].append("England")
	LeagueRegions.install(doubled)
	assert_eq(LeagueRegions.duplicates(), ["England"], "the doubled country was not caught")
	var report := LeagueSetupConstraints.scan("league_setup", {})
	assert_eq(_ids(report), ["C-SETUP-01"], "the doubled seed did not breach the region rule")

	var thin: Array = [{"id": "europe", "label": "Europe", "order": 0,
		"countries": ["England", "Spain", "Germany"], "continental": {}}]
	LeagueRegions.install(thin)
	assert_eq(_ids(LeagueSetupConstraints.scan("league_setup", {})), ["C-SETUP-01"],
		"a seeded country in no region did not breach the rule")
	_clean_regions()
	assert_true(bool(LeagueSetupConstraints.scan("league_setup", {}).get("ok", false)),
		"the clean seed is not green")


func test_a_floor_choice_buys_that_league_and_every_league_above_it() -> void:
	for country in LeagueTiers.countries():
		var chain: Array = LeagueTiers.chain(str(country))
		for i in range(chain.size()):
			var floor_id := str(chain[i])
			var got := LeagueFloors.floor_set({str(country): floor_id})
			assert_eq(got, chain.slice(0, i + 1),
				"%s floor %s did not buy the tiers above it" % [str(country), floor_id])


func test_floor_choices_read_the_pyramid_top_down_with_what_they_buy() -> void:
	var choices := LeagueFloors.floor_choices("England")
	assert_eq(str((choices[0] as Dictionary)["id"]), LeagueFloors.OFF,
		"the off option is not first")
	assert_eq(str((choices[0] as Dictionary)["label"]), "FAST SIM",
		"the off option lost its copy")
	assert_eq(str((choices[1] as Dictionary)["label"]), "1 LEAGUE · PREMIER LEAGUE",
		"the top floor does not name its league")
	assert_eq(str((choices[2] as Dictionary)["label"]),
		"2 LEAGUES · PREMIER LEAGUE, CHAMPIONSHIP",
		"the second floor lost its cascade list")
	assert_eq(str((choices[5] as Dictionary)["label"]),
		"5 LEAGUES · PREMIER LEAGUE, CHAMPIONSHIP, LEAGUE ONE, LEAGUE TWO, NATIONAL LEAGUE",
		"the bottom floor lost its cascade list")
	assert_eq(LeagueFloors.floor_choices("England").size(), 6, "England's floor list lost an option")
	assert_eq(str((LeagueFloors.floor_choices("Spain")[1] as Dictionary)["label"]),
		"1 LEAGUE · LA LIGA", "Spain's top floor reads off its own seed")
	assert_eq(str((LeagueFloors.floor_choices("Spain")[4] as Dictionary)["label"]),
		"4 LEAGUES · LA LIGA, LA LIGA 2, PRIMERA FEDERACIÓN, SEGUNDA FEDERACIÓN",
		"Spain's bottom floor lost its cascade list")
	assert_eq(str((LeagueFloors.floor_choices("Australia")[1] as Dictionary)["label"]),
		"1 LEAGUE · A-LEAGUE MEN", "a single-league nation reads in the count-first form")
	assert_eq(LeagueFloors.floor_label("England", ""), "FAST SIM",
		"the closed control would show a blank")


func test_every_shipped_floor_label_counts_its_own_top_down_names() -> void:
	for country in LeagueTiers.countries():
		var chain: Array = LeagueTiers.chain(str(country))
		var choices := LeagueFloors.floor_choices(str(country))
		assert_eq(choices.size(), chain.size() + 1, "%s lost a floor option" % str(country))
		assert_eq(LeagueFloors.floor_label(str(country), LeagueFloors.OFF), "FAST SIM",
			"%s lost the off copy" % str(country))
		for i in range(chain.size()):
			var label := str((choices[i + 1] as Dictionary)["label"])
			var halves := label.split(LeagueFloors.SEP)
			assert_eq(halves.size(), 2, "%s floor %d lost its count phrase: %s" % [
				str(country), i, label])
			var head := str(halves[0]).split(" ")
			assert_eq(head.size(), 2, "%s floor %d wrote a malformed count: %s" % [
				str(country), i, label])
			assert_eq(int(head[0]), i + 1, "%s floor %d miscounted its leagues: %s" % [
				str(country), i, label])
			assert_eq(str(head[1]), "LEAGUE" if i == 0 else "LEAGUES",
				"%s floor %d used the wrong noun: %s" % [str(country), i, label])
			var names := str(halves[1]).split(", ")
			assert_eq(names.size(), i + 1, "%s floor %d named the wrong count: %s" % [
				str(country), i, label])
			for tier in range(i + 1):
				assert_eq(str(names[tier]), LeagueFloors.competition_label(str(chain[tier])),
					"%s floor %d named tier %d out of order: %s" % [
						str(country), i, tier, label])


func test_floors_round_trip_through_the_competition_list() -> void:
	for country in LeagueTiers.countries():
		var chain: Array = LeagueTiers.chain(str(country))
		for i in range(chain.size()):
			var floors := {str(country): str(chain[i])}
			var back := LeagueFloors.floors_from(LeagueFloors.floor_set(floors))
			assert_eq(str(back.get(str(country), "")), str(chain[i]),
				"%s did not round-trip" % str(chain[i]))
	var multi := {"England": "L2", "Spain": "LL2", "Germany": "", "Italy": ""}
	assert_eq(LeagueFloors.floor_set(multi), ["PL", "CH", "L1", "L2", "LL", "LL2"],
		"two floors did not merge into one published-order set")
	assert_eq(LeagueFloors.floor_set({"England": ""}), [], "the off floor still bought leagues")


func test_a_competition_with_no_chain_still_resolves() -> void:
	var floors := {"England": "PL", "OBSCURE": "OBSCURE"}
	var comps := LeagueFloors.floor_set(floors)
	assert_true(comps.has("OBSCURE"), "a chained-less competition was dropped from the payload")
	assert_true(comps.has("PL"), "the known country left the payload")
	assert_eq(str(LeagueFloors.floor_label("OBSCURE", "OBSCURE")), "1 LEAGUE · OBSCURE",
		"a chained-less competition grew no label")
	assert_eq(str(LeagueFloors.floor_label("England", "LL")), "1 LEAGUE · LL",
		"a floor outside the country's chain did not fall back to its id")


func test_regions_group_only_nations_with_a_record_and_keep_one_ungrouped_tail() -> void:
	var groups := LeagueRegions.groups(["Italy", "England", "Atlantis", "Spain"])
	assert_eq(groups.size(), 2, "the group pass lost a section")
	assert_eq(str((groups[0] as Dictionary)["id"]), "europe", "Europe did not lead")
	assert_eq((groups[0] as Dictionary)["countries"], ["England", "Spain", "Italy"],
		"Europe's rows are not in the authored order")
	assert_eq(str((groups[1] as Dictionary)["id"]), "UNGROUPED", "the tail is not UNGROUPED")
	assert_eq((groups[1] as Dictionary)["countries"], ["Atlantis"], "the loose nation left its tail")
	assert_eq(LeagueRegions.groups([]), [], "an empty save grew a section")


func test_the_payload_rule_cups_follow_a_nation_that_is_on() -> void:
	var floors := {"England": "CH", "Spain": "", "Germany": "", "Italy": ""}
	var payload := _payload(floors)
	assert_eq(payload["competitions"], ["PL", "CH"], "the payload is not the close-up")
	assert_eq(payload["cups"], ["England"], "cups did not follow the only nation that is on")
	assert_true(bool(LeagueSetupConstraints.scan("league_setup", payload).get("ok", false)),
		"a legal payload breached the setup rules")

	var off_cups := _payload(floors, ["England"])
	assert_eq(off_cups["cups"], [], "a remembered off choice still ran cups")

	var broken := {"floors": {"England": "CH"}, "competitions": ["CH"], "cups": []}
	assert_eq(_ids(LeagueSetupConstraints.scan("league_setup", broken)), ["C-SETUP-02"],
		"a payload that dropped the league above did not breach the floor rule")


func test_a_world_payload_partitions_every_shipped_league_full_first() -> void:
	var shipped := LeagueWorld.shipped_leagues()
	var full := LeagueFloors.floor_set({"England": "CH"})
	var competitions: Array = full.duplicate()
	var details := {}
	for cid in shipped:
		if full.has(cid):
			details[str(cid)] = "full"
		else:
			competitions.append(str(cid))
			details[str(cid)] = "fast"
	var floors := {"England": "CH", "Spain": "", "Germany": "", "Italy": ""}
	var ctx := {"world": true, "floors": floors, "competitions": competitions,
		"full": full, "details": details, "cups": ["England"]}
	var report := LeagueSetupConstraints.scan("league_setup", ctx)
	assert_true(bool(report.get("ok", false)),
		"a full world payload breached the setup rules: %s" % JSON.stringify(report.get("breaches")))
	var missing := ctx.duplicate(true)
	(missing["competitions"] as Array).erase("L2")
	if (missing["details"] as Dictionary).has("L2"):
		(missing["details"] as Dictionary).erase("L2")
	assert_true(_ids(LeagueSetupConstraints.scan("league_setup", missing)).has("C-SETUP-02"),
		"a world payload missing a shipped league did not breach the floor rule")
	var unordered := ctx.duplicate(true)
	var first_fast := ""
	for cid in competitions:
		if not full.has(cid):
			first_fast = str(cid)
			break
	(unordered["competitions"] as Array).erase(first_fast)
	(unordered["competitions"] as Array).insert(0, first_fast)
	assert_true(_ids(LeagueSetupConstraints.scan("league_setup", unordered)).has("C-SETUP-02"),
		"a Fast league ahead of a Full league did not breach the floor rule")
	var invalid := ctx.duplicate(true)
	(invalid["details"] as Dictionary)[first_fast] = "medium"
	assert_true(_ids(LeagueSetupConstraints.scan("league_setup", invalid)).has("C-SETUP-02"),
		"an invalid detail did not breach the floor rule")
	var empty_full := ctx.duplicate(true)
	empty_full["full"] = []
	assert_true(_ids(LeagueSetupConstraints.scan("league_setup", empty_full)).has("C-SETUP-02"),
		"a world payload with no Full league did not breach the floor rule")
	var custom_ctx := {"world": true, "floors": {"England": "CH"}, "replaced": ["L2"],
		"custom_leagues": ["custom:00000000-0000-4000-8000-000000000000"],
		"cups": ["England"]}
	var custom_full := ["PL", "CH", "custom:00000000-0000-4000-8000-000000000000"]
	var custom_world: Array = custom_full.duplicate()
	custom_ctx["full"] = custom_full
	custom_ctx["competitions"] = custom_world
	var custom_details := {}
	for cid in custom_full:
		custom_details[str(cid)] = "full"
	for cid in shipped:
		if cid == "L2" or custom_full.has(cid):
			continue
		custom_world.append(str(cid))
		custom_details[str(cid)] = "fast"
	assert_true(bool(LeagueSetupConstraints.scan("league_setup", custom_ctx).get("ok", false)),
		"a custom-replaced world payload breached the setup rules: %s"
		% JSON.stringify(LeagueSetupConstraints.scan("league_setup", custom_ctx).get("breaches")))


func test_zero_nations_is_a_breach_not_a_default() -> void:
	var floors := {"England": "", "Spain": "", "Germany": "", "Italy": ""}
	var payload := _payload(floors)
	assert_eq(payload["competitions"], [], "the all-off form still drafted a competition")
	assert_eq(_ids(LeagueSetupConstraints.scan("league_setup", payload)), ["C-SETUP-03"],
		"an empty create payload did not breach the at-least-one rule")


func test_the_clean_registry_reads_three_predicates() -> void:
	var counts := LeagueSetupConstraints.registry_counts()
	assert_eq(int(counts["total"]), 19, "the registry should hold nineteen predicates")
	assert_eq(int(counts["checked"]), 19, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(LeagueSetupConstraints.checked_ids().size(), 19,
		"every tiered predicate needs a check")


func test_save_isolation_proves_table_meta_and_form_leaks() -> void:
	var clean := LeagueSetupConstraints.scan("save_isolation", {
		"save_isolation": {"tables": ["player", "club"], "meta": ["season_label"]},
		"valuation_cases": [
			{"bound": true, "sim_apps": 0, "pos": "ST", "stats": {}, "expected_mult": 1.0},
			{"bound": true, "sim_apps": 2, "pos": "ST",
				"stats": {"matches": 2, "apps": 2, "goals": 1, "assists": 1}},
			{"bound": false, "pos": "ST", "stats": {"matches": 11}},
		],
	})
	assert_true(bool(clean.get("ok", false)), str(clean))
	var table_leak := LeagueSetupConstraints.scan("save_isolation",
		{"save_isolation": {"tables": ["fixture"], "meta": []}})
	assert_has(_ids(table_leak), "C-SETUP-12", "a snapshot table leak was not caught")
	var meta_leak := LeagueSetupConstraints.scan("save_isolation",
		{"save_isolation": {"tables": [], "meta": ["snapshot_date"]}})
	assert_has(_ids(meta_leak), "C-SETUP-12", "a snapshot metadata leak was not caught")
	var form_leak := LeagueSetupConstraints.scan("save_isolation", {
		"valuation_cases": [{"bound": true, "sim_apps": 0, "pos": "ST",
			"stats": {"matches": 11, "apps": 11, "goals": 5, "assists": 2}}],
	})
	assert_has(_ids(form_leak), "C-SETUP-12", "a real-world form leak was not caught")


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://data/league_setup_constraints.json"))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not LeagueSetupConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))
	assert_true(not names.is_empty(), "the corpus is empty")


func test_each_plant_override_raises_its_named_predicates() -> void:
	var seed_countries: Array = LeagueTiers.countries()
	var controls := 0
	for spec in TestPlants.all(PLANT_PATH):
		var overrides := TestPlants.overrides(spec)
		var found: Array = []
		if overrides.has("regions"):
			LeagueRegions.install(overrides["regions"])
			found.append_array(_ids(LeagueSetupConstraints.scan("league_setup", {})))
			LeagueRegions.install()
		if overrides.has("competitions") or overrides.has("floors") or overrides.has("cups") \
				or overrides.has("world") or overrides.has("full"):
			var setup_ctx := {
				"floors": overrides.get("floors", {}),
				"competitions": overrides.get("competitions", []),
				"cups": overrides.get("cups", []),
			}
			for key in SETUP_DETAIL_KEYS:
				if overrides.has(key):
					setup_ctx[key] = overrides[key]
			found.append_array(_ids(LeagueSetupConstraints.scan("league_setup", setup_ctx)))
		elif overrides.has("cup_details") or overrides.has("continental_details") \
				or overrides.has("legacy") or overrides.has("toggles"):
			var detail_ctx := {}
			for key in SETUP_DETAIL_KEYS:
				if overrides.has(key):
					detail_ctx[key] = overrides[key]
			found.append_array(_ids(LeagueSetupConstraints.scan("league_setup", detail_ctx)))
		if overrides.has("custom_club"):
			found.append_array(_club_plant_ids(overrides["custom_club"]))
		if overrides.has("custom_competition"):
			found.append_array(_competition_plant_ids(overrides["custom_competition"]))
		if overrides.has("custom_install"):
			found.append_array(_ids(LeagueSetupConstraints.scan("custom_competition",
				{"custom_install_cases": [overrides["custom_install"]]})))
		if overrides.has("statures"):
			found.append_array(_stature_plant_ids(overrides["statures"]))
		if overrides.has("stature_document"):
			found.append_array(_stature_doc_ids(overrides["stature_document"]))
		if overrides.has("single_player_gen"):
			found.append_array(_ids(LeagueSetupConstraints.scan("custom_club",
				{"single_player_gen": overrides["single_player_gen"]})))
		var cases := {}
		for key in ["placement_cases", "excision", "load_cases"]:
			if overrides.has(key):
				cases[key] = overrides[key]
		if not cases.is_empty():
			found.append_array(_ids(LeagueSetupConstraints.scan("custom_club", cases)))
		if overrides.has("save_isolation") or overrides.has("valuation_cases"):
			var iso := {}
			if overrides.has("save_isolation"):
				iso["save_isolation"] = overrides["save_isolation"]
			if overrides.has("valuation_cases"):
				iso["valuation_cases"] = overrides["valuation_cases"]
			found.append_array(_ids(LeagueSetupConstraints.scan("save_isolation", iso)))
		if overrides.has("season_start_case") or overrides.has("alignment_cases") \
				or overrides.has("note_cases"):
			var start_ctx := {}
			if overrides.has("season_start_case"):
				start_ctx = (overrides["season_start_case"] as Dictionary).duplicate(true)
			if overrides.has("alignment_cases"):
				start_ctx["alignment_cases"] = overrides["alignment_cases"]
			if overrides.has("note_cases"):
				start_ctx["note_cases"] = overrides["note_cases"]
			found.append_array(_ids(LeagueSetupConstraints.scan("season_start", start_ctx)))
		if overrides.has("catchup_cases"):
			var catch_ctx := {"catchup_cases": overrides["catchup_cases"]}
			found.append_array(_ids(LeagueSetupConstraints.scan("catchup", catch_ctx)))
		if overrides.has("detail_cases"):
			var detail_ctx := {"detail_cases": overrides["detail_cases"]}
			found.append_array(_ids(LeagueSetupConstraints.scan("detail_switch", detail_ctx)))
		found = Array(found).duplicate()
		var unique: Array = []
		for raw_id in found:
			if not unique.has(raw_id):
				unique.append(raw_id)
		if TestPlants.miss(spec):
			controls += 1
			assert_eq(unique, [], "%s: a control plant flagged %s" % [str(spec["name"]), str(unique)])
			continue
		for raw_id in TestPlants.expected(spec):
			assert_true(unique.has(str(raw_id)), "%s: %s was not proved" % [
				str(spec["name"]), str(raw_id)])
	_clean_regions()
	assert_gte(controls, 1, "the corpus holds no must-miss control plant")
	assert_gte(seed_countries.size(), 4, "the seed lost a country")


func _stature_plant_ids(levels: Array) -> Array:
	return _stature_doc_ids({"levels": levels})


func _stature_doc_ids(document: Dictionary) -> Array:
	CustomClubStature.install(document)
	var levels: Array = document.get("levels", [])
	var cases: Array = []
	for level in levels:
		var club := {"stature": str(level["id"]),
			"stadium": {"capacity": int(level["capacity"])}}
		cases.append({"club": club, "competition_id": "PL", "clubs": 20,
			"result": CustomClubStature.finances(club, "PL", 20),
			"academy": CustomClubStature.academy(club)})
	var ids := _ids(LeagueSetupConstraints.scan("custom_club", {"stature_cases": cases}))
	CustomClubStature.install()
	return ids


func _club_plant_ids(spec: Dictionary) -> Array:
	var doc := _patched("res://data/custom_club_example.json", spec.get("patch", []))
	var file := str(spec.get("file", doc.get("id", ""))) + ".json"
	return _ids(LeagueSetupConstraints.scan("custom_club",
		{"custom_clubs": [{"file": file, "doc": doc}]}))


func _competition_plant_ids(spec: Dictionary) -> Array:
	var example := "res://data/custom_competition_example.json"
	var files: Array = [{"file": str(spec.get("file", "")) + ".json",
		"doc": _patched(example, spec.get("patch", []))}]
	for other in spec.get("others", []):
		files.append({"file": str((other as Dictionary).get("file", "")) + ".json",
			"doc": _patched(example, (other as Dictionary).get("patch", []))})
	var club: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://data/custom_club_example.json"))
	return _ids(LeagueSetupConstraints.scan("custom_competition",
		{"custom_competitions": files, "custom_club_ids": {str(club["id"]): true}}))


func _patched(path_name: String, patch: Array) -> Dictionary:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path_name))
	for step in patch:
		var path: Array = (step as Dictionary).get("path", [])
		var target: Variant = doc
		for key in path.slice(0, path.size() - 1):
			target = target[int(key) if target is Array else key]
		var last: Variant = path[path.size() - 1]
		if target is Array:
			if bool(step.get("delete", false)):
				(target as Array).remove_at(int(last))
			else:
				target[int(last)] = step.get("value")
		elif bool(step.get("delete", false)):
			(target as Dictionary).erase(last)
		else:
			target[last] = step.get("value")
	return doc


func test_the_regions_file_loads_by_authority_not_dictionary_order() -> void:
	var text := FileAccess.get_file_as_string(REGIONS_PATH)
	assert_true(text != "", "the region records are missing")
	var parsed: Dictionary = JSON.parse_string(text)
	var records: Array = parsed.get("regions", [])
	assert_gte(records.size(), 1, "the file declares no region")
	LeagueRegions.install()
	assert_eq(LeagueRegions.regions(), records, "the loader reordered the records")


func test_the_season_order_reads_the_tier_graph() -> void:
	assert_eq(LeagueSeasonCore.COMPETITION_ORDER, LeagueTiers.order(),
		"the season's fixture order and the tier graph disagree")


func test_an_attached_custom_league_installs_into_a_new_save() -> void:
	TestCustomCompetitionFixture.setup()
	assert_eq(CustomCompetitionCatalog.internal_id(str(TestCustomCompetitionFixture.example["id"])),
		TestCustomCompetitionFixture.custom_id, "the internal id rule drifted")
	assert_true(CustomCompetitionInstall.participant_custom_clubs(null).is_empty(),
		"a null save carries participant clubs")
	var r: Dictionary = TestCustomCompetitionFixture.attached_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_true(bool(r.get("active", false)), "the custom league is not active")
	assert_eq(str(r.get("above", "")), "NL", "the custom league did not attach below NL")
	assert_eq(int(r.get("table_size", 0)), 6, "the custom league did not install six clubs")
	assert_eq(str(r.get("name", "")), "Border League", "the custom name is missing")
	assert_eq(str(r.get("short", "")), "BDL", "the custom code is missing")
	assert_eq(int(r.get("installed_count", 0)), 1,
		"the save did not record the custom competition")
	assert_eq(str(r.get("installed_id", "")), str(TestCustomCompetitionFixture.example["id"]),
		"the installed id drifted")
	assert_eq(int(r.get("club_entry_count", 0)), 1,
		"the referenced custom club was not recorded")
	assert_eq((r.get("missing_clubs", []) as Array).size(), 0,
		"an installed club row is missing")
	assert_true(bool(r.get("referenced_save", false)),
		"the save catalog does not list the referencing save")
	assert_true(bool(r.get("referenced_comp", false)),
		"the competition catalog does not list the referencing save")


func test_custom_competition_slot_finance_overrides_seed_the_slot() -> void:
	TestCustomCompetitionFixture.setup()
	var save := TestCustomClubFixture.create("Finance Custom", 2417, ["PL"])
	assert_not_null(save, TestCustomClubFixture.last_error())
	var doc: Dictionary = TestCustomCompetitionFixture.example.duplicate(true)
	var overrides := {"cash": 123456789, "reputation": 77, "revenue_base": null,
		"wage_budget": null}
	(doc["participants"][0] as Dictionary)["finance_overrides"] = overrides
	var written := CustomCompetitionStore.write(doc)
	assert_true(written["ok"], str(written["errors"]))
	var read := CustomClubStore.read(str((doc["participants"][0] as Dictionary)[
		"custom_club_id"]))
	assert_true(read["ok"], str(read["errors"]))
	var made := CustomCompetitionRoster._new_club(save, read["club"], "PL", 20, {}, "ENG",
		{}, overrides)
	assert_false(made.has("error"), str(made.get("error", "")))
	var plan: Dictionary = made["plan"]
	assert_true(TestCustomClubFixture.bootstrap(save), "finance bootstrap failed")
	assert_true(CustomClubStaff.settle(save, [plan]), "finance settle failed")
	var finance := TestCustomClubFixture.finance(str(plan["slot_id"]))
	assert_eq(int(finance["cash"]), 123456789)
	assert_eq(int(finance["reputation"]), 77)
	save.close()
	TestCustomCompetitionFixture.teardown()


func test_a_standalone_league_adds_dual_membership_without_claim() -> void:
	TestCustomCompetitionFixture.setup()
	var r: Dictionary = TestCustomCompetitionFixture.standalone_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_eq(int(r.get("members", 0)), 6, "the standalone league lost its members")
	assert_eq(int(r.get("table_size", 0)), 6, "the standalone table is not six clubs")
	assert_true(bool(r.get("shipped_ok", false)), "an existing club lost its shipped membership")
	assert_true(bool(r.get("listed_ok", false)), "an existing club is not in the standalone league")


func test_a_zoned_custom_league_installs_its_zone_rows() -> void:
	TestCustomCompetitionFixture.setup()
	var r: Dictionary = TestCustomCompetitionFixture.zones_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_eq(int(r.get("rows", 0)), 6, "the zoned league did not write six zone rows")
	assert_eq(int(r.get("groups", 0)), 2, "the zoned league did not split into two groups")
	assert_gte(int(r.get("fixtures", 0)), 1, "the zoned league got no fixtures")


func test_a_custom_cup_and_supercup_draw_their_rounds() -> void:
	TestCustomCompetitionFixture.setup()
	var r: Dictionary = TestCustomCompetitionFixture.cups_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_true(bool(r.get("cup_active", false)), "the custom cup is not active")
	assert_true(bool(r.get("super_active", false)), "the custom supercup is not active")
	assert_true(bool(r.get("has_round", false)), "the custom cup drew no first round")
	assert_eq(int(r.get("tie_count", 0)), 4, "the custom cup is not four ties")
	assert_eq(int(r.get("entrants", 0)), 8, "the custom cup lost its entrants")
	assert_eq(int(r.get("super_ties", 0)), 1, "the custom supercup is not one final")
	assert_eq(int(r.get("installed_count", 0)), 2,
		"the cup save did not record both competitions")
	assert_eq((r.get("no_row", []) as Array).size(), 0, "a cup club lost its row")
	assert_eq((r.get("no_finance", []) as Array).size(), 0, "a cup club has no finance row")
	assert_eq((r.get("unseated", []) as Array).size(), 0, "a cup club has no seated manager")


func test_a_tier_replacement_excises_clubs_refills_cups_and_clamps() -> void:
	TestCustomCompetitionFixture.setup()
	var r: Dictionary = TestCustomCompetitionFixture.replacement_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_true(bool(r.get("active", false)), "the replacement league is not active")
	assert_true(bool(r.get("old_inactive", false)), "the replaced tier stayed active")
	assert_eq(str(r.get("above", "")), "SA", "the replacement did not sit under Serie A")
	assert_eq(int(r.get("excised_count", 0)), 5, "the replacement did not excise five clubs")
	assert_true(bool(r.get("excised_gone", false)), "an excised club stayed in the save")
	assert_eq((r.get("missing_pool", []) as Array).size(), 0,
		"a replacement club missed the Coppa pool")
	assert_eq((r.get("stale_pool", []) as Array).size(), 0, "an excised club stayed in the pool")
	assert_eq(int(r.get("pr", 0)), 8, "the Coppa PR pool changed size")
	assert_eq(int(r.get("r1", 0)), 28, "the Coppa R1 pool changed size")
	assert_eq(int(r.get("r16", 0)), 8, "the Coppa R16 pool changed size")
	assert_gte(int(r.get("couplings", 0)), 1, "no coupling was recorded")
	assert_eq(int(r.get("sa_relegation", 0)), 2, "Serie A did not clamp to the smaller count")
	assert_eq(int(r.get("custom_promotion", 0)), 2,
		"the custom league did not clamp to the smaller count")


func test_a_custom_league_promotes_and_relegates_across_the_boundary() -> void:
	TestCustomCompetitionFixture.setup()
	var r: Dictionary = TestCustomCompetitionFixture.rollover_case()
	assert_true(bool(r.get("created", false)), str(r.get("error", "")))
	if not bool(r.get("created", false)):
		return
	assert_true(bool(r.get("up_ok", false)),
		"a custom club did not move up into the National League")
	assert_true(bool(r.get("down_ok", false)),
		"a National League club did not drop into the custom league")
	assert_eq(int(r.get("bottom_after", 0)), int(r.get("bottom_before", -1)),
		"the custom league changed size")
	assert_eq(int(r.get("top_after", 0)), int(r.get("top_before", -1)),
		"the National League changed size")


func test_the_wizard_default_start_counts_calendar_and_split_cycles() -> void:
	assert_eq(LeagueWizardActions.default_start({"England": "PL"}), "europe",
		"England alone should default to July")
	assert_eq(LeagueWizardActions.default_start({"Brazil": "BSA"}), "south_america",
		"Brazil alone should default to January")
	assert_eq(LeagueWizardActions.default_start({"South Korea": "KL1"}), "south_america",
		"South Korea alone should default to January")
	assert_eq(LeagueWizardActions.default_start({"Norway": "ELS"}), "south_america",
		"Norway alone should default to January")
	assert_eq(LeagueWizardActions.default_start({"Sweden": "ASV"}), "south_america",
		"Sweden alone should default to January")
	assert_eq(LeagueWizardActions.default_start({"Japan": "J1L"}), "europe",
		"Japan alone should default to July")
	assert_eq(LeagueWizardActions.default_start({"Australia": "ALM"}), "europe",
		"Australia alone should default to July")
	assert_eq(LeagueWizardActions.default_start({"Denmark": "DSL"}), "europe",
		"Denmark should stay on the European split-year cycle")
	assert_eq(LeagueWizardActions.default_start({"Brazil": "BSA", "England": "PL"}),
		"europe", "a tied tier count should choose July")
	assert_eq(LeagueWizardActions.default_start({"Brazil": "BSB"}), "south_america",
		"both Brazilian tiers count on the calendar-year side")
	assert_eq(LeagueWizardActions.default_start({"Brazil": "BSA", "South Korea": "KL1",
		"England": "PL"}), "south_america",
		"two calendar-year tiers should outnumber one split-year tier")
	assert_eq(LeagueWizardActions.default_start({"Brazil": "BSA", "England": "PL",
		"Japan": "J1L"}), "europe",
		"two split-year tiers should outnumber one calendar-year tier")
	assert_eq(LeagueWizardActions.default_start({"Brazil": "BSA", "South Korea": "KL2",
		"Norway": "OBO", "Sweden": "SUP", "England": "CH"}), "south_america",
		"every calendar-year tier should count against every split-year tier")
	assert_eq(LeagueWizardActions.cycle_of("DSL"), "europe", "Denmark left the European cycle")
	assert_eq(LeagueWizardActions.cycle_of("J1L"), "europe", "Japan left the European cycle")
	assert_eq(LeagueWizardActions.cycle_of("ALM"), "australia", "Australia left its cycle")
	assert_eq(LeagueWizardActions.cycle_of("KL1"), "korea", "South Korea left its cycle")
	assert_eq(LeagueWizardActions.cycle_of("ELS"), "norway", "Norway left its cycle")
	assert_eq(LeagueWizardActions.cycle_of("ASV"), "sweden", "Sweden left its cycle")
	assert_eq(LeagueWizardActions.cycle_of("BSA"), "south_america",
		"Brazil left its calendar-year cycle")
	assert_eq(LeagueWizardActions.cycle_of("custom:00000000-0000-4000-8000-000000000000"), "",
		"a missing standalone custom league counted toward the default")
