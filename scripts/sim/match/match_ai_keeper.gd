class_name MatchAIKeeper
extends RefCounted


const GUARD_DEPTH := 0.9
const GUARD_FADE := 0.01
const GUARD_FLOOR := 0.35
const GUARD_SPAN := 2.8
const DIVE_Y_SPAN := 4.4


var brain = null
var e = null


func _init(owner: MatchAIShapes) -> void:
	brain = owner.brain
	e = owner.e


func shape(gk: Variant) -> void:
	var own: Vector2 = e.own_goal_pos(gk.team)
	var ball = e.ball
	var to_ball: Vector2 = ball.pos - own
	var dist: float = to_ball.length()
	if _dive(gk, own, ball, dist):
		return
	var depth: float = clampf(GUARD_DEPTH - dist * GUARD_FADE, GUARD_FLOOR, GUARD_DEPTH)
	var dir: Vector2 = to_ball.normalized()
	var guard: Vector2 = Vector2(own.x + dir.x * depth, own.y + dir.y * GUARD_SPAN)
	guard.y = clampf(guard.y, own.y - GUARD_SPAN, own.y + GUARD_SPAN)
	var near: float = own.x + 2.0 * float(e.attacking_dir(gk.team))
	guard.x = clampf(guard.x, minf(own.x, near), maxf(own.x, near))
	if ball.owner_id < 0 and dist < 20.0 and ball.z < 1.2:
		guard = _loose_ball(gk, ball, guard)
	elif ball.owner_id >= 0 and dist < 4.0:
		guard = _carrier(gk, own, guard)
	gk.target = guard
	gk.speed_scale = 0.92
	gk.state = "gk"


func _dive(gk: Variant, own: Vector2, ball: Variant, dist: float) -> bool:
	var toward_goal: bool = ball.vel.dot(Vector2(-float(e.attacking_dir(gk.team)), 0.0)) > 2.0
	if not toward_goal or dist >= 34.0 or ball.vel.length() <= 9.0:
		return false
	var t_cross: float = (own.x - ball.pos.x) / maxf(absf(ball.vel.x), 0.1) * signf(ball.vel.x)
	if t_cross <= 0.0 or t_cross >= 1.6:
		return false
	var y_cross: float = ball.pos.y + ball.vel.y * t_cross
	var react: float = brain.gk_react_at[gk.team]
	if react >= 0.0 and e.clock <= react:
		return false
	var stretch: float = AttrKeeper.stretch(gk)
	if gk.pos.distance_to(Vector2(own.x, y_cross)) > stretch:
		return false
	var reach_x: float = own.x + 0.55 * float(e.attacking_dir(gk.team))
	var was_diving: bool = gk.state == "gk_dive"
	gk.speed_scale = 1.0
	gk.state = "gk_dive"
	if absf(y_cross - gk.pos.y) > 1.2:
		gk.dive = Vector2(0, signf(y_cross - gk.pos.y) * 0.9)
		gk.dive_t = 0.35
	var target := Vector2(reach_x, clampf(y_cross, own.y - DIVE_Y_SPAN, own.y + DIVE_Y_SPAN))
	var gap: Vector2 = target - gk.pos
	if gap.length() > stretch:
		target = gk.pos + gap.normalized() * stretch
	if e.trace_enabled and (not was_diving or gk.target.distance_to(target) > 0.5):
		e._trace("gk_dive", {"player": gk.id, "team": gk.team, "pos": gk.pos, "target": target,
			"y_cross": y_cross, "t_cross": t_cross, "ball_vel": ball.vel})
	gk.target = target
	return true


func _loose_ball(gk: Variant, ball: Variant, guard: Vector2) -> Vector2:
	var opp = e.nearest_opponent(ball.pos, gk.team)
	var od: float = 99.0 if opp == null else opp.pos.distance_to(ball.pos)
	if od > gk.pos.distance_to(ball.pos) * 0.9:
		return ball.pos
	return guard


func _carrier(gk: Variant, own: Vector2, guard: Vector2) -> Vector2:
	var carrier = e.ball_owner()
	if carrier != null and carrier.team != gk.team:
		return carrier.pos.lerp(own, 0.35)
	return guard
