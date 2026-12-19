extends GdToolsTest


func test_attacking_x_mirrors_the_pitch_axis() -> void:
	var left := Vector2(10.0, 20.0)
	var right := Vector2(MatchPitchSheet.L - 10.0, 20.0)
	assert_almost_eq(MatchPitchSheet.attacking_x(1, left), 10.0, 0.0001,
		"the home side lost the near touchline")
	assert_almost_eq(MatchPitchSheet.attacking_x(-1, left), MatchPitchSheet.L - 10.0, 0.0001,
		"the away side does not mirror the pitch")
	assert_almost_eq(MatchPitchSheet.attacking_x(1, right), MatchPitchSheet.L - 10.0, 0.0001,
		"the near goal was read short")

func test_pitch_x_round_trips_through_attacking_x() -> void:
	for dir0 in [1, -1]:
		for ax in [0.0, 5.5, MatchPitchSheet.L * 0.5, MatchPitchSheet.L - 0.7, MatchPitchSheet.L]:
			var world: float = MatchPitchSheet.pitch_x(dir0, ax)
			assert_almost_eq(MatchPitchSheet.attacking_x(dir0, Vector2(world, 0.0)), ax, 0.0001,
				"dir %d did not round-trip an attacking x of %.2f" % [dir0, ax])

func test_goal_positions_sit_on_each_sides_own_line() -> void:
	assert_almost_eq(MatchPitchSheet.own_goal_pos(1).x, 0.0, 0.0001,
		"the home side does not defend the left line")
	assert_almost_eq(MatchPitchSheet.target_goal_pos(1).x, MatchPitchSheet.L, 0.0001,
		"the home side does not attack the right line")
	assert_almost_eq(MatchPitchSheet.own_goal_pos(-1).x, MatchPitchSheet.L, 0.0001,
		"the away side does not defend the right line")
	assert_almost_eq(MatchPitchSheet.target_goal_pos(-1).x, 0.0, 0.0001,
		"the away side does not attack the left line")

func test_spot_and_goal_kick_mirror_at_half_time() -> void:
	assert_almost_eq(MatchPitchSheet.penalty_spot_pos(1).x,
		MatchPitchSheet.L - MatchPitchSheet.PEN_D, 0.0001,
		"the spot is not a penalty distance from the goal the home side attacks")
	assert_almost_eq(MatchPitchSheet.goal_kick_pos(1).x, 5.5, 0.0001,
		"the goal kick is not off the six-yard area")
	assert_almost_eq(MatchPitchSheet.penalty_spot_pos(-1).x, MatchPitchSheet.PEN_D, 0.0001,
		"the spot did not swap ends")
	assert_almost_eq(MatchPitchSheet.goal_kick_pos(-1).x, MatchPitchSheet.L - 5.5, 0.0001,
		"the goal kick did not swap ends")
	assert_almost_eq(MatchPitchSheet.penalty_spot_pos(1).y, MatchPitchSheet.W * 0.5, 0.0001,
		"the spot left the centre line")

func test_defending_team_is_the_side_whose_goal_the_ball_needs() -> void:
	assert_eq(MatchPitchSheet.defending_team(Vector2(1.0, 30.0), [1, -1]), 0,
		"a ball on the left line does not threaten the home goal")
	assert_eq(MatchPitchSheet.defending_team(
		Vector2(MatchPitchSheet.L - 1.0, 30.0), [1, -1]), 1,
		"a ball on the right line does not threaten the away goal")
	assert_eq(MatchPitchSheet.defending_team(Vector2(1.0, 30.0), [-1, 1]), 1,
		"the sides were not re-read after the swap")
	assert_eq(MatchPitchSheet.defending_team(
		Vector2(MatchPitchSheet.L - 1.0, 30.0), [-1, 1]), 0,
		"the sides were not re-read after the swap")

func test_to_norm_and_to_world_are_inverses() -> void:
	for dir0 in [1, -1]:
		var norm := Vector2(0.25, 0.4)
		var back: Vector2 = MatchPitchSheet.to_norm(dir0, MatchPitchSheet.to_world(dir0, norm))
		assert_almost_eq(back.x, norm.x, 0.0001,
			"dir %d lost the length when mapping back" % dir0)
		assert_almost_eq(back.y, norm.y, 0.0001,
			"dir %d lost the width when mapping back" % dir0)
		assert_almost_eq(MatchPitchSheet.to_world(dir0, Vector2(0.0, 0.0)).y, 0.0, 0.0001,
			"dir %d left the own goal off the goal line" % dir0)

func test_penalty_box_is_read_from_the_defenders_own_end() -> void:
	var near := Vector2(MatchPitchSheet.BOX_D - 1.0, MatchPitchSheet.W * 0.5)
	var far := Vector2(MatchPitchSheet.L - MatchPitchSheet.BOX_D + 1.0, MatchPitchSheet.W * 0.5)
	var wide := Vector2(MatchPitchSheet.BOX_D - 1.0,
		MatchPitchSheet.W * 0.5 + MatchPitchSheet.BOX_W)
	assert_true(MatchPitchSheet.in_penalty_box(near, 1), "the home box was not found")
	assert_false(MatchPitchSheet.in_penalty_box(near, -1), "the away side claimed the home box")
	assert_true(MatchPitchSheet.in_penalty_box(far, -1), "the away box was not found")
	assert_false(MatchPitchSheet.in_penalty_box(wide, 1), "a spot wide of the box was counted inside")

func test_restarts_land_at_the_attacking_end() -> void:
	var facts := TestMatchEnvelope.pitch_restart_positions(31)
	assert_almost_eq(float(facts["penalty_x"]), MatchPitchSheet.L - MatchPitchSheet.PEN_D,
		0.0001, "the penalty was not placed at the away end")
	assert_almost_eq(float(facts["goal_kick_x"]), MatchPitchSheet.L - 5.5, 0.0001,
		"the goal kick was not placed at the away goal")

func test_stadium_bake_fills_the_requested_canvas() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var tex := PitchStadium.bake(80, 60, rng)
	assert_not_null(tex, "bake returned no texture")
	var img := tex.get_image()
	assert_not_null(img, "bake texture had no image")
	assert_eq(img.get_width(), 80, "bake width drifted")
	assert_eq(img.get_height(), 60, "bake height drifted")
	assert_eq(img.get_pixel(40, 30).a, 1.0, "baked stadium must be opaque")

func test_stadium_bake_is_seed_stable() -> void:
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 11
	b.seed = 11
	var left := PitchStadium.bake(40, 30, a).get_image()
	var right := PitchStadium.bake(40, 30, b).get_image()
	assert_eq(left.get_pixel(20, 15), right.get_pixel(20, 15), "same seed must paint the same seat")

func test_stadium_world_rect_matches_the_pitch_apron() -> void:
	assert_eq(PitchStadium.WORLD, Rect2(-36, -36, 182, 132), "stadium world drifted from the pitch apron")


func test_shared_path_answers_the_same_reach_time_as_the_per_player_walk() -> void:
	var facts := TestMatchEnvelope.pitch_in_flight_queries()
	assert_gt(int(facts["path_points"]), 20, "the path had fewer than the 30 samples a 3.6s walk holds")
	for raw in facts["rows"]:
		var row: Dictionary = raw
		assert_eq(row["shared_reach"], row["walk_reach"],
			"the shared path changed %s's reach time" % str(row["key"]))


func test_shared_path_answers_the_same_intercept_point() -> void:
	var facts := TestMatchEnvelope.pitch_in_flight_queries()
	for raw in facts["rows"]:
		var row: Dictionary = raw
		assert_eq(row["shared_intercept"], row["walk_intercept"],
			"the shared path moved %s's intercept point" % str(row["key"]))


func test_a_still_ball_is_reachable_by_the_man_standing_on_it() -> void:
	var facts := TestMatchEnvelope.pitch_ball_queries(33, 4, Vector2(0.4, 0.0))
	assert_eq(facts["reach_time"], 0.0, "a body next to a still ball is not credited with being there now")
	assert_eq(facts["intercept"], facts["ball_pos"], "a still ball's intercept point is not where it sits")


func test_a_ball_far_beyond_the_horizon_is_unreachable() -> void:
	var facts := TestMatchEnvelope.pitch_ball_queries(34, 6, Vector2(60.0, 0.0))
	assert_eq(facts["reach_time"], facts["unreachable"],
		"a ball 60 m away was reported reachable inside 3.6 s")


func test_the_wrappers_still_answer_the_per_player_walk() -> void:
	var facts := TestMatchEnvelope.pitch_in_flight_queries()
	for raw in facts["rows"]:
		var row: Dictionary = raw
		assert_eq(row["wrapper_reach"], row["walk_reach"],
			"ball_reach_time no longer matches the walk it replaced for %s" % str(row["key"]))
		assert_eq(row["wrapper_intercept"], row["walk_intercept"],
			"intercept_point no longer matches the walk it replaced for %s" % str(row["key"]))


func test_the_defensive_line_is_the_deepest_outfield_back() -> void:
	var facts := TestMatchEnvelope.pitch_defensive_line_deepest(36)
	for raw in facts["rows"]:
		var row: Dictionary = raw
		assert_true(bool(row["found"]), "side %d fielded no outfield defender" % int(row["team"]))
		assert_eq(row["line"], row["deepest"],
			"side %d's line is not its deepest back" % int(row["team"]))


func test_the_defensive_line_is_shared_within_one_shape_pass() -> void:
	var facts := TestMatchEnvelope.pitch_defensive_line_shared(37)
	for raw in facts["rows"]:
		var row: Dictionary = raw
		assert_eq(row["read"], row["shared"],
			"the line moved between two backs of the same side inside one pass")


func test_the_line_follows_the_bodies_rather_than_a_stale_read() -> void:
	var facts := TestMatchEnvelope.pitch_defensive_line_moves(38)
	assert_gt(int(facts["back_count"]), 1, "side 1 did not field a back four")
	assert_eq(facts["after"], facts["deepest_pos"], "the line did not follow the back four that moved")
	assert_true(facts["after"] != facts["before"],
		"the line was answered from a stale read rather than the bodies on the pitch")


func test_a_shared_path_leaves_a_seeded_match_reproducible() -> void:
	var facts := TestMatchEnvelope.pitch_seeded_reproducible(4242)
	assert_true(bool(facts["saw_play"]), "the seeded match never reached open play")
	assert_true(bool(facts["positions_match"]), "the same seed drifted the squad's positions")
	assert_true(bool(facts["ball_match"]), "the same seed drifted the ball")
	assert_true(bool(facts["score_match"]), "the same seed drifted the score")


func test_goal_depth_is_shared_by_the_engine_and_the_renderer() -> void:
	assert_almost_eq(MatchPitchSheet.GOAL_D, 2.1, 0.0001, "the canonical goal depth moved")
	assert_almost_eq(MatchEngine.GOAL_D, MatchPitchSheet.GOAL_D, 0.0001,
		"the match engine reads another goal depth")
	assert_almost_eq(PitchPaint.GOAL_D, MatchPitchSheet.GOAL_D, 0.0001,
		"the pitch renderer reads another goal depth")
