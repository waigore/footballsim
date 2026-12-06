extends GdToolsTest


func _engine(seed_in: int) -> MatchEngine:
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.verbose = false
	eng.phase = "play"
	eng.ball.owner_id = -1
	eng.ball.vel = Vector2.ZERO
	eng.possession_team = 0
	return eng


func _park(eng: MatchEngine, t: int, depth: float) -> void:
	for p in eng.players:
		if p.team == t:
			p.pos = eng.to_world(t, Vector2(depth / eng.L, p.base.y))


func _outfield(eng: MatchEngine, t: int) -> Array:
	var out: Array = []
	for p in eng.players:
		if p.team == t and not p.is_gk and not p.sent_off:
			out.append(p)
	return out


func _line_mean_depth(eng: MatchEngine, t: int, line: int) -> float:
	var plan: Dictionary = MatchAIDefence.plan(eng, t)
	var line_of: Dictionary = plan.get("line_of", {})
	var total := 0.0
	var count := 0
	for p in _outfield(eng, t):
		if int(line_of.get(int(p.id), 1)) == line:
			total += eng.attacking_x(t, p.target)
			count += 1
	return total / maxf(1.0, count)


func test_the_block_anchors_vertically_between_lines() -> void:
	for formation in ["4-2-3-1", "4-3-3", "4-4-2", "3-5-2"]:
		var eng := _engine(8101)
		MatchManagerTactics.apply(eng.manager, 0, {"formation": formation}, "test")
		_park(eng, 0, 55.0)
		eng.ball.pos = eng.to_world(0, Vector2(0.55, 0.5))
		eng.brain._update_shapes()
		var back: float = _line_mean_depth(eng, 1, 0)
		var mid: float = _line_mean_depth(eng, 1, 1)
		var front: float = _line_mean_depth(eng, 1, 2)
		assert_gte(mid, back, "%s did not put the midfield line ahead of the back line" % formation)
		assert_gte(front, mid, "%s did not put the front line ahead of midfield" % formation)


func test_the_block_shifts_laterally_toward_the_ball() -> void:
	var eng := _engine(8102)
	var left_y := 0.0
	var right_y := 0.0
	for wy in [10.0, 30.0, 58.0]:
		eng.ball.pos = eng.to_world(0, Vector2(0.55, wy / eng.W))
		eng.brain._update_shapes()
		var mean_y := 0.0
		var n := 0
		for p in _outfield(eng, 1):
			if str(p.state) == "press" or str(p.state) == "cover":
				continue
			mean_y += p.target.y
			n += 1
		mean_y /= maxf(1.0, n)
		if wy < 34.0:
			left_y = mean_y
		elif wy > 34.0:
			right_y = mean_y
	assert_gt(right_y, left_y,
		"a right-flank ball did not shift the block right of a left-flank ball (%.1f vs %.1f)"
		% [right_y, left_y])


func test_the_block_compresses_its_width_out_of_possession() -> void:
	var eng := _engine(8103)
	var base_ys: Array = []
	for p in _outfield(eng, 1):
		base_ys.append(p.base.y)
	base_ys.sort()
	var base_span: float = (float(base_ys[base_ys.size() - 1]) - float(base_ys[0])) * eng.W
	eng.ball.pos = eng.to_world(0, Vector2(0.55, 0.5))
	eng.brain._update_shapes()
	var ys: Array = []
	for p in _outfield(eng, 1):
		if str(p.state) == "press" or str(p.state) == "cover":
			continue
		ys.append(p.target.y)
	ys.sort()
	var span: float = float(ys[ys.size() - 1]) - float(ys[0])
	assert_lte(span, base_span * 0.85,
		"the out-of-possession block did not compress (%.1f vs base %.1f)" % [span, base_span])


func test_the_weak_side_tucks_in() -> void:
	var eng := _engine(8104)
	eng.ball.pos = eng.to_world(0, Vector2(0.55, 0.9))
	eng.brain._update_shapes()
	var ball_side_gap := 0.0
	var weak_gap := 0.0
	for p in _outfield(eng, 1):
		if str(p.state) == "press" or str(p.state) == "cover":
			continue
		if absf(p.base.y - 0.5) < 0.15:
			continue
		if signf(p.base.y - 0.5) == signf(eng.ball.pos.y - 34.0):
			ball_side_gap = maxf(ball_side_gap, absf(p.target.y - 34.0))
		else:
			weak_gap = maxf(weak_gap, absf(p.target.y - 34.0))
	assert_gt(ball_side_gap, weak_gap,
		"the weak side did not tuck in (ball-side %.1f vs weak %.1f)"
		% [ball_side_gap, weak_gap])


func test_the_presser_sticks_instead_of_ping_ponging() -> void:
	var eng := _engine(8105)
	var carrier = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			carrier = p
			break
	carrier.pos = eng.to_world(0, Vector2(0.55, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	var switches := 0
	var previous := -1
	for i in range(80):
		eng.clock += 0.11
		eng.brain._update_shapes()
		var current := -1
		for p in eng.players:
			if p.team == 1 and str(p.state) == "press":
				current = int(p.id)
				break
		if previous >= 0 and current >= 0 and current != previous:
			switches += 1
		previous = current
	assert_lte(switches, 2, "the presser switched %d times over nine seconds" % switches)


func test_a_completed_pass_hands_pressure_to_the_new_carrier() -> void:
	var eng := _engine(8115)
	var carrier = null
	var mate = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			if carrier == null:
				carrier = p
			elif mate == null:
				mate = p
	carrier.pos = eng.to_world(0, Vector2(0.52, 0.5))
	mate.pos = eng.to_world(0, Vector2(0.66, 0.7))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.clock += 0.11
	eng.brain._update_shapes()
	var first := int((eng.pressing[1] as Dictionary).get("id", -1))
	assert_gte(first, 0, "nobody pressed the first carrier")
	eng.ball.pos = mate.pos
	eng.ball.owner_id = mate.id
	eng.clock += 0.11
	eng.brain._update_shapes()
	var state: Dictionary = eng.pressing[1]
	assert_eq(int(state.get("carrier", -1)), int(mate.id),
		"pressure did not hand off to the new carrier's presser")
	for p in eng.players:
		if p.team == 1 and str(p.state) == "press":
			assert_lte(p.pos.distance_to(mate.pos), p.pos.distance_to(carrier.pos) + 4.0,
				"the press chase the old carrier's lane, not the new one")


func test_the_hysteresis_hands_off_to_a_clearly_closer_body() -> void:
	var eng := _engine(8116)
	var carrier = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			carrier = p
			break
	carrier.pos = eng.to_world(0, Vector2(0.52, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	var defence: Array = []
	for p in eng.players:
		if p.team == 1 and not p.is_gk and not p.sent_off:
			defence.append(p)
	var near = defence[0]
	var far = defence[1]
	near.pos = carrier.pos + Vector2(2.5, 0.0)
	far.pos = carrier.pos + Vector2(13.0, 0.0)
	eng.pressing[1] = {"id": int(far.id), "since": eng.clock - 5.0, "carrier": int(carrier.id)}
	eng.clock += 0.11
	eng.brain._update_shapes()
	var held_id := int((eng.pressing[1] as Dictionary).get("id", -1))
	var held = eng.by_id.get(held_id, null)
	assert_not_null(held, "the press handed off to nobody")
	assert_lt(held.pos.distance_to(carrier.pos), far.pos.distance_to(carrier.pos) - 3.0,
		"a clearly closer defender did not take over the press")


func test_wingbacks_join_the_midfield_line_outside_the_defensive_third() -> void:
	for formation in ["3-5-2", "3-4-3"]:
		var eng := _engine(8106)
		MatchManagerTactics.apply(eng.manager, 1, {"formation": formation}, "test")
		_park(eng, 0, 60.0)
		eng.ball.pos = eng.to_world(0, Vector2(0.60, 0.5))
		eng.brain._update_shapes()
		var plan: Dictionary = MatchAIDefence.plan(eng, 1)
		var line_of: Dictionary = plan.get("line_of", {})
		var wing_line := -1
		for p in _outfield(eng, 1):
			if p.role in ["RB", "LB"]:
				wing_line = int(line_of.get(int(p.id), -1))
				break
		assert_gte(wing_line, 1, "%s wing-backs sat on the back line, not midfield" % formation)


func test_the_back_four_stays_flat() -> void:
	var eng := _engine(8107)
	_park(eng, 0, 45.0)
	eng.ball.pos = eng.to_world(0, Vector2(0.55, 0.5))
	eng.brain._update_shapes()
	var depths: Array = []
	for p in _outfield(eng, 1):
		if AttrRoles.is_defender(p.role) and str(p.state) != "press" and str(p.state) != "cover" \
				and p.mark_id < 0:
			depths.append(eng.attacking_x(1, p.target))
	depths.sort()
	if depths.size() >= 2:
		assert_lte(float(depths[depths.size() - 1]) - float(depths[0]), 6.0,
			"the back four spread %.1f m" % (float(depths[depths.size() - 1]) - float(depths[0])))
