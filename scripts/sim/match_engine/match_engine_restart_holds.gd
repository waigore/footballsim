extends "res://scripts/sim/match_engine/match_engine_decider.gd"


func _hold_ring(kind: String) -> void:
	var pos: Vector2 = restart["pos"]
	var team: int = restart["team"]
	var radius: float = MatchRestartGeometry.ring_radius(kind)
	var margin: float = MatchRestartGeometry.ring_margin(kind)
	for q in players:
		if q.team == team or q.sent_off:
			continue
		var own_x: float = own_goal_pos(q.team).x
		var spot: Vector2 = MatchRestartGeometry.ring_aim(pos, q.pos, kind, own_x)
		if spot != q.pos:
			q.pos = spot
		q.vel = MatchRestartGeometry.strip_inward_ring(pos, q.pos, q.vel, radius, margin)
		var aims: Vector2 = MatchRestartGeometry.ring_target(pos, q.pos, q.target, kind, own_x)
		if aims != q.target:
			q.target = aims


func _hold_box(team: int) -> void:
	var own_x: float = own_goal_pos(team).x
	for q in players:
		if q.team == team or q.sent_off:
			continue
		if MatchRestartGeometry.box_inside(q.pos, own_x):
			q.pos = MatchRestartGeometry.box_stand(q.pos, own_x)
		q.vel = MatchRestartGeometry.strip_inward_box(own_x, q.pos, q.vel)
		if MatchRestartGeometry.box_inside(q.target, own_x):
			q.target = Vector2(MatchRestartGeometry.box_front_x(own_x), q.pos.y)


func _hold_team_standoff(kind: String, team: int, pos: Vector2,
		exempt: Array = []) -> void:
	var radius: float = MatchRestartGeometry.team_standoff_radius(kind)
	if radius <= 0.0:
		return
	var taker_id := int(restart.get("taker", -1))
	for q in players:
		if q.team != team or q.sent_off:
			continue
		if q.id == taker_id or exempt.has(q.id):
			continue
		var spot: Vector2 = MatchRestartGeometry.team_ring_aim(pos, q.pos, kind)
		if spot != q.pos:
			q.pos = spot
		q.vel = MatchRestartGeometry.strip_inward_ring(pos, q.pos, q.vel, radius,
			MatchRestartGeometry.RING_MARGIN)
		var aims: Vector2 = MatchRestartGeometry.team_ring_target(pos, q.pos, q.target, kind)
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
