class_name MatchAIAttack
extends RefCounted


var e = null
var pq = null


func _init(owner: MatchAIShapes) -> void:
	e = owner.e
	pq = owner.pq


func shape(p: Variant, fallback: Vector2) -> Vector2:
	var ball = e.ball
	var ax: float = e.attacking_x(p.team, ball.pos)
	var my_ax: float = e.attacking_x(p.team, p.pos)
	var target := fallback
	if e.push_of(p) >= 0.7 and ax > e.L * 0.48:
		target = _runner(p, target, my_ax)
	var owner = e.ball_owner()
	if owner != null and owner.team == p.team and owner.id != p.id \
			and p.pos.distance_to(owner.pos) < 16.0 and e.push_of(p) > 0.2:
		target = _support(p, target)
	if p.role in ["RW", "LW"] and absf(ball.pos.y - 34.0) < 12.0:
		target = _wide(p, target)
	if e.push_of(p) >= 0.6:
		target = _cap_at_offside(p, target, ball)
	return target


func _runner(p: Variant, target: Vector2, my_ax: float) -> Vector2:
	var line: float = pq.offside_line(p.team)
	var run_x: float = line - e.rng.randf_range(0.4, 2.4)
	if my_ax >= run_x:
		return target
	var world_y: float = p.pos.y
	if p.role == "ST":
		world_y = lerpf(world_y, 34.0, 0.35)
	if e.teams[p.team]["dir"] == 1:
		return Vector2(run_x, world_y)
	return Vector2(e.L - run_x, world_y)


func _support(p: Variant, target: Vector2) -> Vector2:
	var ahead: Vector2 = target
	ahead.x += e.teams[p.team]["dir"] * 2.0
	return target.lerp(ahead, 0.25)


func _wide(p: Variant, target: Vector2) -> Vector2:
	var out := target
	out.y = lerpf(out.y, 8.0 if p.role == "RW" else 60.0, 0.35)
	return out


func _cap_at_offside(p: Variant, target: Vector2, ball: Variant) -> Vector2:
	var line: float = pq.offside_line(p.team)
	var cap: float = line - 0.35
	var target_ax: float = e.attacking_x(p.team, target)
	var ball_ax: float = e.attacking_x(p.team, ball.pos)
	if target_ax <= cap or ball_ax >= cap:
		return target
	var capped: float = maxf(cap, ball_ax) if ball_ax > e.L * 0.5 else cap
	var out := target
	out.x = capped if e.teams[p.team]["dir"] == 1 else e.L - capped
	return out
