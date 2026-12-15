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


var offside_phase_team := -1
var offside_phases := 0
var offside_whistles := 0
var offside_active := false

var _offside_xs := [[], []]
var _offside_xs_tick := [-1, -1]
var _offside_xs_rev := [-1, -1]

func offside_xs(t: int) -> Array:
	if _offside_xs_tick[t] != sim_tick or _offside_xs_rev[t] != _squad_rev:
		var xs: Array = _offside_xs[t]
		xs.clear()
		for q in players:
			if q.team == t or q.sent_off:
				continue
			xs.append(attacking_x(t, q.pos))
		xs.sort()
		xs.reverse()
		_offside_xs_tick[t] = sim_tick
		_offside_xs_rev[t] = _squad_rev
	return _offside_xs[t]


func _mark_offside_at_kick(p: MatchPlayer, stop_runs: bool = true) -> void:
	if phase != "play":
		return
	var t := p.team
	offside_phase_team = t
	offside_phases += 1
	offside_active = false
	for q in players:
		q.offside_flag = false
	var defenders := offside_xs(t)
	if defenders.size() < 2:
		return
	var ax_ball := attacking_x(t, ball.pos)
	var line := float(defenders[1])
	for q in players:
		if q.team != t or q.id == p.id or q.sent_off or q.is_gk:
			continue
		var ax := attacking_x(t, q.pos)
		q.offside_flag = ax > ax_ball + 0.35 and ax > L * 0.5 and ax > line + 0.45
		if q.offside_flag:
			offside_active = true
			if stop_runs:
				q.run_until = 0.0
	MatchPhaseOffside.audit(self, "mark", {"kicker": p.id})


func _clear_offside() -> void:
	for q in players:
		q.offside_flag = false
	offside_phase_team = -1
	offside_active = false


func offside_snapshot() -> Dictionary:
	var flags: Array = []
	for q in players:
		if bool(q.offside_flag):
			flags.append(int(q.id))
	return {"phase_team": int(offside_phase_team), "flags": flags}


func offside_keep_snapshot() -> Dictionary:
	if not MatchPhaseOffside.enabled or offside_phase_team < 0:
		return {}
	return offside_snapshot()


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
