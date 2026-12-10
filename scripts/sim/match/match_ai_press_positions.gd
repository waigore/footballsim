class_name MatchAIPressPositions
extends RefCounted


const OUTLET_MIN := 2.0
const OUTLET_MAX := 22.0
const OUTLET_GAP_MIN := 2.0
const OUTLET_GAP_MAX := 5.0
const SHADE_DEPTH := 60.0
const SHADE_LATERAL_MIN := 4.0
const SHADE_BLEND := 0.45


var e = null


func _init(owner: Variant) -> void:
	e = owner.e


func press(presser: Variant, owner: Variant) -> void:
	var target: Vector2 = owner.pos + owner.vel * 0.20
	target += (e.own_goal_pos(presser.team) - owner.pos).normalized() * 0.5
	target.x = clampf(target.x, 0.5, e.L - 0.5)
	target.y = clampf(target.y, 0.5, e.W - 0.5)
	presser.target = target
	presser.speed_scale = 1.0
	presser.state = "press"


func cut_outlet(cutter: Variant, owner: Variant, outlet: Variant) -> void:
	var target: Vector2
	if outlet != null:
		var gap: float = clampf(owner.pos.distance_to(outlet.pos) * 0.5,
			OUTLET_GAP_MIN, OUTLET_GAP_MAX)
		target = owner.pos + (outlet.pos - owner.pos).normalized() * gap
	else:
		target = owner.pos + (e.own_goal_pos(cutter.team) - owner.pos).normalized() * OUTLET_GAP_MIN
	target.x = clampf(target.x, 0.5, e.L - 0.5)
	target.y = clampf(target.y, 0.5, e.W - 0.5)
	cutter.target = target
	cutter.speed_scale = 1.0
	cutter.state = "press"


func primary_outlet(owner: Variant) -> Variant:
	if owner == null:
		return null
	var best = null
	var bd := 1e9
	for q in e.outfield_of(owner.team):
		if q.id == owner.id:
			continue
		var d: float = q.pos.distance_to(owner.pos)
		if d < OUTLET_MIN or d > OUTLET_MAX:
			continue
		if d < bd:
			bd = d
			best = q
	return best


func cover_point(t: int) -> Vector2:
	var axis: Vector2 = e.own_goal_pos(t) - e.ball.pos
	if axis.length() < 0.1:
		axis = Vector2(float(e.attacking_dir(t)), 0.0)
	return e.ball.pos + axis.normalized() * MatchAIBlock.COVER_BEHIND


func cover(second: Variant, t: int, plan: Dictionary) -> Vector2:
	var carrier = e.ball_owner()
	var row: Dictionary = row(t)
	if _cover_shading(t, plan) and carrier != null:
		var outlet = _lateral_outlet(t, carrier)
		if outlet != null:
			var spot: Vector2 = e.ball.pos.lerp(outlet.pos, SHADE_BLEND)
			if spot.distance_to(carrier.pos) < MatchAIBlock.COVER_MIN_CLEARANCE:
				var dir: Vector2 = spot - carrier.pos
				if dir.length() < 0.1:
					dir = e.own_goal_pos(carrier.team) - carrier.pos
				spot = carrier.pos + dir.normalized() * MatchAIBlock.COVER_MIN_CLEARANCE
			second.target = spot
			second.speed_scale = 0.95
			second.state = "cover"
			row["shading"] = true
			e.shape_pass["teams"][t] = row
			return spot
	row["shading"] = false
	e.shape_pass["teams"][t] = row
	var axis: Vector2 = e.own_goal_pos(t) - e.ball.pos
	if axis.length() < 0.1:
		axis = Vector2(float(e.attacking_dir(t)), 0.0)
	axis = axis.normalized()
	var ball_depth: float = float(plan.get("ball_depth",
		e.attacking_x(t, e.ball.pos)))
	var held: float = float(plan.get("held", 0.0))
	var depth: float = maxf(ball_depth - MatchAIBlock.COVER_BEHIND,
		held - MatchAIBlock.COVER_LINE_SLACK)
	depth = clampf(depth, ball_depth - MatchAIBlock.COVER_MAX_BEHIND,
		ball_depth - MatchAIBlock.COVER_MIN_BEHIND)
	var spot_cover: Vector2 = e.ball.pos + axis * (ball_depth - depth)
	if carrier != null and spot_cover.distance_to(carrier.pos) < MatchAIBlock.COVER_MIN_CLEARANCE:
		spot_cover = carrier.pos + axis * MatchAIBlock.COVER_MIN_CLEARANCE
	second.target = spot_cover
	second.speed_scale = 0.95
	second.state = "cover"
	return spot_cover


func row(t: int) -> Dictionary:
	if not e.shape_pass is Dictionary:
		e.shape_pass = {"teams": {}}
	var teams: Dictionary = e.shape_pass.get("teams", {})
	if not teams.has(t):
		teams[t] = {"pressers": [], "cover": -1, "cover_pos": Vector2.ZERO, "shading": false}
	e.shape_pass["teams"] = teams
	return teams[t]


func _cover_shading(t: int, plan: Dictionary) -> bool:
	var style: Dictionary = e.style_of(t)
	var press := float(style.get("press", 0.5))
	var trig := str(style.get("press_trigger", "standard"))
	var depth: float = float(plan.get("ball_depth", 0.0))
	var shade := (press > 0.65 or trig == "high") and depth > SHADE_DEPTH
	if MarkingConstraints.enabled:
		MarkingConstraints.audit("press", {"style": style, "ball_depth": depth,
			"shading": shade})
	return shade


func _lateral_outlet(t: int, carrier: Variant) -> Variant:
	var best = null
	var best_score := 0.0
	for q in e.outfield_of(carrier.team):
		if q.id == carrier.id:
			continue
		var lateral: float = absf(q.pos.y - carrier.pos.y)
		if lateral < SHADE_LATERAL_MIN:
			continue
		var ahead: float = e.attacking_x(carrier.team, q.pos) \
			- e.attacking_x(carrier.team, carrier.pos)
		if ahead < -4.0:
			continue
		var score: float = lateral + ahead * 0.5
		if score > best_score:
			best_score = score
			best = q
	return best
