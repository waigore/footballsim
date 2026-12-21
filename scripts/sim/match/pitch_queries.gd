class_name PitchQueries
extends RefCounted


var e = null

func _init(engine) -> void:
	e = engine


func ball_trajectory() -> Dictionary:
	return MatchPitchSheet.ball_path(e.ball.pos, e.ball.vel)


func reach_time_on(p, path: Dictionary) -> float:
	return MatchPitchSheet.reach_time(p.pos, p.spd_max, p.stamina, path)


func intercept_on(p, path: Dictionary) -> Vector2:
	return MatchPitchSheet.intercept_point(p.pos, p.spd_max, p.stamina, path, e.ball.pos)

func ball_reach_time(p) -> float:
	return reach_time_on(p, ball_trajectory())

func intercept_point(p) -> Vector2:
	return intercept_on(p, ball_trajectory())

func offside_line(t: int) -> float:

	var xs: Array = e.offside_xs(t)
	if xs.size() < 2:
		return e.L * 0.85
	return xs[1]


func defensive_line(t: int) -> Vector2:
	return MatchPitchSheet.defensive_line(e.players, t, e.attacking_dir(t))


func lane_risk(from: Vector2, to: Vector2, team: int) -> float:
	var seg = to - from
	var dist = seg.length()
	if dist < 0.01:
		return 0.0
	var dir = seg / dist
	var flight: float = dist / 14.0
	var risk = 0.0
	for q in e.players:
		if q.team == team or q.sent_off:
			continue
		var rel: Vector2 = q.pos - from
		var along: float = rel.dot(dir)
		if along < 0.4 or along > dist:
			continue
		var perp: float = absf(rel.cross(dir))
		if perp < 2.6:
			var react: float = along / 14.0 + perp / 7.5
			risk += clampf(1.0 - react / maxf(flight, 0.05), 0.0, 1.0)
	return clampf(risk, 0.0, 2.0)

func space_ahead(p) -> float:
	var dir: Vector2 = (e.target_goal_pos(p.team) - p.pos).normalized()
	var best = 18.0
	for q in e.players:
		if q.team == p.team or q.sent_off:
			continue
		var rel: Vector2 = q.pos - p.pos
		var along: float = rel.dot(dir)
		if along <= 0.0 or along > 20.0:
			continue
		var perp: float = absf(rel.cross(dir))
		if perp < 5.0:
			best = minf(best, along)
	return best

func space_behind(team: int, q) -> float:
	var line = offside_line(team)
	return maxf(0.0, line - e.attacking_x(team, q.pos))
