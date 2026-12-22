extends GdToolsTest


class QueryStub:
	var ball: MatchBall = null
	var players: Array = []
	var dirs: Array = [1, -1]

	func _init(ball_in: MatchBall) -> void:
		ball = ball_in

	func attacking_dir(t: int) -> int:
		return int(dirs[t])


func _player(pos: Vector2, spd: float = 7.0, stamina: float = 0.8,
		role: String = "CB", team: int = 0) -> MatchPlayer:
	var p := MatchPlayer.new()
	p.pos = pos
	p.spd_max = spd
	p.stamina = stamina
	p.role = role
	p.team = team
	return p


func _walk_reach(pos: Vector2, spd_max: float, stamina: float,
		ball_pos: Vector2, ball_vel: Vector2) -> float:
	var bp := ball_pos
	var bv := ball_vel
	var spd: float = spd_max * (0.72 + 0.28 * stamina)
	var t := 0.0
	while t < 3.6:
		if pos.distance_to(bp) <= spd * t + 1.35:
			return t
		bp += bv * 0.12
		var dec: float = 0.95 + 0.055 * bv.length()
		bv = bv.move_toward(Vector2.ZERO, dec * 0.12)
		t += 0.12
	return 9.0


func _walk_intercept(pos: Vector2, spd_max: float, stamina: float,
		ball_pos: Vector2, ball_vel: Vector2) -> Vector2:
	var bp := ball_pos
	var bv := ball_vel
	var spd: float = spd_max * (0.72 + 0.28 * stamina)
	var t := 0.0
	var last := bp
	while t < 3.6:
		last = bp
		if pos.distance_to(bp) <= spd * t + 1.35:
			return bp
		bp += bv * 0.12
		var dec: float = 0.95 + 0.055 * bv.length()
		bv = bv.move_toward(Vector2.ZERO, dec * 0.12)
		t += 0.12
	return last


func _in_flight_players(ball_pos: Vector2) -> Array:
	return [
		_player(ball_pos + Vector2(4.0, 0.0)),
		_player(ball_pos + Vector2(-8.0, 6.0), 6.4, 0.9),
		_player(ball_pos + Vector2(2.0, -12.0), 8.2, 0.5),
		_player(Vector2(10.0, 10.0), 7.5, 1.0),
		_player(Vector2(95.0, 60.0), 5.8, 0.4),
	]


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
	assert_almost_eq(MatchPitchSheet.penalty_spot_pos(1).x, MatchPitchSheet.L - MatchPitchSheet.PEN_D,
		0.0001, "the penalty was not placed at the away end")
	assert_almost_eq(MatchPitchSheet.goal_kick_pos(-1).x, MatchPitchSheet.L - 5.5, 0.0001,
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
	var ball := MatchBall.new()
	ball.pos = Vector2(MatchPitchSheet.L * 0.55, MatchPitchSheet.W * 0.5)
	ball.vel = Vector2(12.0, 2.5)
	var pq := PitchQueries.new(QueryStub.new(ball))
	var path: Dictionary = pq.ball_trajectory()
	assert_gt((path["points"] as PackedVector2Array).size(), 20,
		"the path had fewer than the 30 samples a 3.6s walk holds")
	for p in _in_flight_players(ball.pos):
		var walk := _walk_reach(p.pos, p.spd_max, p.stamina, ball.pos, ball.vel)
		assert_eq(pq.reach_time_on(p, path), walk,
			"the shared path changed %s's reach time" % str(p.pos))
		assert_eq(MatchPitchSheet.reach_time(p.pos, p.spd_max, p.stamina, path), walk,
			"the pitch sheet changed %s's reach time" % str(p.pos))


func test_shared_path_answers_the_same_intercept_point() -> void:
	var ball := MatchBall.new()
	ball.pos = Vector2(MatchPitchSheet.L * 0.55, MatchPitchSheet.W * 0.5)
	ball.vel = Vector2(12.0, 2.5)
	var pq := PitchQueries.new(QueryStub.new(ball))
	var path: Dictionary = pq.ball_trajectory()
	for p in _in_flight_players(ball.pos):
		var walk := _walk_intercept(p.pos, p.spd_max, p.stamina, ball.pos, ball.vel)
		assert_eq(pq.intercept_on(p, path), walk,
			"the shared path moved %s's intercept point" % str(p.pos))
		assert_eq(MatchPitchSheet.intercept_point(p.pos, p.spd_max, p.stamina, path, ball.pos),
			walk, "the pitch sheet moved %s's intercept point" % str(p.pos))


func test_a_still_ball_is_reachable_by_the_man_standing_on_it() -> void:
	var p := _player(Vector2(52.75, 34.0), 7.0, 1.0)
	var ball := MatchBall.new()
	ball.pos = p.pos + Vector2(0.4, 0.0)
	var path := MatchPitchSheet.ball_path(ball.pos, Vector2.ZERO)
	assert_eq(MatchPitchSheet.reach_time(p.pos, p.spd_max, p.stamina, path), 0.0,
		"a body next to a still ball is not credited with being there now")
	assert_eq(MatchPitchSheet.intercept_point(p.pos, p.spd_max, p.stamina, path, ball.pos),
		ball.pos, "a still ball's intercept point is not where it sits")


func test_a_ball_far_beyond_the_horizon_is_unreachable() -> void:
	var p := _player(Vector2(52.75, 34.0), 7.0, 1.0)
	var ball := MatchBall.new()
	ball.pos = p.pos + Vector2(60.0, 0.0)
	var path := MatchPitchSheet.ball_path(ball.pos, Vector2.ZERO)
	assert_eq(MatchPitchSheet.reach_time(p.pos, p.spd_max, p.stamina, path),
		MatchPitchSheet.UNREACHABLE,
		"a ball 60 m away was reported reachable inside 3.6 s")


func test_the_wrappers_still_answer_the_per_player_walk() -> void:
	var ball := MatchBall.new()
	ball.pos = Vector2(MatchPitchSheet.L * 0.55, MatchPitchSheet.W * 0.5)
	ball.vel = Vector2(12.0, 2.5)
	var pq := PitchQueries.new(QueryStub.new(ball))
	for p in _in_flight_players(ball.pos):
		assert_eq(pq.ball_reach_time(p),
			_walk_reach(p.pos, p.spd_max, p.stamina, ball.pos, ball.vel),
			"ball_reach_time no longer matches the walk it replaced for %s" % str(p.pos))
		assert_eq(pq.intercept_point(p),
			_walk_intercept(p.pos, p.spd_max, p.stamina, ball.pos, ball.vel),
			"intercept_point no longer matches the walk it replaced for %s" % str(p.pos))


func _defensive_players() -> Array:
	var home_back := _player(Vector2(20.0, 34.0), 7.0, 0.8, "CB", 0)
	var home_wide := _player(Vector2(28.0, 34.0), 7.0, 0.8, "RB", 0)
	var home_mid := _player(Vector2(5.0, 34.0), 7.0, 0.8, "CM", 0)
	var home_gk := _player(Vector2(2.0, 34.0), 6.0, 0.9, "GK", 0)
	home_gk.is_gk = true
	var home_off := _player(Vector2(1.0, 34.0), 7.0, 0.8, "CB", 0)
	home_off.sent_off = true
	var away_back := _player(Vector2(85.0, 34.0), 7.0, 0.8, "CB", 1)
	var away_deep := _player(Vector2(95.0, 34.0), 7.0, 0.8, "RCB", 1)
	return [home_back, home_wide, home_mid, home_gk, home_off, away_back, away_deep]


func test_the_defensive_line_is_the_deepest_outfield_back() -> void:
	var players: Array = _defensive_players()
	assert_eq(MatchPitchSheet.defensive_line(players, 0, 1), Vector2(20.0, 34.0),
		"the home line is not its deepest back")
	assert_eq(MatchPitchSheet.defensive_line(players, 0, -1), Vector2(28.0, 34.0),
		"the home line was not re-read after the swap")
	assert_eq(MatchPitchSheet.defensive_line(players, 1, -1), Vector2(95.0, 34.0),
		"the away line is not its deepest back")
	assert_eq(MatchPitchSheet.defensive_line(players, 1, 1), Vector2(85.0, 34.0),
		"the away line was not re-read after the swap")


func test_the_defensive_line_is_shared_within_one_shape_pass() -> void:
	var players: Array = _defensive_players()
	var shared: Vector2 = MatchPitchSheet.defensive_line(players, 0, 1)
	for p in players:
		if p.team != 0 or p.sent_off or p.is_gk or not AttrRoles.is_defender(p.role):
			continue
		assert_eq(MatchPitchSheet.defensive_line(players, 0, 1), shared,
			"the line moved between two backs of the same side inside one pass")


func test_the_line_follows_the_bodies_rather_than_a_stale_read() -> void:
	var back_a := _player(Vector2(80.0, 34.0), 7.0, 0.8, "CB", 1)
	var back_b := _player(Vector2(82.0, 34.0), 7.0, 0.8, "RB", 1)
	var players: Array = [back_a, back_b]
	var before := MatchPitchSheet.defensive_line(players, 1, -1)
	back_a.pos = Vector2(95.0, 34.0)
	var after := MatchPitchSheet.defensive_line(players, 1, -1)
	assert_eq(after, back_a.pos, "the line did not follow the back four that moved")
	assert_true(after != before,
		"the line was answered from a stale read rather than the bodies on the pitch")


func test_the_live_defensive_line_wrapper_delegates_to_the_sheet() -> void:
	var players: Array = _defensive_players()
	var pq := PitchQueries.new(QueryStub.new(MatchBall.new()))
	pq.e.players = players
	assert_eq(pq.defensive_line(0), MatchPitchSheet.defensive_line(players, 0, 1),
		"the live home defensive line diverged from the sheet")
	assert_eq(pq.defensive_line(1), MatchPitchSheet.defensive_line(players, 1, -1),
		"the live away defensive line diverged from the sheet")
	assert_eq(pq.defensive_line(0), Vector2(20.0, 34.0),
		"the live home line is not its deepest back")
	assert_eq(pq.defensive_line(1), Vector2(95.0, 34.0),
		"the live away line is not its deepest back")


func test_the_pitch_renderer_reads_the_shared_goal_depth() -> void:
	assert_almost_eq(MatchPitchSheet.GOAL_D, 2.1, 0.0001, "the canonical goal depth moved")
	assert_almost_eq(PitchPaint.GOAL_D, MatchPitchSheet.GOAL_D, 0.0001,
		"the pitch renderer reads another goal depth")
