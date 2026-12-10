class_name MatchAIBlock
extends RefCounted


const FIELD_LENGTH := 105.0
const FIELD_WIDTH := 68.0
const BOX_DEPTH := 16.5
const BOX_WIDTH := 40.32

const LINE_BASE := MatchMovementParams.LINE_BASE
const LINE_PER := MatchMovementParams.LINE_PER
const LINE_MIN := MatchMovementParams.LINE_MIN
const LINE_MAX := MatchMovementParams.LINE_MAX
const FOLLOW_PER := MatchMovementParams.FOLLOW_PER
const FOLLOW_PIVOT := MatchMovementParams.FOLLOW_PIVOT
const FOLLOW_CAP := MatchMovementParams.FOLLOW_CAP
const FLOOR_BEHIND := MatchMovementParams.FLOOR_BEHIND
const BACK_SPREAD_PER := MatchMovementParams.BACK_SPREAD_PER
const BACK_SPREAD_CAP := MatchMovementParams.BACK_SPREAD_CAP
const BACK_BAND := MatchMovementParams.BACK_BAND

const PRESS_TRAVEL_BASE := MatchMovementParams.PRESS_TRAVEL_BASE
const PRESS_TRAVEL_PER := MatchMovementParams.PRESS_TRAVEL_PER
const PRESS_TRIGGER_BONUS := MatchMovementParams.PRESS_TRIGGER_BONUS
const PRESS_TRAVEL_SLACK := MatchMovementParams.PRESS_TRAVEL_SLACK
const PRESS_REACH_TIME := MatchMovementParams.PRESS_REACH_TIME
const PRESS_THIRD := MatchMovementParams.PRESS_THIRD

const COVER_BEHIND := MatchMovementParams.COVER_BEHIND
const COVER_MIN_BEHIND := MatchMovementParams.COVER_MIN_BEHIND
const COVER_MAX_BEHIND := MatchMovementParams.COVER_MAX_BEHIND
const COVER_LINE_SLACK := MatchMovementParams.COVER_LINE_SLACK
const COVER_MIN_CLEARANCE := MatchMovementParams.COVER_MIN_CLEARANCE

const OUT_GOAL_DEV := MatchMovementParams.OUT_GOAL_DEV
const OUT_GOAL_SPREAD := MatchMovementParams.OUT_GOAL_SPREAD
const OUT_BOX_SPREAD_BACK := MatchMovementParams.OUT_BOX_SPREAD_BACK
const OUT_BOX_SPREAD_OTHER := MatchMovementParams.OUT_BOX_SPREAD_OTHER
const OUT_BOX_DEPTH_BACK := MatchMovementParams.OUT_BOX_DEPTH_BACK
const OUT_BOX_DEPTH_OTHER := MatchMovementParams.OUT_BOX_DEPTH_OTHER
const OUT_BOX_DEPTH_MIN := MatchMovementParams.OUT_BOX_DEPTH_MIN
const OUT_BOX_DEPTH_MAX := MatchMovementParams.OUT_BOX_DEPTH_MAX
const OUT_BOX_PULL_MARGIN := MatchMovementParams.OUT_BOX_PULL_MARGIN

const LINE_CLUSTER_GAP := MatchMovementParams.LINE_CLUSTER_GAP
const LOW_BLOCK_DEPTH := MatchMovementParams.LOW_BLOCK_DEPTH
const HIGH_BLOCK_DEPTH := MatchMovementParams.HIGH_BLOCK_DEPTH
const MID_GAP_LOW := MatchMovementParams.MID_GAP_LOW
const MID_GAP_HIGH := MatchMovementParams.MID_GAP_HIGH
const FRONT_GAP_LOW := MatchMovementParams.FRONT_GAP_LOW
const FRONT_GAP_HIGH := MatchMovementParams.FRONT_GAP_HIGH
const BLOCK_LATERAL_SHIFT := MatchMovementParams.BLOCK_LATERAL_SHIFT
const BLOCK_OOP_WIDTH := MatchMovementParams.BLOCK_OOP_WIDTH
const BLOCK_WEAK_TUCK := MatchMovementParams.BLOCK_WEAK_TUCK
const WEAK_OFFSET_DROP := MatchMovementParams.WEAK_OFFSET_DROP
const BALL_SIDE_LIFT := MatchMovementParams.BALL_SIDE_LIFT


static func held_depth(style: Dictionary, ball_depth: float) -> float:
	var held := LINE_BASE + LINE_PER * float(style.get("line", 0.5))
	held += clampf(FOLLOW_PER * (ball_depth - FOLLOW_PIVOT), -FOLLOW_CAP, FOLLOW_CAP)
	held = minf(held, ball_depth - FLOOR_BEHIND)
	return clampf(held, LINE_MIN, LINE_MAX)


static func back_depth(style: Dictionary, ball_depth: float, base_x: float,
		mean_base_x: float) -> float:
	var spread := clampf(BACK_SPREAD_PER * (base_x - mean_base_x) * FIELD_LENGTH,
		-BACK_SPREAD_CAP, BACK_SPREAD_CAP)
	return clampf(held_depth(style, ball_depth) + spread, LINE_MIN, LINE_MAX)


static func press_travel(style: Dictionary) -> float:
	var travel := PRESS_TRAVEL_BASE + PRESS_TRAVEL_PER * float(style.get("press", 0.5))
	if str(style.get("press_trigger", "standard")) == "high":
		travel += PRESS_TRIGGER_BONUS
	return travel


static func in_box(engine: RefCounted, t: int, pos: Vector2) -> bool:
	var depth: float = engine.attacking_x(t, pos)
	if depth <= BOX_DEPTH and absf(pos.y - FIELD_WIDTH * 0.5) <= BOX_WIDTH * 0.5:
		return true
	return depth <= 6.0


static func plan(engine: RefCounted, t: int) -> Dictionary:
	var style: Dictionary = engine.style_of(t)
	var ball_depth: float = engine.attacking_x(t, engine.ball.pos)
	var mean_x := 0.0
	var count := 0
	for p in engine.outfield_of(t):
		if not AttrRoles.is_defender(p.role):
			continue
		mean_x += p.base.x
		count += 1
	if count > 0:
		mean_x /= float(count)
	var held := held_depth(style, ball_depth)
	var trigger := MatchPressBudget.triggered(engine, t)
	var budget: int = MatchPressBudget.of(style, ball_depth, trigger)
	var travel := press_travel(style)
	if MarkingConstraints.enabled:
		MarkingConstraints.audit("press", {"style": style, "ball_depth": ball_depth,
			"travel": travel, "budget": budget, "triggered": trigger})
	return {"held": held, "mean_base_x": mean_x,
		"travel": travel, "ball_depth": ball_depth,
		"in_box": in_box(engine, t, engine.ball.pos),
		"budget": budget,
		"line_of": formation_lines(engine, t),
		"depths": block_depths(ball_depth, held),
		"ball_norm": engine.to_norm(t, engine.ball.pos)}


static func formation_lines(engine: RefCounted, t: int) -> Dictionary:
	var rows: Array = []
	for p in engine.outfield_of(t):
		rows.append([float(p.base.x), int(p.id)])
	rows.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var groups: Array = []
	var current: Array = []
	for raw in rows:
		var row: Array = raw
		if current.is_empty() \
				or float(row[0]) - float((current[current.size() - 1] as Array)[0]) <= LINE_CLUSTER_GAP:
			current.append(row)
			continue
		groups.append(current)
		current = [row]
	if not current.is_empty():
		groups.append(current)
	var line_of: Dictionary = {}
	var last: int = groups.size() - 1
	for index in groups.size():
		var line: int = 0
		if last == 1:
			line = index
		elif index > 0:
			line = 2 if index >= last else 1
		for raw in groups[index]:
			line_of[int((raw as Array)[1])] = line
	return line_of


static func block_depths(ball_depth: float, held: float) -> Array:
	var phase: float = clampf((ball_depth - LOW_BLOCK_DEPTH)
		/ (HIGH_BLOCK_DEPTH - LOW_BLOCK_DEPTH), 0.0, 1.0)
	var mid_gap: float = lerpf(MID_GAP_LOW, MID_GAP_HIGH, phase)
	var front_gap: float = lerpf(FRONT_GAP_LOW, FRONT_GAP_HIGH, phase)
	var mid: float = held + mid_gap
	return [held, mid, mid + front_gap]


static func block_target(engine: RefCounted, p: Variant, plan: Dictionary) -> Vector2:
	var line_of: Dictionary = plan.get("line_of", {})
	var depths: Array = plan.get("depths", [])
	var bn: Vector2 = plan.get("ball_norm", Vector2(0.5, 0.5))
	var idx: int = clampi(int(line_of.get(int(p.id), 1)), 0, depths.size() - 1)
	var depth: float = float(depths[idx])
	var off: float = float(p.base.y) - 0.5
	var ball_side: float = signf(bn.y - 0.5)
	var side: float = signf(off)
	var width: float = BLOCK_OOP_WIDTH
	if side != 0.0 and side != ball_side:
		width *= 1.0 - BLOCK_WEAK_TUCK
	var y: float = 0.5 + off * width + (bn.y - 0.5) * BLOCK_LATERAL_SHIFT
	if absf(off) > 0.12:
		if side == ball_side:
			depth += BALL_SIDE_LIFT
		else:
			depth -= WEAK_OFFSET_DROP
	return engine.to_world(p.team,
		Vector2(clampf(depth / engine.L, 0.035, 0.96), clampf(y, 0.04, 0.96)))


static func hold_line(engine: RefCounted, p: Variant, target: Vector2,
		plan: Dictionary) -> Vector2:
	var held: float = float(plan.get("held", 0.0))
	var depth: float = engine.attacking_x(p.team, target)
	return at_depth(engine, p.team, target, clampf(depth, held - BACK_BAND, held + BACK_BAND))


static func at_depth(engine: RefCounted, t: int, pos: Vector2, depth: float) -> Vector2:
	var out := pos
	out.x = engine.pitch_x(t, depth)
	return out


static func box_pull(engine: RefCounted, own: Vector2, target: Vector2) -> Vector2:
	var dist_to_own: float = engine.ball.pos.distance_to(own)
	if target.distance_to(own) > dist_to_own + OUT_BOX_PULL_MARGIN:
		return own + (target - own).normalized() * (dist_to_own + OUT_BOX_PULL_MARGIN)
	return target
