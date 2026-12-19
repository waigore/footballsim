extends "res://scripts/sim/match_engine/match_engine_squad.gd"


func attacking_dir(t: int) -> int:
	return teams[t]["dir"]

func pitch_x(t: int, attacking_x_pos: float) -> float:
	return MatchPitchSheet.pitch_x(attacking_dir(t), attacking_x_pos)

func own_goal_pos(t: int) -> Vector2:
	return MatchPitchSheet.own_goal_pos(attacking_dir(t))

func target_goal_pos(t: int) -> Vector2:
	return MatchPitchSheet.target_goal_pos(attacking_dir(t))

func penalty_spot_pos(t: int) -> Vector2:
	return MatchPitchSheet.penalty_spot_pos(attacking_dir(t))

func goal_kick_pos(t: int) -> Vector2:
	return MatchPitchSheet.goal_kick_pos(attacking_dir(t))

func defending_team(at_ball: Vector2) -> int:
	return MatchPitchSheet.defending_team(at_ball, [attacking_dir(0), attacking_dir(1)])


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
	return MatchPitchSheet.to_world(attacking_dir(t), norm)

func to_norm(t: int, world: Vector2) -> Vector2:
	return MatchPitchSheet.to_norm(attacking_dir(t), world)

func attacking_x(t: int, world: Vector2) -> float:
	return MatchPitchSheet.attacking_x(attacking_dir(t), world)

func in_penalty_box(pos: Vector2, side: int) -> bool:
	return MatchPitchSheet.in_penalty_box(pos, attacking_dir(side))


func in_six_yard_box(pos: Vector2, side: int) -> bool:
	return MatchPitchSheet.in_six_yard_box(pos, attacking_dir(side))

func is_attacking_third(t: int, pos: Vector2) -> bool:
	return MatchPitchSheet.is_attacking_third(attacking_dir(t), pos)

func opponent_goal_angle(p) -> float:
	return MatchPitchSheet.opponent_goal_angle(attacking_dir(p.team), p.pos)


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
