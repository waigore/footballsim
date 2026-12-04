extends GdToolsTest


func _scene(seed_in: int) -> MatchEngine:
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.phase = "play"
	eng.possession_team = 0
	eng.ball.pos = Vector2(eng.L * 0.5, eng.W * 0.5)
	eng.ball.owner_id = -1
	eng.ball.vel = Vector2.ZERO
	return eng


func _keeper(eng: MatchEngine, team: int):
	for p in eng.players:
		if p.team == team and p.is_gk:
			return p
	return null


func _role(eng: MatchEngine, team: int, role: String):
	for p in eng.players:
		if p.team == team and p.role == role:
			return p
	return null


func _park_the_attack(eng: MatchEngine) -> void:
	for p in eng.players:
		if p.team == 1:
			p.pos = Vector2(eng.L * 0.9, eng.W * 0.5)


func test_the_keeper_comes_for_a_loose_ball_in_his_box() -> void:
	var eng := _scene(61)
	var gk = _keeper(eng, 0)
	assert_not_null(gk, "the fixture has no keeper")
	_park_the_attack(eng)
	var own: Vector2 = eng.own_goal_pos(0)
	eng.ball.pos = own + Vector2(6.0, 0.0)
	eng.brain._update_shapes()
	assert_eq(gk.state, "gk", "the keeper left his post for a ball six metres out")
	assert_almost_eq(gk.target.x, eng.ball.pos.x, 0.001,
		"the keeper did not come off his line for a loose ball")
	assert_almost_eq(gk.target.y, eng.ball.pos.y, 0.001,
		"the keeper did not shift across to a loose ball")


func test_the_keeper_dives_at_a_shot_heading_for_his_goal() -> void:
	var eng := _scene(62)
	var gk = _keeper(eng, 0)
	assert_not_null(gk, "the fixture has no keeper")
	_park_the_attack(eng)
	var own: Vector2 = eng.own_goal_pos(0)
	eng.ball.pos = own + Vector2(20.0, 0.0)
	eng.ball.vel = Vector2(-20.0, 0.0)
	eng.brain._update_shapes()
	assert_eq(gk.state, "gk_dive", "the keeper stood still as a shot came in")
	assert_almost_eq(gk.target.x, own.x + 0.55, 0.001,
		"the dive did not reach across his goal line")


func test_the_keeper_holds_his_line_until_his_reaction_expires() -> void:
	var eng := _scene(64)
	var gk = _keeper(eng, 0)
	assert_not_null(gk, "the fixture has no keeper")
	_park_the_attack(eng)
	var own: Vector2 = eng.own_goal_pos(0)
	eng.ball.pos = own + Vector2(20.0, 0.0)
	eng.ball.vel = Vector2(-20.0, 0.0)
	eng.brain.gk_react_at[0] = eng.clock + 5.0
	eng.brain._update_shapes()
	assert_ne(gk.state, "gk_dive", "the keeper dived before his reaction time")
	assert_almost_eq(gk.target.y, own.y, 4.5, "the keeper left his goal while still reading the shot")


func test_the_shape_sends_closest_man_to_press_a_loose_ball() -> void:
	var eng := _scene(63)
	var hunter = _role(eng, 1, "ST")
	assert_not_null(hunter, "the fixture has no away striker")
	var station: Vector2 = eng.to_world(1, hunter.base)
	eng.ball.pos = station + Vector2(4.0, 0.0)
	for p in eng.players:
		if p.is_gk:
			continue
		p.pos = eng.to_world(p.team, p.base)
	eng.brain._update_shapes()
	assert_eq(hunter.state, "press", "the nearest station did not close a loose ball")
	assert_lte(hunter.target.distance_to(eng.ball.pos), 1.5, "the presser ran away from the ball")


func test_a_body_outside_the_press_travel_does_not_chase() -> void:
	var eng := _scene(65)
	var hunter = _role(eng, 1, "ST")
	assert_not_null(hunter, "the fixture has no away striker")
	for p in eng.players:
		if p.is_gk:
			continue
		p.pos = eng.to_world(p.team, p.base)
	var far: Vector2 = eng.to_world(1, Vector2(0.15, 0.5))
	eng.ball.pos = far
	eng.brain._update_shapes()
	assert_ne(hunter.state, "press",
		"a striker 40 m from his station chased a ball outside his travel")
