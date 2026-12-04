extends GdToolsTest


func _eng(dir0: int = 1) -> MatchEngine:
	var eng := MatchEngine.new(31)
	eng.teams[0]["dir"] = dir0
	eng.teams[1]["dir"] = -dir0
	return eng

func _flip(eng: MatchEngine) -> void:
	for t in range(2):
		eng.teams[t]["dir"] *= -1

func test_attacking_x_mirrors_the_pitch_axis() -> void:
	var eng := _eng()
	var left := Vector2(10.0, 20.0)
	var right := Vector2(eng.L - 10.0, 20.0)
	assert_almost_eq(eng.attacking_x(0, left), 10.0, 0.0001,
		"the home side lost the near touchline")
	assert_almost_eq(eng.attacking_x(1, left), eng.L - 10.0, 0.0001,
		"the away side does not mirror the pitch")
	assert_almost_eq(eng.attacking_x(0, right), eng.L - 10.0, 0.0001,
		"the near goal was read short")

func test_pitch_x_round_trips_through_attacking_x() -> void:
	for dir0 in [1, -1]:
		var eng := _eng(dir0)
		for ax in [0.0, 5.5, eng.L * 0.5, eng.L - 0.7, eng.L]:
			var world: float = eng.pitch_x(0, ax)
			assert_almost_eq(eng.attacking_x(0, Vector2(world, 0.0)), ax, 0.0001,
				"dir %d did not round-trip an attacking x of %.2f" % [dir0, ax])

func test_goal_positions_sit_on_each_sides_own_line() -> void:
	var eng := _eng()
	assert_almost_eq(eng.own_goal_pos(0).x, 0.0, 0.0001,
		"the home side does not defend the left line")
	assert_almost_eq(eng.target_goal_pos(0).x, eng.L, 0.0001,
		"the home side does not attack the right line")
	assert_almost_eq(eng.own_goal_pos(1).x, eng.L, 0.0001,
		"the away side does not defend the right line")
	assert_almost_eq(eng.target_goal_pos(1).x, 0.0, 0.0001,
		"the away side does not attack the left line")

func test_spot_and_goal_kick_mirror_at_half_time() -> void:
	var eng := _eng()
	assert_almost_eq(eng.penalty_spot_pos(0).x, eng.L - eng.PEN_D, 0.0001,
		"the spot is not a penalty distance from the goal the home side attacks")
	assert_almost_eq(eng.goal_kick_pos(0).x, 5.5, 0.0001,
		"the goal kick is not off the six-yard area")
	_flip(eng)
	assert_almost_eq(eng.penalty_spot_pos(0).x, eng.PEN_D, 0.0001,
		"the spot did not swap ends")
	assert_almost_eq(eng.goal_kick_pos(0).x, eng.L - 5.5, 0.0001,
		"the goal kick did not swap ends")
	assert_almost_eq(eng.penalty_spot_pos(0).y, eng.W * 0.5, 0.0001,
		"the spot left the centre line")

func test_defending_team_is_the_side_whose_goal_the_ball_needs() -> void:
	var eng := _eng()
	assert_eq(eng.defending_team(Vector2(1.0, 30.0)), 0,
		"a ball on the left line does not threaten the home goal")
	assert_eq(eng.defending_team(Vector2(eng.L - 1.0, 30.0)), 1,
		"a ball on the right line does not threaten the away goal")
	_flip(eng)
	assert_eq(eng.defending_team(Vector2(1.0, 30.0)), 1,
		"the sides were not re-read after the swap")
	assert_eq(eng.defending_team(Vector2(eng.L - 1.0, 30.0)), 0,
		"the sides were not re-read after the swap")

func test_to_norm_and_to_world_are_inverses() -> void:
	for dir0 in [1, -1]:
		var eng := _eng(dir0)
		var norm := Vector2(0.25, 0.4)
		var back: Vector2 = eng.to_norm(0, eng.to_world(0, norm))
		assert_almost_eq(back.x, norm.x, 0.0001,
			"dir %d lost the length when mapping back" % dir0)
		assert_almost_eq(back.y, norm.y, 0.0001,
			"dir %d lost the width when mapping back" % dir0)
		assert_almost_eq(eng.to_world(0, Vector2(0.0, 0.0)).y, 0.0, 0.0001,
			"dir %d left the own goal off the goal line" % dir0)

func test_penalty_box_is_read_from_the_defenders_own_end() -> void:
	var eng := _eng()
	var near := Vector2(eng.BOX_D - 1.0, eng.W * 0.5)
	var far := Vector2(eng.L - eng.BOX_D + 1.0, eng.W * 0.5)
	var wide := Vector2(eng.BOX_D - 1.0, eng.W * 0.5 + eng.BOX_W)
	assert_true(eng.in_penalty_box(near, 0), "the home box was not found")
	assert_false(eng.in_penalty_box(near, 1), "the away side claimed the home box")
	assert_true(eng.in_penalty_box(far, 1), "the away box was not found")
	assert_false(eng.in_penalty_box(wide, 0), "a spot wide of the box was counted inside")

func test_restarts_land_at_the_attacking_end() -> void:
	var eng := _eng()
	eng._start_restart("penalty", 0, Vector2.ZERO)
	assert_almost_eq(Vector2(eng.restart["pos"]).x, eng.L - eng.PEN_D, 0.0001,
		"the penalty was not placed at the away end")
	eng.phase = "play"
	eng._start_restart("goal_kick", 1, Vector2.ZERO)
	assert_almost_eq(Vector2(eng.restart["pos"]).x, eng.L - 5.5, 0.0001,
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
