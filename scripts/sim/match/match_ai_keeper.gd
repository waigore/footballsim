class_name MatchAIKeeper
extends RefCounted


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
	var depth: float = clampf(5.0 - dist * 0.065, 1.2, 4.0)
	var guard: Vector2 = own + to_ball.normalized() * depth
	guard.y = clampf(guard.y, own.y - 2.8, own.y + 2.8)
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
	var reach_x: float = own.x + 0.55 * float(e.attacking_dir(gk.team))
	gk.speed_scale = 1.0
	gk.state = "gk_dive"
	if absf(y_cross - gk.pos.y) > 1.2:
		gk.dive = Vector2(0, signf(y_cross - gk.pos.y) * 0.9)
		gk.dive_t = 0.35
	gk.target = Vector2(reach_x, clampf(y_cross, own.y - 4.4, own.y + 4.4))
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
