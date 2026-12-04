extends "res://scripts/sim/match_engine/match_engine_actions.gd"


const SMOTHER_RADIUS := 2.1
const SMOTHER_BOX := 3.0


func pass_ball(p: Player, target_point: Vector2, lofted: bool = false, receiver: Player = null, kind: String = "pass",
		mark_offside: bool = true) -> void:
	if p == null:
		return
	var dist: float = p.pos.distance_to(target_point)
	var pressure = pressure_on(p)
	var live: Dictionary = style_of(p.team)
	var sigma = Attrs.pass_sigma_deg(p, dist, pressure) / home_factor(p) * condition_pass_sigma
	if kind == "cross":
		sigma *= 1.15 - float(live["crossing"]) * 0.30
	var aim = target_point
	if lofted:
		var land_sigma: float = dist * tan(deg_to_rad(sigma)) * 0.8
		aim += Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * land_sigma
		var apex = clampf(dist * 0.16, 3.0, 9.0)
		ball.vz = sqrt(2.0 * 9.81 * apex)
		var flight = 2.0 * ball.vz / 9.81
		var horiz: float = p.pos.distance_to(aim) / maxf(flight, 0.25)
		horiz = clampf(horiz, 6.0, 26.0)
		ball.vel = (aim - p.pos).normalized() * horiz
		ball.z = 0.25
		ball.spin = rng.randf_range(-0.8, 0.8)
	else:
		var ang_err = deg_to_rad(rng.randf_range(-sigma, sigma))
		var dir: Vector2 = (aim - p.pos).normalized().rotated(ang_err)
		var sp: float = Attrs.pass_speed_for(p, dist) * (0.88 + float(live["tempo"]) * 0.24) * (1.0 + rng.randf_range(-0.06, 0.06))
		ball.vel = dir * sp
		ball.z = 0.0
		ball.vz = 0.0
		ball.spin = rng.randf_range(-0.3, 0.3)
	ball.owner_id = -1
	ball.last_touch_id = p.id
	ball.last_touch_team = p.team
	ball.last_touch_time = clock
	ball.last_kick_id = p.id
	ball.assist_id = p.id
	ball.assist_time = clock
	ball.shot_team = -1
	ball.planned_goal = false
	p.has_ball = false
	p.cooldown = 0.22
	p.state = "pass"
	p.stats["passes"] += 1
	stats[p.team]["passes"] += 1
	possession_team = p.team
	if mark_offside:
		_mark_offside_at_kick(p)
	if receiver == null:
		receiver = _nearest_teammate_to(aim, p.team, false, p.id)
	if receiver != null:
		receiver.run_to = aim
		receiver.run_until = clock + 2.6
	if verbose:
		_vlog("PASS %s -> %s aim=(%.1f,%.1f) dist=%.1f loft=%s kind=%s" % [p.name, receiver.name if receiver != null else "-", aim.x, aim.y, dist, str(lofted), kind])
	if kind == "cross":
		_add_involvement(p, "cross", "Cross into the box", p.pos)
		_emit("cross", _narrate("cross", {"player": p.name}), p.team, p)
	elif kind == "through":
		_add_involvement(p, "pass", "Through ball", p.pos)
	else:
		_add_involvement(p, "pass", "Pass %dm" % int(dist), p.pos)


func shoot_ball(p: Player, aim_y: float, aim_z: float, power: float = 1.0, kind: String = "shot",
		force_goal: bool = false) -> void:
	var goal: Vector2 = target_goal_pos(p.team)
	var dist: float = p.pos.distance_to(goal)
	var pressure = pressure_on(p)
	var sigma = Attrs.shot_sigma_deg(p, dist, pressure) / home_factor(p) * condition_shot_sigma
	if kind == "penalty":
		sigma *= 0.30
	var gkk = _gk_of(1 - p.team)
	var xg: float = penalty_conversion(p) if kind == "penalty" else expected_goals(p.pos, aim_y, p.team)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var corner: float = goal.y + side * minf(GOAL_W * 0.5 - 0.12, rng.randf_range(2.1, 3.45))
	var framed_y: float = goal.y + clampf(aim_y, -GOAL_W * 0.5 + 0.30, GOAL_W * 0.5 - 0.30)
	var speed = Attrs.shot_speed(p, power) * rng.randf_range(0.94, 1.06)
	var frame_aim := ""
	ball.planned_goal = false
	if force_goal:
		var keeper_y: float = goal.y
		if gkk != null and not gkk.sent_off:
			keeper_y = gkk.pos.y
		var keep_side: float = 1.0 if keeper_y <= goal.y else -1.0
		corner = goal.y + keep_side * minf(GOAL_W * 0.5 - 1.0, rng.randf_range(1.8, 2.4))
		framed_y = corner
		sigma = 0.0
		ball.planned_goal = true
		speed *= 0.96
	else:
		var split := _shot_split(xg, line_save_chance(gkk, 1 - p.team, corner, speed))
		var roll: float = rng.randf()
		if roll < float(split[0]):
			framed_y = corner
			ball.planned_goal = true
		elif roll < float(split[0]) + float(split[1]):
			framed_y = corner
			speed *= 0.97
		elif gkk != null and rng.randf() < MatchStats.WOODWORK_P:
			frame_aim = "bar" if rng.randf() < 0.25 else "post"
			if frame_aim == "bar":
				framed_y = goal.y + side * rng.randf_range(0.6, GOAL_W * 0.5 - 0.2)
			else:
				framed_y = goal.y + side * (GOAL_W * 0.5 + 0.07)
		else:
			framed_y = goal.y + side * (GOAL_W * 0.5 + rng.randf_range(0.30, 1.60))
	var ang = atan2(framed_y - p.pos.y, goal.x - p.pos.x) + deg_to_rad(rng.randf_range(-sigma, sigma))
	var dir = Vector2(cos(ang), sin(ang))
	var tg0: float = (goal.x - p.pos.x) / maxf(absf(dir.x), 0.05) * signf(goal.x - p.pos.x)
	var flight: float = maxf(0.12, dist / maxf(speed, 1.0))
	var zt = clampf(aim_z + rng.randf_range(-0.35, 0.35), 0.12, 2.6)
	if ball.planned_goal:
		zt = clampf(zt, 0.15, 1.9)
	elif frame_aim == "bar":
		zt = GOAL_H + 0.07
	elif frame_aim == "post":
		zt = clampf(rng.randf_range(0.35, 1.5), 0.15, GOAL_H - 0.2)
	ball.vz = (zt - 0.11) / flight + 0.5 * 9.81 * flight
	ball.vz = clampf(ball.vz, -1.0, 9.0)
	ball.vel = dir * speed
	ball.z = 0.11
	ball.spin = 0.0 if ball.planned_goal or frame_aim != "" else rng.randf_range(-1.6, 1.6)
	ball.owner_id = -1
	ball.last_touch_id = p.id
	ball.last_touch_team = p.team
	ball.last_kick_id = p.id
	ball.shot_team = p.team
	ball.shot_time = clock
	ball.shot_saved = false
	_mark_offside_at_kick(p)
	if not force_goal:
		ball.assist_id = -1
	var tg: float = (goal.x - p.pos.x) / maxf(absf(dir.x * speed), 0.1) * signf(goal.x - p.pos.x)
	if tg > 0.0:
		var y_at: float = p.pos.y + dir.y * speed * tg
		var z_at: float = 0.11 + ball.vz * tg - 4.905 * tg * tg
		if absf(y_at - goal.y) < GOAL_W * 0.5 and z_at < GOAL_H and z_at > -0.1:
			p.stats["on_target"] += 1
			stats[p.team]["on_target"] += 1
	p.has_ball = false
	p.cooldown = 0.45
	p.state = "shoot"
	p.action_t = 0.4
	ball.shot_xg = xg
	shot_buckets[int(dist / 5)] = shot_buckets.get(int(dist / 5), 0) + 1
	_stats_shot(p, xg, kind)
	_add_involvement(p, "shot", "Shot (%.2f xG)" % xg, p.pos)
	stats[p.team]["xg"] += xg
	if xg > 0.28:
		stats[p.team]["big_chances"] += 1
	_emit("shot", _narrate("shot", {"player": p.name, "dist": dist, "xg": xg, "pressure": pressure, "shot_kind": kind}), p.team, p, {"xg": xg})
	var near_def := 0
	var min_def := 99.0
	var goal_side_def := 0
	var gpos: Vector2 = target_goal_pos(p.team)
	for q in players:
		if q.team == p.team or q.sent_off or q.is_gk:
			continue
		var dd: float = q.pos.distance_to(p.pos)
		if dd < 8.0:
			near_def += 1
		min_def = minf(min_def, dd)
		if q.pos.distance_to(gpos) < p.pos.distance_to(gpos) - 0.5:
			goal_side_def += 1
	var _gkdbg = _gk_of(1 - p.team)
	ball_kicked.emit(1.0)
	if verbose:
		_vlog("SHOT %s dist=%.1f role=%s near_def=%d mindef=%.1f goalside=%d gkdist_goal=%.1f press=%.2f" % [p.name, dist, p.role, near_def, min_def, goal_side_def, _gkdbg.pos.distance_to(gpos) if _gkdbg else -1, pressure])
	_flash(0.7)
	brain.on_shot(p)


func expected_goals(pos: Vector2, aim_y: float, team: int) -> float:
	var goal: Vector2 = target_goal_pos(team)
	var d: float = pos.distance_to(goal)
	var ang: float = opponent_goal_angle_for(pos, goal)
	var xg: float = exp(-0.125 * d) * (0.22 + ang * 0.55)
	xg *= 1.0 - clampf((absf(aim_y) - 1.0) * 0.06, 0.0, 0.25)
	return clampf(xg * XG_SCALE * float(xg_form[team]), 0.006, 0.86)


func opponent_goal_angle_for(pos: Vector2, goal: Vector2) -> float:
	var dx = absf(goal.x - pos.x)
	var half = GOAL_W * 0.5
	return clampf(atan2(half, maxf(dx, 0.4)) / 0.9, 0.0, 1.0)


func clear_ball(p: Player, point: Vector2, mark_offside: bool = true) -> void:
	var dist: float = p.pos.distance_to(point)
	ball.vz = sqrt(2.0 * 9.81 * clampf(dist * 0.22, 4.0, 11.0))
	var flight = 2.0 * ball.vz / 9.81
	ball.vel = (point - p.pos).normalized() * clampf(dist / maxf(flight, 0.2), 8.0, 28.0)
	ball.z = 0.2
	ball.owner_id = -1
	ball.last_touch_id = p.id
	ball.last_touch_team = p.team
	ball.planned_goal = false
	ball.assist_id = -1
	p.has_ball = false
	p.cooldown = 0.35
	p.state = "clear"
	_emit("clearance", _narrate("clearance", {"player": p.name, "headed": false}), p.team, p)
	_add_involvement(p, "clearance", "Clearance", p.pos)
	ball_kicked.emit(0.7)
	if mark_offside:
		_mark_offside_at_kick(p)


func would_be_offside(receiver: Player) -> bool:
	var t: int = receiver.team
	var ax_ball: float = attacking_x(t, ball.pos)
	var xs := offside_xs(t)
	if xs.size() < 2:
		return false
	var line: float = xs[1]
	var ax: float = attacking_x(t, receiver.pos)
	return ax > ax_ball + 0.35 and ax > L * 0.5 and ax > line + 0.45


func _mark_offside_at_pass(p: Player) -> void:
	_mark_offside_at_kick(p)


func _smother_carrier() -> void:
	var def_team := defending_team(ball.pos)
	var gk = _gk_of(def_team)
	if gk == null or gk.sent_off or gk.cooldown > 0.0:
		return
	if clip_guard >= 0 and def_team != clip_guard:
		return
	var own: Vector2 = own_goal_pos(gk.team)
	if absf(ball.pos.x - own.x) > SMOTHER_BOX:
		return
	var carried = by_id.get(ball.owner_id, null)
	if carried != null and carried.team != gk.team and gk.pos.distance_to(carried.pos) < SMOTHER_RADIUS:
		_gk_claim(gk, gk.pos.distance_to(ball.pos))
