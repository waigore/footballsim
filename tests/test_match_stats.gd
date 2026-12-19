extends GdToolsTest


const W := 68.0
const GOAL_W := 7.32
const GOAL_H := 2.44


func test_the_frame_band_is_a_post_a_bar_or_nothing() -> void:
	var centre: float = W * 0.5
	assert_eq(MatchStats.frame_hit(centre, GOAL_W, GOAL_H, centre + GOAL_W * 0.5 + 0.05, 1.0),
		"post", "a ball wide of a post inside the contact band was not a post")
	assert_eq(MatchStats.frame_hit(centre, GOAL_W, GOAL_H, centre - GOAL_W * 0.5 - 0.10, 1.0),
		"post", "the far post was not read as a post")
	assert_eq(MatchStats.frame_hit(centre, GOAL_W, GOAL_H, centre, GOAL_H + 0.08),
		"bar", "a ball just over the bar was not a bar")
	assert_eq(MatchStats.frame_hit(centre, GOAL_W, GOAL_H, centre + 1.0, 1.0),
		"", "a ball inside the goal mouth was read as woodwork")
	assert_eq(MatchStats.frame_hit(centre, GOAL_W, GOAL_H, centre + GOAL_W * 0.5 + 1.4, 1.0),
		"", "a ball well wide was read as woodwork")
	assert_eq(MatchStats.frame_hit(centre, GOAL_W, GOAL_H, centre, GOAL_H + 1.6),
		"", "a ball well over the bar was read as woodwork")


func test_the_crossing_point_undoes_the_tick_overshoot() -> void:


	var cross: Vector2 = MatchStats.goal_plane_point(
		Vector2(105.2, 37.0), Vector2(20.0, 10.0), 1.5, 2.0, 105.0)
	assert_almost_eq(cross.x, 36.9, 0.02, "the crossing y did not undo the overshoot")
	assert_almost_eq(cross.y, 1.48, 0.02, "the crossing z did not undo the overshoot")


func test_a_shot_off_the_post_stays_in_play_and_is_counted() -> void:
	var facts := TestMatchEnvelope.stats_frame_shot(52, W * 0.5 + GOAL_W * 0.5 + 0.06, 0.9)
	assert_eq(int(facts["score"]), 0, "a post was given as a goal")
	assert_eq(int(facts["woodwork_0"]), 1, "the woodwork was not counted for the shooting side")
	assert_eq(int(facts["woodwork_1"]), 0, "the defending side was credited with the woodwork")
	assert_lt(float(facts["ball_x"]), float(facts["length"]), "the rebound did not come back into play")
	assert_eq(str(facts["phase"]), "play", "a post stopped play")
	assert_gte(int(facts["woodwork_events"]), 1, "the post produced no commentary")
	assert_eq(int(facts["shooter_goals"]), 0, "a post credited the shooter with a goal")


func test_a_shot_off_the_bar_stays_in_play_and_is_counted() -> void:
	var facts := TestMatchEnvelope.stats_frame_shot(53, W * 0.5, GOAL_H + 0.07)
	assert_eq(int(facts["score"]), 0, "a ball off the bar was given as a goal")
	assert_eq(int(facts["woodwork_0"]), 1, "the bar was not counted")
	assert_eq(str(facts["phase"]), "play", "the bar stopped play")


func test_a_priced_goal_is_never_denied_by_the_frame() -> void:


	var facts := TestMatchEnvelope.stats_frame_shot(54, W * 0.5 + GOAL_W * 0.5 + 0.06, 0.9, true)
	assert_eq(int(facts["woodwork_0"]), 0, "the frame denied a priced goal")
	assert_eq(int(facts["score"]), 0, "a ball outside the posts was given as a goal")


func test_a_ball_wide_of_the_frame_earns_a_restart() -> void:
	var facts := TestMatchEnvelope.stats_frame_shot(55, W * 0.5 + GOAL_W * 0.5 + 1.5, 0.9)
	assert_eq(int(facts["woodwork_0"]), 0, "a ball wide of the frame was counted as woodwork")
	assert_true(bool(facts["out_of_play"]), "a ball wide of the posts was not marked out")
	assert_eq(str(facts["phase"]), "play", "the out did not coast before the restart")
	assert_eq(str(facts["coasted_phase"]), "restart", "a ball wide of the posts did not stop play")


func test_an_opponent_taking_a_pass_is_credited_with_an_interception() -> void:
	var facts := TestMatchEnvelope.stats_interception(56, "opponent")
	assert_eq(int(facts["claimant_interceptions"]), 1, "the interceptor was not credited")
	assert_eq(int(facts["side_interceptions"]), 1, "the intercepting side was not credited")
	assert_eq(int(facts["passer_passes_ok"]), 0, "an interception was counted as a completed pass")
	assert_true(bool(facts["owner_is_claimant"]), "the interceptor did not win the ball")


func test_a_team_mate_taking_a_pass_is_not_an_interception() -> void:
	var facts := TestMatchEnvelope.stats_interception(57, "mate")
	assert_eq(int(facts["claimant_interceptions"]), 0, "a completed pass was read as an interception")
	assert_eq(int(facts["passer_passes_ok"]), 1, "the completed pass was not credited")


func test_a_ball_loose_beyond_the_window_is_not_an_interception() -> void:
	var facts := TestMatchEnvelope.stats_interception(58, "late")
	assert_eq(int(facts["claimant_interceptions"]), 0, "a scramble was read as an interception")


func test_a_clearance_is_not_a_pass_waiting_to_be_intercepted() -> void:
	var facts := TestMatchEnvelope.stats_interception(59, "clearance")
	assert_eq(int(facts["claimant_interceptions"]), 0, "a clearance was read as an intercepted pass")


func test_a_won_tackle_strips_the_carrier_and_counts_a_dispossession() -> void:
	var facts := TestMatchEnvelope.stats_tackle(64)
	assert_true((facts["errors"] as Array).is_empty(),
		"the tackle accounting drifted: %s" % str(facts["errors"]))
	assert_gt(int(facts["won"]), 0, "forty challenges never won the ball")
	assert_eq(int(facts["defender_tackles"]), int(facts["won"]),
		"the defender's tackles and the won count disagree")


func test_an_interception_is_not_a_dispossession() -> void:
	var facts := TestMatchEnvelope.stats_interception(65, "opponent")
	assert_eq(int(facts["claimant_interceptions"]), 1, "the interceptor was not credited")
	assert_eq(int(facts["passer_dispossessions"]), 0,
		"an intercepted pass was counted as a dispossession")
	assert_eq(int(facts["claimant_dispossessions"]), 0,
		"the interceptor's own counter moved")


func test_the_dispossession_counter_survives_a_snapshot() -> void:
	var facts := TestMatchEnvelope.stats_dispossessions_snapshot(66)
	assert_true(bool(facts["found"]), "the carrier was lost in the snapshot")
	assert_eq(int(facts["dispossessions"]), 3,
		"the snapshot dropped the carrier's dispossessions")


func test_momentum_credits_the_side_applying_pressure() -> void:
	var pressure: Array = [0.0, 0.0]
	for i in range(4):
		MatchStats.bump(pressure, 0, "shot", 0.25)
	var m: Vector2 = MatchStats.momentum_level(pressure)
	assert_gt(m.x, 0.8, "four good chances did not put a side on top")
	assert_lt(m.y, 0.05, "the side creating nothing read as on top")

	MatchStats.bump(pressure, 1, "save")
	assert_gt(MatchStats.momentum_level(pressure).x, m.x, "a save did not credit the attacker")
	MatchStats.bump(pressure, 1, "goal")
	assert_gt(MatchStats.momentum_level(pressure).y, 0.5, "a goal did not lift the scorer's side")


func test_momentum_fades_back_toward_nothing() -> void:
	var pressure: Array = [0.8, 0.0]
	var fade: float = MatchStats.decay(MatchStats.MOMENTUM_HALF_LIFE)
	assert_almost_eq(fade, 0.5, 0.01, "half the weight was not gone after a half-life")
	for i in range(900):
		pressure[0] = float(pressure[0]) * fade
		pressure[1] = float(pressure[1]) * fade
	assert_lt(MatchStats.momentum_level(pressure).x, 0.05, "a quiet spell kept a side on top")


func test_the_summary_reads_the_momentum_the_match_carried() -> void:
	var facts := TestMatchEnvelope.stats_momentum(60, 2, 0.3)
	assert_true(bool(facts["has_momentum"]), "the summary carries no momentum")
	var momentum: Vector2 = facts["summary"]
	assert_gt(momentum.x, 0.5, "the side creating the chances was not on top")
	assert_lt(momentum.y, 0.05, "the side creating nothing was on top")


func test_the_broadcast_reads_the_same_momentum_as_the_summary() -> void:
	var facts := TestMatchEnvelope.stats_momentum(63, 1, 0.4)
	var summary: Vector2 = facts["summary"]
	var live: Vector2 = facts["live"]
	assert_eq(live, summary, "the meter and the summary read different momentum")
	assert_gt(live.x, float(0.0), "a good chance left the meter at zero")


func test_the_meter_names_the_side_carrying_play() -> void:

	assert_eq(MatchStats.momentum_leader(Vector2(0.80, 0.10)), 0, "the on-top side was not named")
	assert_eq(MatchStats.momentum_leader(Vector2(0.10, 0.80)), 1, "the away side was not named")
	assert_eq(MatchStats.momentum_leader(Vector2(0.42, 0.40)), -1, "an even match named a leader")
	assert_eq(MatchStats.momentum_leader(Vector2(0.02, 0.01)), -1, "a quiet match named a leader")
	assert_eq(MatchStats.momentum_phrase(0.80), "ON TOP", "a big spell is not read as on top")
	assert_eq(MatchStats.momentum_phrase(0.35), "PRESSING", "a normal spell lost its word")
	assert_eq(MatchStats.momentum_phrase(0.05), "", "a quiet side was given a word")

	assert_gt(MatchStats.MOMENTUM_ON_TOP, MatchStats.MOMENTUM_PRESSING, "the ladder is inverted")
	assert_lte(MatchStats.MOMENTUM_ON_TOP, 1.0, "the on-top bar is unreachable")
	assert_true(MatchStats.MOMENTUM_CLEAR_GAP > 0.0, "the clear gap must be positive")


func test_the_summary_stores_the_shared_rating() -> void:
	var facts := TestMatchEnvelope.stats_rating(61)
	assert_almost_eq(float(facts["stored"]), float(facts["expected"]), 0.001,
		"the stored rating is not the ledger's own")
	assert_gt(float(facts["stored"]), 6.5, "a two-goal match did not move the stored rating")


func test_priced_out_chances_can_be_struck_at_the_frame() -> void:
	var facts := TestMatchEnvelope.stats_priced_out_chances(62, 240, GOAL_W)
	var at_frame: int = int(facts["at_frame"])
	var inside: int = int(facts["inside"])
	assert_gt(at_frame, 0, "no priced-out chance was ever struck at the frame")
	assert_lte(at_frame, int(float(facts["n"]) * 0.3), "too many priced-out chances hit the frame")
	assert_gt(inside + at_frame, 0, "the chances were not aimed at the goal at all")


func test_a_forced_goal_keeps_the_planned_branch_and_no_save_price() -> void:
	var facts := TestMatchEnvelope.stats_forced_goal(63)
	assert_true(bool(facts["planned_goal"]), "a forced goal was not planned in")
	assert_eq(str(facts["shot_branch"]), "planned", "a forced goal took a priced branch")
	assert_almost_eq(float(facts["shot_save_p"]), -1.0, 0.001, "a forced goal kept a save price")
	assert_eq(str(facts["shooter_state"]), "shoot", "the shooter did not enter the shot state")
	assert_eq(int(facts["shot_team"]), int(facts["shooter_team"]),
		"the shot was credited to the wrong side")


func test_match_player_keeps_its_surname() -> void:
	var p := MatchPlayer.new()
	p.name = "Alexis Sanchez"
	assert_eq(p.surname_text(), "SANCHEZ", "the peeled player still owns its surname")
	assert_eq(p.surname_text(), "SANCHEZ", "the surname cache stays put")


func test_match_ball_and_official_boot_empty() -> void:
	var ball := MatchBall.new()
	var ref := MatchOfficial.new()
	assert_eq(ball.owner_id, -1, "a fresh ball has no owner")
	assert_eq(ball.last_touch_id, -1, "a fresh ball has no last touch")
	assert_eq(ref.whistle, 0.0, "a fresh official is quiet")
	assert_true(ref.pos is Vector2, "a fresh official stands on the pitch")
