extends "res://scripts/sim/match_engine/match_engine_decider.gd"


func _team_standoff_radius(kind: String) -> float:
	return MatchRestarts.TEAM_STANDOFF if MatchRestarts.TEAM_KINDS.has(kind) else 0.0


func _team_ring_aim(spot: Vector2, current: Vector2, radius: float) -> Vector2:
	if radius <= 0.0:
		return current
	var off: Vector2 = current - spot
	var gap: float = off.length()
	if gap >= radius + MatchRestarts.RING_MARGIN - 0.001:
		return current
	if gap < 0.1:
		off = Vector2(0.0, -1.0 if spot.y < MatchRestarts.W * 0.5 else 1.0)
	return spot + off.normalized() * (radius + MatchRestarts.RING_MARGIN)


func _team_ring_target(spot: Vector2, current: Vector2, target: Vector2,
		radius: float) -> Vector2:
	if radius <= 0.0:
		return target
	var floor_r: float = maxf(current.distance_to(spot), radius + MatchRestarts.RING_MARGIN)
	var aim: Vector2 = target - spot
	if aim.length() >= floor_r:
		return target
	if aim.length() < 0.1:
		aim = current - spot
		if aim.length() < 0.1:
			aim = Vector2(0.0, -1.0 if spot.y < MatchRestarts.W * 0.5 else 1.0)
	return spot + aim.normalized() * floor_r


func _strip_inward_ring(spot: Vector2, pos: Vector2, vel: Vector2,
		radius: float, margin: float) -> Vector2:
	if radius <= 0.0:
		return vel
	var off: Vector2 = pos - spot
	var gap: float = off.length()
	if gap > radius + margin + 0.001 or gap < 0.001:
		return vel
	var dir: Vector2 = off / gap
	var radial: float = vel.dot(dir)
	if radial >= 0.0:
		return vel
	return vel - dir * radial


func _strip_inward_box(own_x: float, pos: Vector2, vel: Vector2) -> Vector2:
	if absf(pos.y - MatchRestarts.W * 0.5) > MatchRestarts.BOX_W * 0.5:
		return vel
	var depth: float = pos.x - own_x if own_x <= 0.0 else own_x - pos.x
	if depth > MatchRestarts.BOX_D + MatchRestarts.RING_MARGIN:
		return vel
	var inward: float = -vel.x if own_x <= 0.0 else vel.x
	if inward <= 0.0:
		return vel
	return Vector2(0.0, vel.y)


func _hold_ring(kind: String) -> void:
	var pos: Vector2 = restart["pos"]
	var team: int = restart["team"]
	var radius: float = MatchRestarts.ring_radius(kind)
	var margin: float = MatchRestarts.ring_margin(kind)
	for q in players:
		if q.team == team or q.sent_off:
			continue
		var own_x: float = own_goal_pos(q.team).x
		var spot: Vector2 = MatchRestarts.ring_aim(pos, q.pos, kind, own_x)
		if spot != q.pos:
			q.pos = spot
		q.vel = _strip_inward_ring(pos, q.pos, q.vel, radius, margin)
		var aims: Vector2 = MatchRestarts.ring_target(pos, q.pos, q.target, kind, own_x)
		if aims != q.target:
			q.target = aims


func _hold_box(team: int) -> void:
	var own_x: float = own_goal_pos(team).x
	for q in players:
		if q.team == team or q.sent_off:
			continue
		if MatchRestarts.box_inside(q.pos, own_x):
			q.pos = MatchRestarts.box_stand(q.pos, own_x)
		q.vel = _strip_inward_box(own_x, q.pos, q.vel)
		if MatchRestarts.box_inside(q.target, own_x):
			q.target = Vector2(MatchRestarts.box_front_x(own_x), q.pos.y)


func _hold_team_standoff(kind: String, team: int, pos: Vector2,
		exempt: Array = []) -> void:
	var radius: float = _team_standoff_radius(kind)
	if radius <= 0.0:
		return
	var taker_id := int(restart.get("taker", -1))
	for q in players:
		if q.team != team or q.sent_off:
			continue
		if q.id == taker_id or exempt.has(q.id):
			continue
		var spot: Vector2 = _team_ring_aim(pos, q.pos, radius)
		if spot != q.pos:
			q.pos = spot
		q.vel = _strip_inward_ring(pos, q.pos, q.vel, radius, MatchRestarts.RING_MARGIN)
		var aims: Vector2 = _team_ring_target(pos, q.pos, q.target, radius)
		if aims != q.target:
			q.target = aims


func _hold_restart_after_move() -> void:
	if phase != "restart" or restart.is_empty():
		return
	var kind_now := str(restart.get("type", ""))
	var team := int(restart.get("team", -1))
	var pos: Vector2 = restart["pos"]
	if kind_now in ["throw_in", "corner", "free_kick"]:
		_hold_ring(kind_now)
	elif kind_now == "goal_kick":
		_hold_box(team)
	var exempt: Array = restart.get("corner_runners", []) if kind_now == "corner" else []
	_hold_team_standoff(kind_now, team, pos, exempt)
