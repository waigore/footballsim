class_name MatchPitchSheet
extends RefCounted


const L := 105.0
const W := 68.0
const GOAL_W := 7.32
const GOAL_H := 2.44
const GOAL_D := 2.1
const GOAL_NET_INSET := 0.35
const BOX_D := 16.5
const BOX_W := 40.32
const SIX_D := 5.5
const SIX_W := 18.32
const PEN_D := 11.0
const CENTER := Vector2(52.5, 34.0)
const REACH_HORIZON := 3.6
const REACH_STEP := 0.12
const UNREACHABLE := 9.0


static func pitch_x(dir: int, attacking_x_pos: float) -> float:
	if dir == 1:
		return attacking_x_pos
	return L - attacking_x_pos


static func own_goal_pos(dir: int) -> Vector2:
	return Vector2(pitch_x(dir, 0.0), W * 0.5)


static func target_goal_pos(dir: int) -> Vector2:
	return Vector2(pitch_x(dir, L), W * 0.5)


static func penalty_spot_pos(dir: int) -> Vector2:
	return Vector2(pitch_x(dir, L - PEN_D), W * 0.5)


static func goal_kick_pos(dir: int) -> Vector2:
	return Vector2(pitch_x(dir, 5.5), W * 0.5)


static func defending_team(at_ball: Vector2, dirs: Array) -> int:
	var own_end := 0.0 if at_ball.x <= L * 0.5 else L
	for t in range(dirs.size()):
		if is_equal_approx(own_goal_pos(int(dirs[t])).x, own_end):
			return t
	return -1


static func to_world(dir: int, norm: Vector2) -> Vector2:
	return Vector2(pitch_x(dir, norm.x * L), norm.y * W)


static func to_norm(dir: int, world: Vector2) -> Vector2:
	return Vector2(attacking_x(dir, world) / L, world.y / W)


static func attacking_x(dir: int, world: Vector2) -> float:
	if dir == 1:
		return world.x
	return L - world.x


static func in_penalty_box(pos: Vector2, dir: int) -> bool:
	if absf(pos.y - W * 0.5) > BOX_W * 0.5:
		return false
	return attacking_x(dir, pos) <= BOX_D


static func in_six_yard_box(pos: Vector2, dir: int) -> bool:
	if absf(pos.y - W * 0.5) > SIX_W * 0.5:
		return false
	return attacking_x(dir, pos) <= SIX_D


static func is_attacking_third(dir: int, pos: Vector2) -> bool:
	var ax = attacking_x(dir, pos)
	return ax > L * 0.66


static func opponent_goal_angle(dir: int, pos: Vector2) -> float:
	var g = target_goal_pos(dir)
	var to_goal = g - pos
	if to_goal.length() < 0.001:
		return 1.0
	var half_w = GOAL_W * 0.5
	var dx = absf(g.x - pos.x)
	var angles = absf(atan2(half_w, maxf(dx, 0.4)))
	return clampf(angles / 0.9, 0.0, 1.0)


static func ball_path(ball_pos: Vector2, ball_vel: Vector2) -> Dictionary:
	var pts := PackedVector2Array()
	var times := PackedFloat64Array()
	var bp := ball_pos
	var bv := ball_vel
	var t := 0.0
	while t < REACH_HORIZON:
		pts.append(bp)
		times.append(t)
		bp += bv * REACH_STEP
		var dec: float = 0.95 + 0.055 * bv.length()
		bv = bv.move_toward(Vector2.ZERO, dec * REACH_STEP)
		t += REACH_STEP
	return {"points": pts, "times": times}


static func reach_time(pos: Vector2, spd_max: float, stamina: float, path: Dictionary) -> float:
	var pts: PackedVector2Array = path["points"]
	var times: PackedFloat64Array = path["times"]
	var spd: float = spd_max * (0.72 + 0.28 * stamina)
	for i in pts.size():
		if pos.distance_to(pts[i]) <= spd * times[i] + 1.35:
			return times[i]
	return UNREACHABLE


static func intercept_point(pos: Vector2, spd_max: float, stamina: float,
		path: Dictionary, ball_pos: Vector2) -> Vector2:
	var pts: PackedVector2Array = path["points"]
	var times: PackedFloat64Array = path["times"]
	var spd: float = spd_max * (0.72 + 0.28 * stamina)
	var last: Vector2 = ball_pos if pts.is_empty() else pts[pts.size() - 1]
	for i in pts.size():
		if pos.distance_to(pts[i]) <= spd * times[i] + 1.35:
			return pts[i]
	return last


static func defensive_line(players: Array, team: int, dir: int) -> Vector2:
	var best := Vector2.ZERO
	var bx := 1e9
	var found := false
	for p in players:
		if p.team != team or p.sent_off or p.is_gk or not AttrRoles.is_defender(p.role):
			continue
		var ax: float = attacking_x(dir, p.pos)
		if ax < bx:
			bx = ax
			best = p.pos
			found = true
	if not found:
		return to_world(dir, Vector2(0.18, 0.5))
	return best
