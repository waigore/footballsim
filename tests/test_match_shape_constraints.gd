extends GdToolsTest


func before_all() -> void:
	MatchShapeConstraints.assert_on_breach = false
	MatchShapeConstraints.enabled = true
	MatchShapeConstraints.clear()
	MatchMovementConstraints.assert_on_breach = false
	MatchMovementConstraints.enabled = true
	MatchMovementConstraints.clear()


func after_all() -> void:
	MatchShapeConstraints.enabled = false
	MatchShapeConstraints.assert_on_breach = false
	MatchShapeConstraints.clear()
	MatchMovementConstraints.enabled = false
	MatchMovementConstraints.assert_on_breach = false
	MatchMovementConstraints.clear()


func _engine(seed_in: int) -> MatchEngine:
	MatchShapeConstraints.clear()
	MatchMovementConstraints.clear()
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
		var held: float = MatchAIBlock.held_depth(
			{"line": line, "press": 0.5, "press_trigger": "standard"}, 52.5)
		assert_almost_eq(held, MatchShapeConstraints.publish_held(line), 0.0001,
			"line %.2f broke the published table" % line)
	var deep: float = MatchAIBlock.held_depth({"line": 0.0}, 52.5)
	var high: float = MatchAIBlock.held_depth({"line": 1.0}, 52.5)
	assert_almost_eq(deep, 8.0, 0.5, "line 0 should hold about 8 m")
	assert_almost_eq(high, 42.0, 0.5, "line 1 should hold about 42 m")


func test_a_higher_line_never_holds_lower() -> void:
	var previous := -1.0
	for step in range(0, 21):
		var line: float = float(step) / 20.0
		var held: float = MatchAIBlock.held_depth({"line": line}, 52.5)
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
	assert_eq(MatchPressBudget.of(low, 60.0, true), 1,
		"a low press spent a second presser on a trigger")
	assert_eq(MatchPressBudget.of(mid, 60.0, false), 1,
		"a medium press spent two with no trigger")
	assert_eq(MatchPressBudget.of(mid, 60.0, true), 2,
		"a medium press did not rise to two on a trigger")
	assert_eq(MatchPressBudget.of(high, 60.0, false), 2,
		"a high press stayed at one presser")
	assert_eq(MatchPressBudget.of(high, 20.0, false), 1,
		"a high press swarmed two in its own third")
	assert_eq(MatchPressBudget.of(trigger, 60.0, false), 2,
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
	var plan := MatchAIBlock.plan(eng, 1)
	assert_almost_eq(float(plan["held"]), float(plan["ball_depth"]) - 4.0, 0.01,
		"a ball in the defensive third did not floor the held line 4 m behind it")
	assert_gte(float(plan["ball_depth"]) - float(plan["held"]), 3.0,
		"the held line sat level with or ahead of a ball in the defensive third")


func test_the_box_is_the_only_collapse() -> void:
	var eng := _engine(9006)
	eng.ball.pos = eng.to_world(1, Vector2(0.10, 0.5))
	var plan := MatchAIBlock.plan(eng, 1)
	assert_true(bool(plan["in_box"]), "a ball 10.5 m out read as outside the box")
	var outside := _engine(9007)
	outside.ball.pos = outside.to_world(1, Vector2(0.30, 0.5))
	assert_false(bool(MatchAIBlock.plan(outside, 1)["in_box"]),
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
	var held: float = float(MatchAIBlock.plan(eng, 1)["held"])
	var back = _backs(eng, 1)[0]
	assert_not_null(back, "the fixture fielded no back")
	back.mark_id = carrier.id
	carrier.pos = eng.to_world(1, Vector2(0.85, 0.5))
	eng.brain._update_shapes()
	var depth: float = eng.attacking_x(1, back.target)
	assert_lte(absf(depth - held), MatchAIBlock.BACK_BAND + 0.01,
		"a marked back was sent %.2f m off the line by his man" % absf(depth - held))


func _rest(eng: MatchEngine, t: int, role: String) -> Vector2:
	var p = null
	for q in eng.players:
		if q.team == t and q.role == role:
			p = q
			break
	assert_not_null(p, "team %d has no %s" % [t, role])
	var defender: int = 1 - t
	var plan: Dictionary = MatchAIBlock.plan(eng, t)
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
	var plan := MatchAIBlock.plan(eng, 1)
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
	assert_gte(spot.distance_to(carrier.pos), MatchAIBlock.COVER_MIN_CLEARANCE - 0.01,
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


func _json_object(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func test_every_tiered_shape_plant_is_driven_and_caught() -> void:
	var clean: Dictionary = MatchShapeConstraints.from_overrides(
		{"kind": "line", "pairs": [[0.25, 16.5], [0.5, 25.0], [0.75, 33.5]]})
	assert_true(MatchShapeConstraints.line_breaches(clean["line_pairs"]).is_empty(),
		"the published table flagged as a breach")
	var driven: Array = []
	for raw in _json_object("data/match_shape_plants.json").get("plants", []):
		var plant: Dictionary = raw
		driven.append(str(plant.get("name", "")))
		var record: Dictionary = MatchShapeConstraints.from_overrides(
			TestPlants.overrides(plant))
		var tripped: Array = _ids(MatchShapeConstraints.audit_record(record))
		if bool(plant.get("miss", false)):
			assert_true(tripped.is_empty(),
				"the control plant %s was caught: %s"
				% [str(plant.get("name", "")), JSON.stringify(tripped)])
			continue
		for raw_id in TestPlants.expected(plant):
			assert_true(tripped.has(str(raw_id)),
				"plant %s slipped past %s: %s"
				% [str(plant.get("name", "")), str(raw_id), JSON.stringify(tripped)])
	assert_gte(driven.size(), 5, "the shape corpus lost its plants")


func test_override_builders_cover_each_kind_and_unknown() -> void:
	var line: Dictionary = MatchShapeOverrides.build(
		{"kind": "line", "pairs": [[0.25, 16.5]]})
	assert_eq((line.get("line_pairs", []) as Array).size(), 1,
		"line overrides dropped their pairs")
	var press: Dictionary = MatchShapeOverrides.build(
		{"kind": "press", "near": 2, "budget": 1})
	assert_eq(int((press["teams"][0] as Dictionary).get("presser", -1)), 100,
		"press overrides lost the lead presser")
	var cover: Dictionary = MatchShapeOverrides.build(
		{"kind": "cover", "behind": 8.0, "lateral": 1.0})
	assert_eq(int((cover["teams"][0] as Dictionary).get("cover", -1)), 101,
		"cover overrides lost the cover body")
	var flat: Dictionary = MatchShapeOverrides.build(
		{"kind": "flat", "depths": [24.0, 25.0, 26.0]})
	assert_eq(((flat["teams"][0] as Dictionary).get("bodies", []) as Array).size(), 3,
		"flat overrides dropped the back line")
	var goalside: Dictionary = MatchShapeOverrides.build(
		{"kind": "goalside", "held": 20.0, "ball_depth": 30.0})
	assert_true((goalside["teams"] as Dictionary).has(0),
		"goalside overrides lost team 0")
	var unknown: Dictionary = MatchShapeOverrides.build({"kind": "nope"})
	assert_true((unknown.get("line_pairs", []) as Array).is_empty(),
		"an unknown kind still planted pairs")
	assert_true((unknown.get("teams", {}) as Dictionary).is_empty(),
		"an unknown kind still planted teams")


func test_breach_helpers_skip_and_trip_the_edges() -> void:
	assert_true(MatchShapeBreaches.line_breaches(["bad", [0.5], 3]).is_empty(),
		"malformed line pairs were treated as breaches")
	assert_true(MatchShapeBreaches.press_breaches(false, false, 9).is_empty(),
		"an unowned ball still drew a press breach")
	assert_true(MatchShapeBreaches.press_breaches(true, true, 9).is_empty(),
		"a box ball still drew a press breach")
	assert_true(MatchShapeBreaches.cover_breaches({"cover": -1}).is_empty(),
		"a missing cover still breached")
	assert_true(MatchShapeBreaches.cover_breaches({"cover": 1, "in_box": true}).is_empty(),
		"a box cover still breached")
	var shaded: Array = MatchShapeBreaches.cover_breaches({
		"cover": 1, "in_box": false, "shading": true,
		"ball_pos": Vector2.ZERO, "axis": Vector2.LEFT,
		"cover_pos": Vector2(8.0, 6.0), "carrier_pos": Vector2(20.0, 0.0),
	})
	assert_true(shaded.is_empty(),
		"a shading cover still tripped axis rules: %s" % JSON.stringify(shaded))
	var deep: Array = MatchShapeBreaches.cover_breaches({
		"cover": 1, "in_box": false, "shading": false,
		"ball_pos": Vector2.ZERO, "axis": Vector2.LEFT,
		"cover_pos": Vector2(20.0, 0.0), "carrier_pos": Vector2(40.0, 0.0),
	})
	assert_false(deep.is_empty(), "a cover 20 m behind the ball slipped")
	assert_true(MatchShapeBreaches.flat_breaches([], 25.0, false).is_empty(),
		"an empty back line still breached")
	assert_true(MatchShapeBreaches.flat_breaches([25.0], 25.0, true).is_empty(),
		"a box collapse still tripped the flat line")
	assert_true(MatchShapeBreaches.goalside_breaches(true, 20.0, 10.0).is_empty(),
		"a box ball still tripped goalside")
	assert_true(MatchShapeBreaches.goalside_breaches(false, 40.0, 10.0).is_empty(),
		"a midfield ball still tripped goalside")
	assert_true(MatchShapeBreaches.goalside_breaches(false, 10.0, 5.0).is_empty(),
		"a ball inside the box depth still tripped goalside")
	assert_true(MatchShapeBreaches.team({"attacking": true, "owned": true,
		"in_box": false, "held": 10.0, "ball_depth": 20.0, "bodies": []}).is_empty(),
		"an attacking side still ran the defensive shape checks")
	assert_eq(MatchShapeBreaches.near_count({"carrier_pos": Vector2.ZERO,
		"bodies": ["bad", {"state": "shape"}, {"state": "press",
			"target": Vector2(9.0, 0.0)}]}), 0,
		"far or non-press bodies still counted toward the swarm")
	assert_eq(MatchShapeBreaches.near_count({"carrier_pos": Vector2.ZERO,
		"bodies": [{"state": "press", "target": Vector2(1.0, 0.0)}]}), 1,
		"a near presser was ignored")
	var depths: Array = MatchShapeBreaches.back_depths({
		"cover": 3, "pressers": [2],
		"bodies": ["bad", {"id": 1, "role": "CM", "state": "shape", "depth": 20.0},
			{"id": 2, "role": "CB", "state": "shape", "depth": 21.0},
			{"id": 3, "role": "CB", "state": "shape", "depth": 22.0},
			{"id": 4, "role": "CB", "state": "run", "depth": 23.0},
			{"id": 5, "role": "CB", "state": "shape", "depth": 24.0}],
	})
	assert_eq(depths, [24.0],
		"back_depths kept exempt or non-back bodies: %s" % str(depths))


func test_the_movement_registry_reads_ten_predicates() -> void:
	var counts := MatchMovementConstraints.registry_counts()
	assert_eq(int(counts["total"]), 10, "the registry should hold ten predicates")
	assert_eq(int(counts["checked"]), 4, "four hard predicates carry a tier")
	assert_eq(int(counts["deferred"]), 6, "six band predicates are deferred")
	assert_eq(MatchMovementConstraints.checked_ids().size(), 4,
		"four predicates run at the oracle")


func test_every_formation_clusters_into_lines() -> void:
	for formation in Formations.FORMATIONS.keys():
		var eng := _engine(4301)
		MatchManagerTactics.apply(eng.manager, 0, {"formation": str(formation)}, "test")
		var groups: Array = MatchMovementConstraints.line_groups(_base_xs(eng, 0))
		assert_gte(groups.size(), 2,
			"%s collapsed into one formation line" % formation)
		var total := 0
		for group in groups:
			assert_gte((group as Array).size(), 1,
				"%s formed an empty line" % formation)
			total += (group as Array).size()
		assert_eq(total, 10, "%s clustered %d outfielders, not 10" % [formation, total])


func _base_xs(eng: MatchEngine, t: int) -> Array:
	var out: Array = []
	for p in eng.players:
		if p.team == t and not p.is_gk and not p.sent_off:
			out.append(float(p.base.x))
	return out


func test_a_clean_movement_shape_reports_nothing() -> void:
	var eng := _engine(4302)
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			p.pos = eng.to_world(0, Vector2(0.5, p.base.y))
	eng.ball.pos = eng.to_world(0, Vector2(0.5, 0.5))
	eng.brain._update_shapes()
	var report := MatchMovementConstraints.audit(eng, "open")
	assert_true(bool(report.get("ok", false)),
		"a clean open-play shape reported %s" % JSON.stringify(_ids(report)))
	assert_eq(int(report["total"]), 10, "the report dropped the registry total")


func test_every_tiered_movement_plant_is_driven_and_caught() -> void:
	var driven: Array = []
	for raw in _json_object("data/match_movement_plants.json").get("plants", []):
		var plant: Dictionary = raw
		driven.append(str(plant.get("name", "")))
		var record: Dictionary = MatchMovementConstraints.from_overrides(
			TestPlants.overrides(plant))
		var tripped: Array = _ids(MatchMovementConstraints.audit_record(record))
		if bool(plant.get("miss", false)):
			assert_true(tripped.is_empty(),
				"the control plant %s was caught: %s"
				% [str(plant.get("name", "")), JSON.stringify(tripped)])
			continue
		for raw_id in TestPlants.expected(plant):
			assert_true(tripped.has(str(raw_id)),
				"plant %s slipped past %s: %s"
				% [str(plant.get("name", "")), str(raw_id), JSON.stringify(tripped)])


func test_every_tiered_movement_corpus_plant_is_driven_here() -> void:
	var tiers: Dictionary = {}
	for row in _json_object("data/match_movement_constraints.json").get("predicates", []):
		var predicate: Dictionary = row
		tiers[str(predicate.get("id", ""))] = predicate.get("tiers", [])
	var driven: Array = []
	for raw in _json_object("data/match_movement_plants.json").get("plants", []):
		driven.append(str((raw as Dictionary).get("name", "")))
	var missing: Array = []
	for raw in _json_object("data/match_movement_plants.json").get("plants", []):
		var plant: Dictionary = raw
		if bool(plant.get("miss", false)):
			continue
		for raw_id in plant.get("expected", []):
			var owned: Array = tiers.get(str(raw_id), [])
			var name := str(plant.get("name", ""))
			if (owned.has("A") or owned.has("B")) and not driven.has(name) and not missing.has(name):
				missing.append(name)
	assert_true(missing.is_empty(),
		"tier A/B plants this oracle never drives: %s" % JSON.stringify(missing))


func test_a_disabled_movement_oracle_costs_nothing() -> void:
	MatchMovementConstraints.enabled = false
	var eng := _engine(4303)
	var report := MatchMovementConstraints.audit(eng, "open")
	assert_true(bool(report.get("skipped", false)), "a disabled oracle still ran")
	MatchMovementConstraints.enabled = true


func _outfield(eng: MatchEngine, t: int) -> Array:
	var out: Array = []
	for p in eng.players:
		if p.team == t and not p.is_gk and not p.sent_off:
			out.append(p)
	return out


func _line_mean_depth(eng: MatchEngine, t: int, line: int) -> float:
	var plan: Dictionary = MatchAIBlock.plan(eng, t)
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
		var plan: Dictionary = MatchAIBlock.plan(eng, 1)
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
