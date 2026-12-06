extends GdToolsTest


func before_all() -> void:
	MatchShapeConstraints.assert_on_breach = false
	MatchShapeConstraints.enabled = true
	MatchShapeConstraints.clear()


func after_all() -> void:
	MatchShapeConstraints.enabled = false
	MatchShapeConstraints.assert_on_breach = false
	MatchShapeConstraints.clear()


func _engine(seed_in: int) -> MatchEngine:
	MatchShapeConstraints.clear()
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.verbose = false
	eng.phase = "play"
	eng.ball.owner_id = -1
	eng.ball.vel = Vector2.ZERO
	eng.possession_team = 0
	return eng


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _backs(eng: MatchEngine, t: int) -> Array:
	var out: Array = []
	for p in eng.players:
		if p.team == t and not p.sent_off and not p.is_gk and AttrRoles.is_defender(p.role):
			out.append(p)
	return out


func _style(eng: MatchEngine, t: int, patch: Dictionary) -> void:
	var style: Dictionary = eng.live_style[t].duplicate(true)
	for key in patch.keys():
		style[key] = patch[key]
	eng.live_style[t] = style


func _park(eng: MatchEngine, t: int, depth: float) -> void:
	for p in eng.players:
		if p.team == t:
			p.pos = eng.to_world(t, Vector2(depth / eng.L, p.base.y))


func test_the_registry_reads_five_predicates() -> void:
	var counts := MatchShapeConstraints.registry_counts()
	assert_eq(int(counts["total"]), 5, "the registry should hold five predicates")
	assert_eq(int(counts["checked"]), 5, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(MatchShapeConstraints.checked_ids().size(), 5, "five predicates run at the oracle")


func test_line_holds_the_published_table() -> void:
	for line in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var held: float = MatchAIDefence.held_depth(
			{"line": line, "press": 0.5, "press_trigger": "standard"}, 52.5)
		assert_almost_eq(held, MatchShapeConstraints.publish_held(line), 0.0001,
			"line %.2f broke the published table" % line)
	var deep: float = MatchAIDefence.held_depth({"line": 0.0}, 52.5)
	var high: float = MatchAIDefence.held_depth({"line": 1.0}, 52.5)
	assert_almost_eq(deep, 8.0, 0.5, "line 0 should hold about 8 m")
	assert_almost_eq(high, 42.0, 0.5, "line 1 should hold about 42 m")


func test_a_higher_line_never_holds_lower() -> void:
	var previous := -1.0
	for step in range(0, 21):
		var line: float = float(step) / 20.0
		var held: float = MatchAIDefence.held_depth({"line": line}, 52.5)
		assert_true(held >= previous - 0.0001,
			"line %.2f held %.2f m, below the previous %.2f" % [line, held, previous])
		previous = held


func test_the_line_is_flat_between_its_widest_bodies() -> void:
	var eng := _engine(9001)
	_park(eng, 0, 40.0)
	eng.ball.pos = eng.to_world(0, Vector2(0.55, 0.5))
	eng.brain._update_shapes()
	var backs := _backs(eng, 1)
	assert_true(backs.size() >= 4, "the fixture did not field a back four")
	var depths: Array = []
	for p in backs:
		depths.append(eng.attacking_x(1, p.target))
	depths.sort()
	assert_lte(float(depths[depths.size() - 1]) - float(depths[0]), 6.0,
		"the back line spread wider than a 6 m band: %s" % str(depths))
	assert_false(_ids(MatchShapeConstraints.audit(eng, "shape")).has(
		MatchShapeConstraints.ID_FLAT), "the flat-line oracle tripped on a clean shape")


func test_one_body_presses_an_owned_ball_outside_the_box() -> void:
	var eng := _engine(9002)
	var carrier = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			carrier = p
			break
	assert_not_null(carrier, "the fixture had no attacking body")
	carrier.pos = eng.to_world(1, Vector2(0.60, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	eng.brain._update_shapes()
	var report := MatchShapeConstraints.audit(eng, "shape")
	assert_false(_ids(report).has(MatchShapeConstraints.ID_PRESS),
		"an owned ball drew a swarm: %s" % JSON.stringify(_ids(report)))
	var near := 0
	for p in eng.players:
		if p.team != 1 or p.is_gk or p.sent_off:
			continue
		if str(p.state) == "press":
			near += 1
	assert_lte(near, 1, "%d defenders pressed one carrier" % near)


func test_an_owned_ball_in_the_box_still_draws_a_cover() -> void:
	var eng := _engine(9012)
	var carrier = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			carrier = p
			break
	assert_not_null(carrier, "the fixture had no attacking body")
	carrier.pos = eng.to_world(1, Vector2(0.11, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	eng.brain._update_shapes()
	var pressers := 0
	var covers := 0
	for p in eng.players:
		if p.team != 1 or p.is_gk or p.sent_off:
			continue
		if str(p.state) == "press":
			pressers += 1
		if str(p.state) == "cover":
			covers += 1
	assert_eq(pressers, 1, "the box carrier drew %d pressers" % pressers)
	assert_eq(covers, 1, "the box carrier drew %d covers" % covers)


func test_the_press_budget_reads_style_trigger_and_zone() -> void:
	var low := {"press": 0.2, "press_trigger": "standard"}
	var mid := {"press": 0.5, "press_trigger": "standard"}
	var high := {"press": 0.8, "press_trigger": "standard"}
	var trigger := {"press": 0.5, "press_trigger": "high"}
	assert_eq(MatchAIPressing.press_budget(low, 60.0, true), 1,
		"a low press spent a second presser on a trigger")
	assert_eq(MatchAIPressing.press_budget(mid, 60.0, false), 1,
		"a medium press spent two with no trigger")
	assert_eq(MatchAIPressing.press_budget(mid, 60.0, true), 2,
		"a medium press did not rise to two on a trigger")
	assert_eq(MatchAIPressing.press_budget(high, 60.0, false), 2,
		"a high press stayed at one presser")
	assert_eq(MatchAIPressing.press_budget(high, 20.0, false), 1,
		"a high press swarmed two in its own third")
	assert_eq(MatchAIPressing.press_budget(trigger, 60.0, false), 2,
		"a high trigger stayed at one presser")


func test_a_high_press_fields_a_second_presser_and_cover_outside_the_box() -> void:
	var eng := _engine(9023)
	var carrier = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			carrier = p
			break
	assert_not_null(carrier, "the fixture had no attacking body")
	carrier.pos = eng.to_world(1, Vector2(0.62, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	eng.live_style[1] = {"line": 0.6, "press": 0.9, "press_trigger": "high",
		"width": 0.5, "possession": 0.5, "marking": "zonal"}
	eng.brain._update_shapes()
	var pressers := 0
	var covers := 0
	for p in eng.players:
		if p.team != 1 or p.is_gk or p.sent_off:
			continue
		if str(p.state) == "press":
			pressers += 1
		if str(p.state) == "cover":
			covers += 1
	assert_eq(pressers, 2, "a high press fielded %d pressers, not two" % pressers)
	assert_eq(covers, 1, "a high press fielded %d covers, not one" % covers)
	var report := MatchShapeConstraints.audit(eng, "shape")
	assert_false(_ids(report).has(MatchShapeConstraints.ID_PRESS),
		"a high press tripped the anti-swarm cap: %s" % JSON.stringify(_ids(report)))


func test_a_high_press_never_swarms_a_third_body() -> void:
	var eng := _engine(9024)
	var carrier = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			carrier = p
			break
	carrier.pos = eng.to_world(1, Vector2(0.55, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	eng.live_style[1] = {"line": 0.7, "press": 1.0, "press_trigger": "high",
		"width": 0.5, "possession": 0.5, "marking": "zonal"}
	eng.brain._update_shapes()
	var pressers := 0
	for p in eng.players:
		if p.team == 1 and not p.is_gk and not p.sent_off and str(p.state) == "press":
			pressers += 1
	assert_lte(pressers, 2, "a max press fielded %d bodies, above the anti-swarm cap" % pressers)


func test_centre_backs_do_not_press_high() -> void:
	var eng := _engine(9003)
	eng.brain._update_shapes()
	for p in _backs(eng, 1):
		if MatchAIDefence.is_centre_back(p):
			assert_ne(str(p.state), "press",
				"a centre-back chased the ball in the final third")


func test_the_cover_stands_goal_side_of_the_ball() -> void:
	var eng := _engine(9004)
	var carrier = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			carrier = p
			break
	assert_not_null(carrier, "the fixture had no attacking body")
	carrier.pos = eng.to_world(0, Vector2(0.62, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	eng.live_style[1] = {"line": 0.5, "press": 0.5, "press_trigger": "standard",
		"width": 0.5, "possession": 0.5, "marking": "zonal"}
	eng.brain._update_shapes()
	var own: Vector2 = eng.own_goal_pos(1)
	var axis: Vector2 = (own - eng.ball.pos).normalized()
	var found := false
	for p in eng.players:
		if p.team != 1 or p.is_gk or p.sent_off or str(p.state) != "cover":
			continue
		found = true
		var offset: Vector2 = p.target - eng.ball.pos
		var behind: float = offset.dot(axis)
		assert_true(behind >= 1.0 and behind <= 13.0,
			"the cover stood %.2f m goal-side of the ball" % behind)
		assert_gte(p.target.distance_to(carrier.pos), 1.5,
			"the cover stood on the carrier's toes")
	assert_true(found, "nobody covered the owned carrier")


func test_the_line_stays_goal_side_of_a_deep_ball() -> void:
	var eng := _engine(9005)
	eng.ball.pos = eng.to_world(1, Vector2(0.20, 0.5))
	var plan := MatchAIDefence.plan(eng, 1)
	assert_almost_eq(float(plan["held"]), float(plan["ball_depth"]) - 4.0, 0.01,
		"a ball in the defensive third did not floor the held line 4 m behind it")
	assert_gte(float(plan["ball_depth"]) - float(plan["held"]), 3.0,
		"the held line sat level with or ahead of a ball in the defensive third")


func test_the_box_is_the_only_collapse() -> void:
	var eng := _engine(9006)
	eng.ball.pos = eng.to_world(1, Vector2(0.10, 0.5))
	var plan := MatchAIDefence.plan(eng, 1)
	assert_true(bool(plan["in_box"]), "a ball 10.5 m out read as outside the box")
	var outside := _engine(9007)
	outside.ball.pos = outside.to_world(1, Vector2(0.30, 0.5))
	assert_false(bool(MatchAIDefence.plan(outside, 1)["in_box"]),
		"a ball 31.5 m out read as inside the box")


func test_a_marked_back_is_clamped_to_the_line() -> void:
	var eng := _engine(9008)
	eng.live_style[1] = {"line": 0.5, "press": 0.5, "press_trigger": "standard",
		"width": 0.5, "possession": 0.5, "marking": "zonal"}
	var carrier = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			carrier = p
			break
	carrier.pos = eng.to_world(1, Vector2(0.62, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	var held: float = float(MatchAIDefence.plan(eng, 1)["held"])
	var back = _backs(eng, 1)[0]
	assert_not_null(back, "the fixture fielded no back")
	back.mark_id = carrier.id
	carrier.pos = eng.to_world(1, Vector2(0.85, 0.5))
	eng.brain._update_shapes()
	var depth: float = eng.attacking_x(1, back.target)
	assert_lte(absf(depth - held), MatchAIDefence.MARK_BAND + 0.01,
		"a marked back was sent %.2f m off the line by his man" % absf(depth - held))


func _rest(eng: MatchEngine, t: int, role: String) -> Vector2:
	var p = null
	for q in eng.players:
		if q.team == t and q.role == role:
			p = q
			break
	assert_not_null(p, "team %d has no %s" % [t, role])
	var defender: int = 1 - t
	var plan: Dictionary = MatchAIDefence.plan(eng, t)
	return eng.brain.shapes._rest_target(p, eng.ball, defender, plan)


func test_a_higher_line_pushes_midfield_higher_not_deeper() -> void:
	for t in [0, 1]:
		var eng := _engine(9013)
		eng.possession_team = 1 - t
		var lows: Array = []
		var highs: Array = []
		for line in [0.0, 0.5, 1.0]:
			var style: Dictionary = eng.live_style[t].duplicate(true)
			style["line"] = line
			eng.live_style[t] = style
			lows.append(eng.attacking_x(t, _rest(eng, t, "RDM")))
			highs.append(eng.attacking_x(t, _rest(eng, t, "ST")))
		assert_gt(float(highs[1]), float(highs[0]),
			"team %d midfield dropped when line rose 0.0 -> 0.5" % t)
		assert_gt(float(highs[2]), float(highs[1]),
			"team %d midfield dropped when line rose 0.5 -> 1.0" % t)
		assert_gt(float(lows[1]), float(lows[0]),
			"team %d holders dropped when line rose" % t)


func test_holding_midfielders_stay_ahead_of_the_back_line() -> void:
	for t in [0, 1]:
		var eng := _engine(9014)
		eng.possession_team = 1 - t
		for line in [0.0, 0.25, 0.5, 0.75, 1.0]:
			var style: Dictionary = eng.live_style[t].duplicate(true)
			style["line"] = line
			eng.live_style[t] = style
			var back: float = eng.attacking_x(t, _rest(eng, t, "RCB"))
			var hold: float = eng.attacking_x(t, _rest(eng, t, "RDM"))
			assert_gte(hold, back,
				"team %d at line %.2f targeted a holder %.1f m behind the back line"
				% [t, line, back - hold])


func test_the_block_shifts_toward_the_ball_side() -> void:
	for t in [0, 1]:
		for role in ["RCB", "RDM"]:
			var eng := _engine(9015)
			eng.possession_team = 1 - t
			eng.ball.pos = eng.to_world(t, Vector2(0.5, 0.5))
			var middle: float = _rest(eng, t, role).y
			eng.ball.pos = eng.to_world(t, Vector2(0.5, 0.9))
			var right: float = _rest(eng, t, role).y
			eng.ball.pos = eng.to_world(t, Vector2(0.5, 0.1))
			var left: float = _rest(eng, t, role).y
			assert_gt(right, middle,
				"team %d %s shifted away from a right-flank ball" % [t, role])
			assert_lt(left, middle,
				"team %d %s shifted away from a left-flank ball" % [t, role])


func test_the_press_and_cover_targets_stay_on_the_pitch() -> void:
	var eng := _engine(9016)
	var carrier = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			carrier = p
			break
	assert_not_null(carrier, "the fixture had no attacking body")
	carrier.pos = eng.to_world(1, Vector2(0.99, 0.01))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	var backs: Array = _backs(eng, 1)
	assert_gte(backs.size(), 2, "the fixture fielded fewer than two backs")
	var plan := MatchAIDefence.plan(eng, 1)
	var positions := MatchAIPressPositions.new(eng.brain.shapes.pressing)
	var presser = backs[0]
	positions.press(presser, carrier)
	assert_eq(str(presser.state), "press", "the presser was not sent to press")
	assert_between(presser.target.x, 0.5, eng.L - 0.5,
		"the press target left the pitch in x")
	assert_between(presser.target.y, 0.5, eng.W - 0.5,
		"the press target left the pitch in y")
	var cover = backs[1]
	var spot: Vector2 = positions.cover(cover, 1, plan)
	assert_eq(str(cover.state), "cover", "the cover was not sent to cover")
	assert_between(spot.x, 0.5, eng.L - 0.5, "the cover spot left the pitch in x")
	assert_between(spot.y, 0.5, eng.W - 0.5, "the cover spot left the pitch in y")
	assert_gte(spot.distance_to(carrier.pos), MatchAIDefence.COVER_MIN_CLEARANCE - 0.01,
		"the cover spot sat on the carrier")


func test_the_outlet_only_offers_a_pass_in_range() -> void:
	var eng := _engine(9017)
	var carrier = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			carrier = p
			break
	assert_not_null(carrier, "the fixture had no attacking body")
	carrier.pos = eng.to_world(1, Vector2(0.5, 0.5))
	eng.ball.pos = carrier.pos
	for p in eng.players:
		if p.team == 0 and p != carrier:
			p.pos = carrier.pos + Vector2(40.0, 0.0)
	var positions := MatchAIPressPositions.new(eng.brain.shapes.pressing)
	assert_null(positions.primary_outlet(carrier),
		"a teammate 40 m away counted as a pass outlet")
	assert_null(positions.primary_outlet(null),
		"a loose ball still named a pass outlet")


func test_a_clean_shape_reports_nothing() -> void:
	var eng := _engine(9009)
	_park(eng, 0, 45.0)
	eng.brain._update_shapes()
	var report := MatchShapeConstraints.audit(eng, "shape")
	assert_true(bool(report.get("ok", false)),
		"a clean shape reported %s" % JSON.stringify(_ids(report)))
	assert_eq(int(report["total"]), 5, "the report dropped the registry total")
