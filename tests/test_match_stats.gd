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
	var line_x: float = MatchPitchSheet.L
	var pos := Vector2(line_x + 0.10, W * 0.5 + GOAL_W * 0.5 + 0.06)
	var vel := Vector2(-22.0, 0.0)
	var cross: Vector2 = MatchStats.goal_plane_point(pos, vel, 0.9, 0.0, line_x)
	var verdict := MatchGoalLineSheet.verdict(cross, W * 0.5, GOAL_W, GOAL_H, "", false)
	assert_eq(verdict, "post", "a shot near the post was not read as the post")
	var stats := [{"woodwork": 0}, {"woodwork": 0}]
	var credit := MatchGoalLineSheet.woodwork_credit(stats[0], 0, 0)
	assert_true(bool(credit["credited"]), "the shooting side was not credited with the woodwork")
	assert_eq(int(stats[0]["woodwork"]), 1, "the woodwork was not counted for the shooting side")
	assert_eq(int(stats[1]["woodwork"]), 0, "the defending side was credited with the woodwork")
	assert_eq(str(credit["event"]), "woodwork", "the post produced no commentary")
	var rebound := MatchGoalLineSheet.woodwork_rebound(verdict, pos.y, vel, 0.9, 0.0,
		line_x, MatchPitchSheet.L, W, GOAL_H, MatchPitchSheet.L - 0.55, 2.0)
	var rebound_pos: Vector2 = rebound["pos"]
	assert_lt(rebound_pos.x, MatchPitchSheet.L, "the rebound did not come back into play")
	var cleared := MatchGoalLineSheet.shot_cleared_state()
	assert_eq(int(cleared["shot_team"]), -1, "the post kept the shot credit")
	assert_true(not bool(cleared["planned_goal"]), "the post left a planned goal")


func test_a_shot_off_the_bar_stays_in_play_and_is_counted() -> void:
	var line_x: float = MatchPitchSheet.L
	var pos := Vector2(line_x + 0.10, W * 0.5)
	var vel := Vector2(-22.0, 0.0)
	var cross: Vector2 = MatchStats.goal_plane_point(pos, vel, GOAL_H + 0.07, 0.0, line_x)
	var verdict := MatchGoalLineSheet.verdict(cross, W * 0.5, GOAL_W, GOAL_H, "", false)
	assert_eq(verdict, "bar", "a ball off the bar was not read as the bar")
	var stats := [{"woodwork": 0}, {"woodwork": 0}]
	var credit := MatchGoalLineSheet.woodwork_credit(stats[0], 0, 0)
	assert_true(bool(credit["credited"]), "the shooting side was not credited with the bar")
	assert_eq(int(stats[0]["woodwork"]), 1, "the bar was not counted")
	var rebound := MatchGoalLineSheet.woodwork_rebound(verdict, pos.y, vel, GOAL_H + 0.07, 0.0,
		line_x, MatchPitchSheet.L, W, GOAL_H, MatchPitchSheet.L - 0.55, 0.0)
	var rebound_pos: Vector2 = rebound["pos"]
	assert_lt(rebound_pos.x, MatchPitchSheet.L, "the bar did not keep the ball in play")


func test_a_priced_goal_is_never_denied_by_the_frame() -> void:
	var line_x: float = MatchPitchSheet.L
	var pos := Vector2(line_x + 0.10, W * 0.5 + GOAL_W * 0.5 + 0.06)
	var vel := Vector2(-22.0, 0.0)
	var cross: Vector2 = MatchStats.goal_plane_point(pos, vel, 0.9, 0.0, line_x)
	var verdict := MatchGoalLineSheet.verdict(cross, W * 0.5, GOAL_W, GOAL_H, "", true)
	assert_eq(verdict, "out", "a priced goal was denied by the frame")
	var stats := [{"woodwork": 0}, {"woodwork": 0}]
	if verdict == "post" or verdict == "bar":
		MatchGoalLineSheet.woodwork_credit(stats[0], 0, 0)
	assert_eq(int(stats[0]["woodwork"]), 0, "the frame denied a priced goal")


func test_the_frame_branch_never_scores_and_misses_bypass_the_frame() -> void:
	var centre: float = W * 0.5
	var mouth := Vector2(centre, 1.0)
	assert_eq(MatchGoalLineSheet.verdict(mouth, centre, GOAL_W, GOAL_H, "frame", false), "out",
		"a frame branch crossing inside the mouth resolved as a goal")
	assert_eq(MatchGoalLineSheet.verdict(mouth, centre, GOAL_W, GOAL_H, "miss", false), "out",
		"a miss branch crossing inside the mouth resolved as a goal")
	assert_eq(MatchGoalLineSheet.verdict(mouth, centre, GOAL_W, GOAL_H, "planned", true),
		"goal_mouth", "a planned goal inside the mouth was denied")
	assert_eq(MatchGoalLineSheet.verdict(mouth, centre, GOAL_W, GOAL_H, "", false),
		"goal_mouth", "a loose crossing inside the mouth was denied")
	var post := Vector2(centre + GOAL_W * 0.5 + 0.07, 1.0)
	assert_eq(MatchGoalLineSheet.verdict(post, centre, GOAL_W, GOAL_H, "frame", false), "post",
		"a frame-aimed post shot was not read as the post")
	assert_eq(MatchGoalLineSheet.verdict(post, centre, GOAL_W, GOAL_H, "save", false), "post",
		"a live shot off the post was not read as the post")
	assert_eq(MatchGoalLineSheet.verdict(post, centre, GOAL_W, GOAL_H, "", false), "post",
		"a loose ball off the post was not read as the post")
	assert_eq(MatchGoalLineSheet.verdict(post, centre, GOAL_W, GOAL_H, "miss", false), "out",
		"a miss branch consulted the frame")
	assert_eq(MatchGoalLineSheet.verdict(post, centre, GOAL_W, GOAL_H, "planned", true), "out",
		"a planned goal was denied by the frame")
	var bar := Vector2(centre, GOAL_H + 0.05)
	assert_eq(MatchGoalLineSheet.verdict(bar, centre, GOAL_W, GOAL_H, "frame", false), "bar",
		"a frame-aimed bar shot was not read as the bar")
	assert_eq(MatchGoalLineSheet.verdict(bar, centre, GOAL_W, GOAL_H, "miss", false), "out",
		"a miss over the bar consulted the woodwork")


func test_a_bar_rebound_off_the_left_goal_still_travels_into_play() -> void:
	var line_x: float = 0.0
	var rebound := MatchGoalLineSheet.woodwork_rebound("bar", W * 0.5,
		Vector2(22.0, 3.0), GOAL_H + 0.05, 0.0, line_x, MatchPitchSheet.L, W,
		GOAL_H, 0.55, 0.0)
	var pos: Vector2 = rebound["pos"]
	var vel: Vector2 = rebound["vel"]
	assert_almost_eq(pos.x, 0.55, 0.001, "the left-goal rebound did not return 0.55 m into play")
	assert_gt(vel.x, 0.0, "the left-goal bar rebound travelled back over the line")
	assert_almost_eq(vel.x, 22.0 * 0.45, 0.001, "the bar rebound lost its inward share")
	var right := MatchGoalLineSheet.woodwork_rebound("bar", W * 0.5,
		Vector2(-22.0, 3.0), GOAL_H + 0.05, 0.0, MatchPitchSheet.L, MatchPitchSheet.L, W,
		GOAL_H, MatchPitchSheet.L - 0.55, 0.0)
	assert_lt((right["vel"] as Vector2).x, 0.0, "the right-goal bar rebound travelled out again")


func test_a_ball_wide_of_the_frame_earns_a_restart() -> void:
	var line_x: float = MatchPitchSheet.L
	var pos := Vector2(line_x + 0.10, W * 0.5 + GOAL_W * 0.5 + 1.5)
	var vel := Vector2(-22.0, 0.0)
	var cross: Vector2 = MatchStats.goal_plane_point(pos, vel, 0.9, 0.0, line_x)
	var verdict := MatchGoalLineSheet.verdict(cross, W * 0.5, GOAL_W, GOAL_H, "", false)
	assert_eq(verdict, "out", "a ball wide of the frame was counted as woodwork")
	var restart := MatchGoalLineSheet.goal_line_restart(1, 0)
	assert_eq(str(restart["kind"]), "goal_kick", "a ball wide of the posts did not earn a restart")
	assert_eq(int(restart["team"]), 1, "the goal kick was not given to the defending side")
	var out_state := {"axis": "x", "side": line_x}
	var step := MatchOutSheet.coast_step(pos, vel, out_state, MatchPitchSheet.L, W, 3.0, 0.05)
	assert_true(bool(step["finish"]), "the out did not coast to a restart")
	var step_pos: Vector2 = step["pos"]
	assert_lte(step_pos.x, line_x + 3.0, "the out left the runoff band")


func test_an_opponent_taking_a_pass_is_credited_with_an_interception() -> void:
	var facts := {"last_touch_team": 0, "last_touch_id": 11, "shot_team": -1,
		"assist_id": 11, "assist_time": 10.0, "speed": 14.0}
	var ledger := MatchStatsSheet.claim_ledger(facts, 1, 21, 11.0)
	assert_true(bool(ledger["intercepted"]), "the interceptor was not credited")
	assert_true(bool(ledger["clear_assist"]), "the interceptor did not clear the assist")
	var side := {"passes_ok": 0, "interceptions": 0}
	var passer := {"passes_ok": 0, "dispossessions": 0}
	var claimer := {"interceptions": 0, "dispossessions": 0}
	MatchStatsSheet.apply_claim(ledger, side, passer, claimer)
	assert_eq(int(claimer["interceptions"]), 1, "the interceptor was not credited")
	assert_eq(int(side["interceptions"]), 1, "the intercepting side was not credited")
	assert_eq(int(passer["passes_ok"]), 0, "an interception was counted as a completed pass")
	assert_eq(int(passer["dispossessions"]), 0,
		"an intercepted pass was counted as a dispossession")
	assert_eq(int(claimer["dispossessions"]), 0,
		"the interceptor's own counter moved")


func test_a_team_mate_taking_a_pass_is_not_an_interception() -> void:
	var facts := {"last_touch_team": 0, "last_touch_id": 11, "shot_team": -1,
		"assist_id": 11, "assist_time": 10.0, "speed": 14.0}
	var ledger := MatchStatsSheet.claim_ledger(facts, 0, 12, 11.0)
	assert_false(bool(ledger["intercepted"]), "a completed pass was read as an interception")
	assert_true(bool(ledger["completed_pass"]), "the completed pass was not read as complete")
	var side := {"passes_ok": 0, "interceptions": 0}
	var passer := {"passes_ok": 0, "dispossessions": 0}
	var claimer := {"interceptions": 0, "dispossessions": 0}
	MatchStatsSheet.apply_claim(ledger, side, passer, claimer)
	assert_eq(int(claimer["interceptions"]), 0, "a completed pass was read as an interception")
	assert_eq(int(passer["passes_ok"]), 1, "the completed pass was not credited")
	assert_eq(int(side["passes_ok"]), 1, "the side pass count was not credited")


func test_a_ball_loose_beyond_the_window_is_not_an_interception() -> void:
	var facts := {"last_touch_team": 0, "last_touch_id": 11, "shot_team": -1,
		"assist_id": 11, "assist_time": 10.0, "speed": 14.0}
	var ledger := MatchStatsSheet.claim_ledger(facts, 1, 21,
		10.0 + MatchStats.INTERCEPTION_WINDOW + 1.0)
	assert_false(bool(ledger["intercepted"]), "a scramble was read as an interception")
	var side := {"passes_ok": 0, "interceptions": 0}
	MatchStatsSheet.apply_claim(ledger, side, {"passes_ok": 0}, {"interceptions": 0})
	assert_eq(int(side["interceptions"]), 0, "the late scramble was credited")


func test_a_clearance_is_not_a_pass_waiting_to_be_intercepted() -> void:
	var facts := {"last_touch_team": 0, "last_touch_id": 11, "shot_team": -1,
		"assist_id": -1, "assist_time": 10.0, "speed": 20.0}
	var ledger := MatchStatsSheet.claim_ledger(facts, 1, 21, 11.0)
	assert_false(bool(ledger["intercepted"]), "a clearance was read as an intercepted pass")
	assert_false(bool(ledger["completed_pass"]), "a clearance was read as a completed pass")


func test_a_won_tackle_strips_the_carrier_and_counts_a_dispossession() -> void:
	var defender := {"tackles": 0}
	var carrier := {"dispossessions": 0}
	var side := {"tackles": 0}
	var won := 0
	var errors: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 6401
	for i in range(600):
		var chance := MatchStatsSheet.tackle_chance(1.0, 0.01, 0.6, 1.0, 0.0, false, false, 0.0)
		var outcome := MatchStatsSheet.tackle_outcome(chance, rng.randf(), false)
		var tackles_before := int(defender["tackles"])
		var stripped_before := int(carrier["dispossessions"])
		MatchStatsSheet.record_tackle(outcome, side, defender, carrier)
		if outcome == "won":
			won += 1
			if int(defender["tackles"]) != tackles_before + 1:
				errors.append("a won tackle counted twice")
			if int(carrier["dispossessions"]) != stripped_before + 1:
				errors.append("a won tackle did not count one dispossession on the carrier (loop %d)" % i)
		elif int(carrier["dispossessions"]) != stripped_before:
			errors.append("a failed tackle or foul counted a dispossession (loop %d)" % i)
	assert_true(errors.is_empty(), "the tackle accounting drifted: %s" % str(errors))
	assert_gt(won, 0, "six hundred challenges never won the ball")
	assert_eq(int(defender["tackles"]), won, "the defender's tackles and the won count disagree")
	assert_eq(int(side["tackles"]), won, "the side's tackles and the won count disagree")


func test_an_interception_is_not_a_dispossession() -> void:
	var facts := {"last_touch_team": 0, "last_touch_id": 11, "shot_team": -1,
		"assist_id": 11, "assist_time": 10.0, "speed": 14.0}
	var ledger := MatchStatsSheet.claim_ledger(facts, 1, 21, 11.0)
	assert_true(bool(ledger["intercepted"]), "the interceptor was not credited")
	var side := {"passes_ok": 0, "interceptions": 0}
	var passer := {"passes_ok": 0, "dispossessions": 0}
	var claimer := {"interceptions": 0, "dispossessions": 0}
	MatchStatsSheet.apply_claim(ledger, side, passer, claimer)
	assert_eq(int(passer["dispossessions"]), 0,
		"an intercepted pass was counted as a dispossession")
	assert_eq(int(claimer["dispossessions"]), 0,
		"the interceptor's own counter moved")


func test_the_dispossession_counter_survives_a_snapshot() -> void:
	var carrier := MatchPlayer.new()
	carrier.id = 66
	carrier.stats["dispossessions"] = 3
	var restored := MatchPlayer.new()
	restored.restore(carrier.snapshot())
	assert_eq(int(restored.stats.get("dispossessions", -1)), 3,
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
	var pressure: Array = [0.0, 0.0]
	for _i in range(2):
		MatchStats.bump(pressure, 0, "shot", 0.3)
	var summary := MatchStatsSheet.report_summary([0, 0], 1, "00:00", Vector2(50.0, 50.0),
		[{"possession": 50.0}, {"possession": 50.0}], 2, "play", pressure)
	assert_true(summary.has("momentum"), "the summary carries no momentum")
	var momentum: Vector2 = summary["momentum"]
	assert_gt(momentum.x, 0.5, "the side creating the chances was not on top")
	assert_lt(momentum.y, 0.05, "the side creating nothing was on top")


func test_the_broadcast_reads_the_same_momentum_as_the_summary() -> void:
	var pressure: Array = [0.0, 0.0]
	MatchStats.bump(pressure, 0, "shot", 0.4)
	var summary := MatchStatsSheet.report_summary([0, 0], 1, "00:00", Vector2(50.0, 50.0),
		[{"possession": 50.0}, {"possession": 50.0}], 1, "play", pressure)
	var summary_m: Vector2 = summary["momentum"]
	var live: Vector2 = MatchStats.momentum_level(pressure)
	assert_eq(live, summary_m, "the meter and the summary read different momentum")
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
	var stats := {"goals": 2, "shots": 3, "passes_ok": 40}
	var expected: float = PLSimStats.rating(stats)
	MatchStatsSheet.finalize_ratings([stats])
	assert_almost_eq(float(stats["rating"]), expected, 0.001,
		"the stored rating is not the ledger's own")
	assert_gt(float(stats["rating"]), 6.5, "a two-goal match did not move the stored rating")


func test_priced_out_chances_can_be_struck_at_the_frame() -> void:
	var rng := RandomNumberGenerator.new()
	var n := 240
	var at_frame := 0
	var on_target := 0
	for i in range(n):
		rng.seed = 30000 + i
		var plan := MatchPricingSheet.shot_branch(0.08, 0.55, false, rng.randf())
		if bool(plan["planned_goal"]):
			continue
		if str(plan["branch"]) == "save":
			on_target += 1
			continue
		if MatchPricingSheet.woodwork_hit(rng.randf()):
			var frame := MatchPricingSheet.frame_aim(rng.randf())
			if frame != "":
				at_frame += 1
	assert_gt(at_frame, 0, "no priced-out chance was ever struck at the frame")
	assert_lte(at_frame, int(float(n) * 0.3), "too many priced-out chances hit the frame")
	assert_gt(on_target + at_frame, 0, "the chances were not aimed at the goal at all")


func test_a_forced_goal_keeps_the_planned_branch_and_no_save_price() -> void:
	var plan := MatchPricingSheet.shot_branch(0.2, 0.6, true, 0.0)
	assert_true(bool(plan["planned_goal"]), "a forced goal was not planned in")
	assert_eq(str(plan["branch"]), "planned", "a forced goal took a priced branch")
	assert_almost_eq(float(plan["save_p"]), -1.0, 0.001, "a forced goal kept a save price")
	assert_almost_eq(float(plan["speed_scale"]), 0.96, 0.001, "a forced goal lost its speed scale")
	var commit := MatchStatsSheet.shot_commit(0, float(plan["save_p"]))
	assert_eq(str(commit["state"]), "shoot", "the shooter did not enter the shot state")
	assert_eq(int(commit["shot_team"]), 0, "the shot was credited to the wrong side")
	assert_almost_eq(float(commit["shot_save_p"]), -1.0, 0.001, "a forced goal kept a save price")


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


func test_net_step_rebounds_off_the_back_net_with_damping() -> void:
	var line: float = MatchPitchSheet.L
	var inset: float = MatchPitchSheet.GOAL_NET_INSET
	var depth: float = MatchPitchSheet.GOAL_D - inset
	var pos := Vector2(line + depth + 0.4, MatchPitchSheet.W * 0.5 + 1.0)
	var vel := Vector2(10.0, 4.0)
	var stepped := MatchGoalLineSheet.net_step(pos, vel, line, 1.0, MatchPitchSheet.W,
		MatchPitchSheet.GOAL_W, MatchPitchSheet.GOAL_D, inset)
	var out_pos: Vector2 = stepped["pos"]
	var out_vel: Vector2 = stepped["vel"]
	assert_almost_eq(out_pos.x, line + depth, 0.0001, "the back net did not clamp the ball")
	assert_almost_eq(out_pos.y, pos.y, 0.0001, "the back rebound moved the ball sideways")
	assert_almost_eq(out_vel.x, -10.0 * MatchGoalLineSheet.NET_RESTITUTION, 0.0001,
		"the back net did not flip the normal at 25%")
	assert_almost_eq(out_vel.y, 4.0 * MatchGoalLineSheet.NET_TANGENTIAL_DAMP, 0.0001,
		"the back net did not damp the parallel component at 45%")


func test_net_step_rebounds_off_the_side_net_from_both_sides() -> void:
	var line: float = MatchPitchSheet.L
	var inset: float = MatchPitchSheet.GOAL_NET_INSET
	var depth: float = MatchPitchSheet.GOAL_D - inset
	var half_width: float = MatchPitchSheet.GOAL_W * 0.5 - inset
	var centre: float = MatchPitchSheet.W * 0.5
	for side in [-1.0, 1.0]:
		var pos := Vector2(line + depth * 0.5, centre + side * (half_width + 0.6))
		var vel := Vector2(6.0, side * 5.0)
		var stepped := MatchGoalLineSheet.net_step(pos, vel, line, 1.0, MatchPitchSheet.W,
			MatchPitchSheet.GOAL_W, MatchPitchSheet.GOAL_D, inset)
		var out_pos: Vector2 = stepped["pos"]
		var out_vel: Vector2 = stepped["vel"]
		assert_almost_eq(out_pos.y, centre + side * half_width, 0.0001,
			"side %.0f was not clamped at the side net" % side)
		assert_almost_eq(out_pos.x, pos.x, 0.0001,
			"the side rebound moved the ball in depth")
		assert_almost_eq(out_vel.y, -side * 5.0 * MatchGoalLineSheet.NET_RESTITUTION, 0.0001,
			"side %.0f did not flip the normal at 25%%" % side)
		assert_almost_eq(out_vel.x, 6.0 * MatchGoalLineSheet.NET_TANGENTIAL_DAMP, 0.0001,
			"side %.0f did not damp the parallel component at 45%%" % side)


func test_net_step_mouth_guard_stops_the_ball_on_the_goal_line() -> void:
	for line in [0.0, MatchPitchSheet.L]:
		var out_dir: float = -1.0 if line <= 0.0 else 1.0
		var pos := Vector2(line - out_dir * 0.4, MatchPitchSheet.W * 0.5 + 1.0)
		var vel := Vector2(-out_dir * 4.0, 3.0)
		var stepped := MatchGoalLineSheet.net_step(pos, vel, line, out_dir,
			MatchPitchSheet.W, MatchPitchSheet.GOAL_W, MatchPitchSheet.GOAL_D,
			MatchPitchSheet.GOAL_NET_INSET)
		var out_pos: Vector2 = stepped["pos"]
		var out_vel: Vector2 = stepped["vel"]
		assert_almost_eq(out_pos.x, line, 0.0001, "the mouth guard left the goal line")
		assert_almost_eq(out_vel.x, 0.0, 0.0001, "the mouth guard kept pitch-ward speed")
		assert_almost_eq(out_vel.y, 3.0 * MatchGoalLineSheet.NET_TANGENTIAL_DAMP, 0.0001,
			"the mouth guard did not damp the lateral speed at 45%")


func test_net_step_is_mirrored_at_both_ends() -> void:
	var inset: float = MatchPitchSheet.GOAL_NET_INSET
	var depth: float = MatchPitchSheet.GOAL_D - inset
	for end_line in [0.0, MatchPitchSheet.L]:
		var out_dir: float = -1.0 if end_line <= 0.0 else 1.0
		var pos := Vector2(end_line + out_dir * (depth + 0.5), MatchPitchSheet.W * 0.5)
		var vel := Vector2(out_dir * 8.0, 2.0)
		var stepped := MatchGoalLineSheet.net_step(pos, vel, end_line, out_dir,
			MatchPitchSheet.W, MatchPitchSheet.GOAL_W, MatchPitchSheet.GOAL_D, inset)
		var out_pos: Vector2 = stepped["pos"]
		var out_vel: Vector2 = stepped["vel"]
		assert_almost_eq(out_pos.x, end_line + out_dir * depth, 0.0001,
			"the goal at %.0f was not clamped" % end_line)
		assert_lt(out_vel.x * out_dir, 0.0,
			"the goal at %.0f kept moving into the net" % end_line)
