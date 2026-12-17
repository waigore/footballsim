extends "res://scripts/sim/match_engine/match_engine_squad.gd"


func attacking_dir(t: int) -> int:
	return teams[t]["dir"]

func pitch_x(t: int, attacking_x_pos: float) -> float:
	if attacking_dir(t) == 1:
		return attacking_x_pos
	return L - attacking_x_pos

func own_goal_pos(t: int) -> Vector2:
	return Vector2(pitch_x(t, 0.0), W * 0.5)

func target_goal_pos(t: int) -> Vector2:
	return Vector2(pitch_x(t, L), W * 0.5)

func penalty_spot_pos(t: int) -> Vector2:
	return Vector2(pitch_x(t, L - PEN_D), W * 0.5)

func goal_kick_pos(t: int) -> Vector2:
	return Vector2(pitch_x(t, 5.5), W * 0.5)

func defending_team(at_ball: Vector2) -> int:
	var own_end := 0.0 if at_ball.x <= L * 0.5 else L
	for t in range(2):
		if is_equal_approx(own_goal_pos(t).x, own_end):
			return t
	return -1


func line_save_chance(gk: MatchPlayer, side: int, cross_y: float, speed: float) -> float:
	if gk == null or gk.sent_off:
		return 0.0
	var gpos := Vector2(own_goal_pos(side).x, cross_y)
	return AttrKeeper.line_save(AttrKeeper.stretch(gk), gk.pos.distance_to(gpos),
		AttrKeeper.handling(gk), speed)


func keeper_contact(gk: MatchPlayer, side: int, cross_y: float) -> Dictionary:
	var stretch: float = AttrKeeper.stretch(gk)
	var line := Vector2(own_goal_pos(side).x, cross_y)
	var crossing := Vector2(pitch_x(side, MatchContact.PLAY_ON_INSET), cross_y)
	var body: Vector2 = gk.pos
	var distance: float = body.distance_to(crossing)
	return {
		"body": body, "line": line, "crossing": crossing, "stretch": stretch,
		"distance": distance, "reachable": distance <= stretch,
		"contact": MatchContact.reachable_point(body, crossing, stretch),
	}

func to_world(t: int, norm: Vector2) -> Vector2:
	return Vector2(pitch_x(t, norm.x * L), norm.y * W)

func to_norm(t: int, world: Vector2) -> Vector2:
	return Vector2(attacking_x(t, world) / L, world.y / W)

func attacking_x(t: int, world: Vector2) -> float:
	if attacking_dir(t) == 1:
		return world.x
	return L - world.x

func in_penalty_box(pos: Vector2, side: int) -> bool:
	if absf(pos.y - W * 0.5) > BOX_W * 0.5:
		return false
	return attacking_x(side, pos) <= BOX_D


func in_six_yard_box(pos: Vector2, side: int) -> bool:
	if absf(pos.y - W * 0.5) > SIX_W * 0.5:
		return false
	return attacking_x(side, pos) <= SIX_D

func is_attacking_third(t: int, pos: Vector2) -> bool:
	var ax = attacking_x(t, pos)
	return ax > L * 0.66

func opponent_goal_angle(p) -> float:

	var g = target_goal_pos(p.team)
	var to_goal = g - p.pos
	if to_goal.length() < 0.001:
		return 1.0
	var half_w = GOAL_W * 0.5
	var dx = absf(g.x - p.pos.x)
	var angles = absf(atan2(half_w, maxf(dx, 0.4)))
	return clampf(angles / 0.9, 0.0, 1.0)


func _closing_speed(a: MatchPlayer, b: MatchPlayer) -> float:
	var gap: Vector2 = b.pos - a.pos
	if gap.length() < 0.001:
		return 0.0
	return gap.normalized().dot(a.vel - b.vel)


func _segment_distance(pt: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len2: float = ab.length_squared()
	if len2 < 0.0001:
		return pt.distance_to(a)
	var t: float = clampf((pt - a).dot(ab) / len2, 0.0, 1.0)
	return pt.distance_to(a + ab * t)


func _on_segment(pt: Vector2, a: Vector2, b: Vector2) -> bool:
	var ab: Vector2 = b - a
	var len2: float = ab.length_squared()
	if len2 < 0.0001:
		return false
	var t: float = (pt - a).dot(ab) / len2
	return t > 0.0 and t < 1.0
