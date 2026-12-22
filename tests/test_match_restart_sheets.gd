extends GdToolsTest


func test_ring_aim_pushes_an_opponent_to_the_edge_and_leaves_a_far_one() -> void:
	var spot := Vector2(105.0, 0.0)
	var pushed: Vector2 = MatchRestartGeometry.ring_aim(spot, Vector2(103.0, 0.0), "corner", -105.0)
	assert_almost_eq(pushed.distance_to(spot),
		MatchRestartGeometry.RING + MatchRestartGeometry.RING_MARGIN, 0.001,
		"a corner opponent was not pushed to the ring edge")
	var far := Vector2(90.0, 30.0)
	assert_eq(MatchRestartGeometry.ring_aim(spot, far, "corner", -105.0), far,
		"a far opponent was pulled toward the corner")
	assert_almost_eq(MatchRestartGeometry.ring_aim(spot, Vector2(104.0, 0.0), "throw_in", -105.0)
		.distance_to(spot), MatchRestartGeometry.THROW_STANDOFF + MatchRestartGeometry.THROW_MARGIN,
		0.001, "a throw-in opponent was not held two metres off the spot")


func test_ring_aim_keeps_a_free_kick_defender_on_the_goal_line() -> void:
	var spot := Vector2(2.0, 34.0)
	var stand: Vector2 = MatchRestartGeometry.ring_aim(spot, Vector2(1.0, 34.0), "free_kick", 0.0)
	assert_almost_eq(stand.x, 0.0, 0.001, "a free-kick defender was aimed behind the goal line")
	var high: Vector2 = MatchRestartGeometry.ring_aim(Vector2(2.0, 50.0),
		Vector2(1.0, 52.0), "free_kick", 0.0)
	assert_lte(absf(high.y - MatchRestartGeometry.W * 0.5),
		MatchRestartGeometry.GOAL_W * 0.5 + 0.001, "the goal-line stand left the goal mouth")


func test_team_standoff_geometry_pushes_a_mate_and_keeps_a_far_one() -> void:
	var spot := Vector2(30.0, 0.0)
	var pushed: Vector2 = MatchRestartGeometry.team_ring_aim(spot, Vector2(31.0, 0.0), "throw_in")
	assert_almost_eq(pushed.distance_to(spot),
		MatchRestartGeometry.TEAM_STANDOFF + MatchRestartGeometry.RING_MARGIN, 0.001,
		"a teammate was not pushed to the standoff edge")
	var far := Vector2(30.0, 4.0)
	assert_eq(MatchRestartGeometry.team_ring_aim(spot, far, "throw_in"), far,
		"the standoff pulled a far teammate in")
	assert_eq(MatchRestartGeometry.team_ring_aim(spot, Vector2(31.0, 0.0), "penalty"),
		Vector2(31.0, 0.0), "a penalty award applied the team standoff")
	var target: Vector2 = MatchRestartGeometry.team_ring_target(spot, pushed, spot, "corner")
	assert_almost_eq(target.distance_to(spot),
		MatchRestartGeometry.TEAM_STANDOFF + MatchRestartGeometry.RING_MARGIN, 0.001,
		"a teammate target was left inside the standoff")
	assert_eq(MatchRestartGeometry.team_ring_target(spot, far, spot, "kickoff"), spot,
		"a kickoff applied the team standoff target")


func test_strip_inward_velocity_removes_the_radial_component_only() -> void:
	var spot := Vector2(30.0, 0.0)
	var inward := MatchRestartGeometry.strip_inward_ring(spot, Vector2(32.0, 0.0),
		Vector2(-1.0, 0.5), 3.0, MatchRestartGeometry.RING_MARGIN)
	assert_almost_eq(inward.x, 0.0, 0.001, "an inward ring runner kept inward speed")
	assert_almost_eq(inward.y, 0.5, 0.001, "stripping the ring changed tangential speed")
	var outward := Vector2(1.0, 0.5)
	assert_eq(MatchRestartGeometry.strip_inward_ring(spot, Vector2(32.0, 0.0), outward,
		3.0, MatchRestartGeometry.RING_MARGIN), outward,
		"an outward ring runner was slowed")
	assert_eq(MatchRestartGeometry.strip_inward_ring(spot, Vector2(32.0, 0.0), outward,
		0.0, MatchRestartGeometry.RING_MARGIN), outward, "a zero radius stopped a runner")


func test_strip_inward_box_removes_only_inward_x_velocity() -> void:
	var stripped := MatchRestartGeometry.strip_inward_box(0.0, Vector2(10.0, 34.0),
		Vector2(-2.0, 0.7))
	assert_almost_eq(stripped.x, 0.0, 0.001, "an inward box runner kept inward speed")
	assert_almost_eq(stripped.y, 0.7, 0.001, "box stripping changed lateral speed")
	var outward := Vector2(2.0, 0.7)
	assert_eq(MatchRestartGeometry.strip_inward_box(0.0, Vector2(10.0, 34.0), outward),
		outward, "an outward box runner was slowed")
	assert_eq(MatchRestartGeometry.strip_inward_box(0.0, Vector2(10.0, 55.0), Vector2(-2.0, 0.7)),
		Vector2(-2.0, 0.7), "a runner outside the box width was slowed")


func test_box_and_corner_geometry_helpers() -> void:
	assert_almost_eq(MatchRestartGeometry.box_front_x(0.0), MatchRestartGeometry.BOX_D,
		0.001, "the left box front drifted")
	assert_almost_eq(MatchRestartGeometry.box_front_x(MatchRestartGeometry.L),
		MatchRestartGeometry.L - MatchRestartGeometry.BOX_D, 0.001, "the right box front drifted")
	assert_true(MatchRestartGeometry.box_inside(Vector2(10.0, 34.0), 0.0),
		"a point inside the left box was missed")
	assert_false(MatchRestartGeometry.box_inside(Vector2(20.0, 34.0), 0.0),
		"a point outside the left box was inside")
	assert_false(MatchRestartGeometry.box_inside(Vector2(10.0, 55.0), 0.0),
		"a point wide of the box was inside")
	var near: Vector2 = MatchRestartGeometry.corner_target("near_post", Vector2(105.0, 0.0))
	var far: Vector2 = MatchRestartGeometry.corner_target("far_post", Vector2(105.0, 0.0))
	assert_almost_eq(near.x, 99.5, 0.001, "the near-post x drifted")
	assert_lt(near.y, MatchRestartGeometry.W * 0.5, "the near post at the top corner was below goal")
	assert_gt(far.y, MatchRestartGeometry.W * 0.5, "the far post at the top corner was above goal")


func test_hold_value_reads_kind_clock_and_margin() -> void:
	var early: float = MatchRestartPace.hold_value(0.5, "throw_in", 1000.0, 1, 1.0, 5400.0)
	assert_almost_eq(early, 2.2 * 0.35, 0.001, "the throw-in hold drifted")
	var late: float = MatchRestartPace.hold_value(0.5, "throw_in", 5000.0, 1, 1.0, 5400.0)
	assert_almost_eq(late, 2.2 * 0.35 * 2.5, 0.001, "a leading side did not slow its restart")
	var chasing: float = MatchRestartPace.hold_value(0.5, "throw_in", 5000.0, -1, 1.0, 5400.0)
	assert_almost_eq(chasing, 2.2 * 0.35 * 0.5, 0.001, "a chasing side did not quicken its restart")
	assert_almost_eq(MatchRestartPace.hold_value(0.5, "kickoff", 5000.0, 1, 1.0, 5400.0),
		0.0, 0.001, "a kickoff produced a hold")
	assert_almost_eq(MatchRestartPace.hold_value(0.5, "corner", 5399.0, 1, 1.0, 5400.0),
		0.0, 0.001, "a corner hold passed the end-of-half clamp")


func test_hold_scale_and_wait_tables() -> void:
	assert_almost_eq(MatchRestartPace.hold_scale(-1, 1.0), 0.5, 0.001, "trailing scale drifted")
	assert_almost_eq(MatchRestartPace.hold_scale(0, 1.0), 1.0, 0.001, "level scale drifted")
	assert_almost_eq(MatchRestartPace.hold_scale(1, 0.0), 1.6, 0.001, "leading scale drifted")
	assert_almost_eq(MatchRestartPace.hold_scale(1, 2.0), 2.5, 0.001, "wasting scale was not clamped")
	assert_almost_eq(MatchRestartPace.wait_for("unknown"), 2.2, 0.001, "the default wait drifted")
	assert_almost_eq(MatchRestartPace.hold_kind("unknown"), 1.0, 0.001,
		"the default hold kind drifted")


func test_deliberate_floor_and_significant_restart_rules() -> void:
	assert_almost_eq(MatchRestartPace.deliberate_floor(5000.0, 1, 0.6, 4.0, 5400.0, "throw_in"),
		2.4, 0.001, "the deliberate floor drifted")
	assert_eq(MatchRestartPace.deliberate_floor(1000.0, 1, 0.6, 4.0, 5400.0, "throw_in"), 0.0,
		"an early restart had a deliberate floor")
	assert_eq(MatchRestartPace.deliberate_floor(5000.0, 0, 0.6, 4.0, 5400.0, "throw_in"), 0.0,
		"a level side had a deliberate floor")
	assert_eq(MatchRestartPace.deliberate_floor(5000.0, 1, 0.2, 4.0, 5400.0, "throw_in"), 0.0,
		"a side not wasting time had a deliberate floor")
	assert_eq(MatchRestartPace.deliberate_floor(5000.0, 1, 0.6, 4.0, 5400.0, "penalty"), 0.0,
		"a penalty had a deliberate floor")
	var added := [-1.0, -1.0, 0.0, 0.0]
	assert_true(MatchRestartPace.earns_significant_restart(1, added, "corner", 2.5, false),
		"a long corner did not earn a significant restart")
	assert_false(MatchRestartPace.earns_significant_restart(1, added, "corner", 2.3, false),
		"a short corner earned a significant restart")
	assert_false(MatchRestartPace.earns_significant_restart(1, added, "corner", 2.5, true),
		"an already credited corner earned again")
	assert_false(MatchRestartPace.earns_significant_restart(1, added, "penalty", 2.5, false),
		"a penalty earned a significant restart")
	assert_false(MatchRestartPace.earns_significant_restart(3, added, "corner", 2.5, false),
		"a period without stoppage earned a significant restart")


func test_period_limit_uses_the_board_and_half() -> void:
	assert_almost_eq(MatchRestartPace.period_limit(1, [60.0, 0.0, 0.0, 0.0], 100.0),
		2760.0, 0.001, "a shown first-half board was missed")
	assert_almost_eq(MatchRestartPace.period_limit(1, [-1.0, -1.0, 0.0, 0.0], 100.0),
		float(2700 + 99999), 0.001, "an open first-half board did not stay open")
	assert_almost_eq(MatchRestartPace.period_limit(2, [-1.0, 120.0, 0.0, 0.0], 100.0),
		5520.0, 0.001, "a second-half board was missed")
	assert_almost_eq(MatchRestartPace.period_limit(3, [-1.0, -1.0, 30.0, 0.0], 100.0),
		6330.0, 0.001, "extra time's first half drifted")
	assert_almost_eq(MatchRestartPace.period_limit(4, [-1.0, -1.0, 30.0, 15.0], 100.0),
		7215.0, 0.001, "extra time's second half drifted")
