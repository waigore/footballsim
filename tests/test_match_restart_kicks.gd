extends GdToolsTest


func test_a_kickoff_with_a_mate_nearby_passes_the_ball() -> void:
	var out := TestMatchEnvelope.restart_kickoff(401)
	assert_eq(str(out["phase"]), "play", "the kickoff did not return play")
	assert_eq(int(out["passes_delta"]), 1,
		"the kickoff did not pass to a nearby mate")


func test_a_kickoff_with_no_mate_keeps_the_ball() -> void:
	var out := TestMatchEnvelope.restart_kickoff(402, true)
	assert_eq(int(out["ball_owner_id"]), int(out["taker_id"]),
		"a lone taker did not keep the kickoff ball")
	assert_eq(int(out["passes_delta"]), 0,
		"a lone taker passed to nobody")


func test_a_throw_in_marks_the_play_kind() -> void:
	var out := TestMatchEnvelope.restart_throw_in(403, Vector2(2.0, 20.0))
	assert_eq(str(out["play_kind"]), "throw_in",
		"the throw-in did not record its play kind")
	assert_eq(str(out["phase"]), "play", "the throw-in did not return play")


func test_a_goal_kick_clears_long_without_possession() -> void:
	var out := TestMatchEnvelope.restart_goal_kick(404, 0.4)
	assert_eq(str(out["phase"]), "play", "the goal kick did not return play")
	assert_gt(float(out["ball_speed"]), 0.0, "the direct goal kick did not clear the ball")


func test_a_goal_kick_finds_a_short_outlet_with_possession() -> void:
	var out := TestMatchEnvelope.restart_goal_kick(405, 0.9, true)
	assert_eq(int(out["passes_delta"]), 1,
		"a possession goal kick did not use its short outlet")


func test_a_short_corner_reaches_a_nearby_runner() -> void:
	var out := TestMatchEnvelope.restart_corner(406, true)
	assert_eq(str(out["kind"]), "pass",
		"a short corner with a nearby runner did not pass short")
	assert_eq(str(out["routine"]), "short",
		"the short corner lost its routine")


func test_a_far_post_corner_crosses_and_counts() -> void:
	var out := TestMatchEnvelope.restart_corner(407)
	assert_eq(str(out["kind"]), "cross",
		"the far-post corner did not cross")
	assert_eq(int(out["crosses_delta"]), 1,
		"the cross was not counted")


func test_a_penalty_is_taken_and_announced() -> void:
	var out := TestMatchEnvelope.restart_penalty(408)
	assert_eq(str(out["kind"]), "penalty",
		"the penalty lost its kick kind")
	assert_true(bool(out["announced"]),
		"the penalty was not announced")
	assert_eq(str(out["phase"]), "play", "the penalty did not return play")
