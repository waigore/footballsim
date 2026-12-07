class_name MatchShapeBreaches
extends RefCounted


const ID_LINE := "C-SHAPE-01"
const ID_PRESS := "C-SHAPE-02"
const ID_COVER := "C-SHAPE-03"
const ID_FLAT := "C-SHAPE-04"
const ID_GOALSIDE := "C-SHAPE-05"

const FIELD_LENGTH := 105.0
const FIELD_WIDTH := 68.0
const HALF_WAY := 52.5
const BOX_DEPTH := 16.5
const DEFENSIVE_THIRD := 35.0

const LINE_BASE := 8.0
const LINE_PER := 34.0
const LINE_MIN := 2.0
const LINE_MAX := 45.0
const LINE_STEP_MIN := 7.0
const LINE_STEP_MAX := 10.0
const LINE_TOLERANCE := 0.25
const PRESS_LIMIT := 2
const PRESS_RADIUS := 2.0
const COVER_MIN_BEHIND := 2.0
const COVER_MAX_BEHIND := 12.0
const COVER_AXIS_SLACK := 1.0
const COVER_CARRIER_CLEARANCE := 2.0
const FLAT_BAND := 3.0
const GOALSIDE_MIN := 3.0


static func publish_held(line: float) -> float:
	return clampf(LINE_BASE + LINE_PER * line, LINE_MIN, LINE_MAX)


static func line_breaches(pairs: Array) -> Array:
	var found: Array = []
	var previous: Variant = null
	for raw in pairs:
		if not raw is Array or (raw as Array).size() < 2:
			continue
		var line: float = float((raw as Array)[0])
		var held: float = float((raw as Array)[1])
		var expected: float = publish_held(line)
		if absf(held - expected) > LINE_TOLERANCE:
			found.append(ConstraintDomain.breach(ID_LINE,
				"line %.2f held %.2f m, the table says %.2f"
				% [line, held, expected]))
		if previous != null:
			var step: float = held - float(previous)
			if step < LINE_STEP_MIN or step > LINE_STEP_MAX:
				found.append(ConstraintDomain.breach(ID_LINE,
					"a line step moved %.2f m, outside %.0f..%.0f"
					% [step, LINE_STEP_MIN, LINE_STEP_MAX]))
		previous = held
	return found


static func press_breaches(owned: bool, in_box: bool, near_count: int,
		budget: int = 1) -> Array:
	if not owned or in_box:
		return []
	var allowed: int = clampi(budget, 1, PRESS_LIMIT)
	if near_count > allowed:
		return [ConstraintDomain.breach(ID_PRESS,
			"%d defenders targeted the carrier, not %d"
			% [near_count, allowed])]
	return []


static func cover_breaches(body: Dictionary) -> Array:
	if int(body.get("cover", -1)) < 0 or bool(body.get("in_box", false)):
		return []
	var ball: Vector2 = body.get("ball_pos", Vector2.ZERO)
	var axis: Vector2 = body.get("axis", Vector2.LEFT)
	var cover: Vector2 = body.get("cover_pos", ball)
	var carrier: Vector2 = body.get("carrier_pos", ball)
	var shading: bool = bool(body.get("shading", false))
	var offset: Vector2 = cover - ball
	var behind: float = offset.dot(axis)
	var lateral: float = absf(offset.dot(Vector2(-axis.y, axis.x)))
	var found: Array = []
	if not shading:
		if behind < COVER_MIN_BEHIND or behind > COVER_MAX_BEHIND:
			found.append(ConstraintDomain.breach(ID_COVER,
				"the cover stood %.2f m behind the ball, not %.0f..%.0f"
				% [behind, COVER_MIN_BEHIND, COVER_MAX_BEHIND]))
		if lateral > COVER_AXIS_SLACK:
			found.append(ConstraintDomain.breach(ID_COVER,
				"the cover stood %.2f m off the ball-to-goal line" % lateral))
	if cover.distance_to(carrier) < COVER_CARRIER_CLEARANCE:
		found.append(ConstraintDomain.breach(ID_COVER,
			"the cover stood on the carrier's toes"))
	return found


static func flat_breaches(depths: Array, held: float, in_box: bool) -> Array:
	if in_box or depths.is_empty():
		return []
	var found: Array = []
	var low := 1.0e9
	var high := -1.0e9
	for raw in depths:
		var depth: float = float(raw)
		low = minf(low, depth)
		high = maxf(high, depth)
		if absf(depth - held) > FLAT_BAND:
			found.append(ConstraintDomain.breach(ID_FLAT,
				"a back held %.2f m, %.2f m off the line"
				% [depth, absf(depth - held)]))
	if high - low > FLAT_BAND * 2.0:
		found.append(ConstraintDomain.breach(ID_FLAT,
			"the back line spread %.2f m, wider than %.0f"
			% [high - low, FLAT_BAND * 2.0]))
	return found


static func goalside_breaches(in_box: bool, ball_depth: float, held: float) -> Array:
	if in_box or ball_depth > DEFENSIVE_THIRD or ball_depth <= BOX_DEPTH:
		return []
	if ball_depth - held < GOALSIDE_MIN:
		return [ConstraintDomain.breach(ID_GOALSIDE,
			"the line held %.2f m with the ball at %.2f m, ahead of the %.0f m floor"
			% [held, ball_depth, GOALSIDE_MIN])]
	return []


static func team(body: Dictionary) -> Array:
	if bool(body.get("attacking", false)):
		return []
	var found: Array = []
	var in_box: bool = bool(body.get("in_box", false))
	var owned: bool = bool(body.get("owned", false))
	var held: float = float(body.get("held", 0.0))
	var ball_depth: float = float(body.get("ball_depth", 0.0))
	var budget: int = int(body.get("budget", 1))
	found.append_array(press_breaches(owned, in_box, near_count(body), budget))
	found.append_array(cover_breaches(body))
	found.append_array(flat_breaches(back_depths(body), held, in_box))
	found.append_array(goalside_breaches(in_box, ball_depth, held))
	return found


static func near_count(body: Dictionary) -> int:
	var carrier: Vector2 = body.get("carrier_pos", Vector2.ZERO)
	var count := 0
	for raw in body.get("bodies", []):
		if not raw is Dictionary:
			continue
		var item: Dictionary = raw
		if str(item.get("state", "")) != "press":
			continue
		var target: Vector2 = item.get("target", Vector2.ZERO)
		if target.distance_to(carrier) <= PRESS_RADIUS:
			count += 1
	return count


static func back_depths(body: Dictionary) -> Array:
	var out: Array = []
	var exempt: Array = body.get("pressers", []).duplicate()
	exempt.append(int(body.get("cover", -1)))
	for raw in body.get("bodies", []):
		if not raw is Dictionary:
			continue
		var item: Dictionary = raw
		if not AttrRoles.is_defender(str(item.get("role", ""))):
			continue
		var raw_id: int = int(item.get("id", -1))
		if exempt.has(raw_id):
			continue
		if str(item.get("state", "")) == "run":
			continue
		out.append(float(item.get("depth", 0.0)))
	return out
