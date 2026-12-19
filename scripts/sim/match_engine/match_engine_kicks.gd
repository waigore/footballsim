extends "res://scripts/sim/match_engine/match_engine_actions.gd"


const SMOTHER_RADIUS := 2.1
const SMOTHER_BOX := 3.0


func pass_ball(p: MatchPlayer, target_point: Vector2, lofted: bool = false, receiver: MatchPlayer = null, kind: String = "pass",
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
	_note_touch(p)
	_note_play(p, "kick")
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
		receiver.run_kind = "receive"
	if verbose:
		_vlog("PASS %s -> %s aim=(%.1f,%.1f) dist=%.1f loft=%s kind=%s" % [p.name, receiver.name if receiver != null else "-", aim.x, aim.y, dist, str(lofted), kind])
	if kind == "cross":
		_add_involvement(p, "cross", "Cross into the box", p.pos)
		_emit("cross", _narrate("cross", {"player": p.name}), p.team, p)
	elif kind == "through":
		_add_involvement(p, "pass", "Through ball", p.pos)
	else:
		_add_involvement(p, "pass", "Pass %dm" % int(dist), p.pos)


func shoot_ball(p: MatchPlayer, aim_y: float, aim_z: float, power: float = 1.0, kind: String = "shot",
		force_goal: bool = false) -> void:
	var goal: Vector2 = target_goal_pos(p.team)
	var dist: float = p.pos.distance_to(goal)
	var pressure = pressure_on(p)
	var gkk = _gk_of(1 - p.team)
	var xg: float = MatchPricingSheet.penalty_conversion(int(p.attr["sho"])) \
		if kind == "penalty" else expected_goals(p.pos, aim_y, p.team, p)
	var state := _shot_state(p, goal, gkk, xg, power, aim_y, aim_z, dist, pressure, force_goal)
	_commit_shot(p, goal, dist, pressure, xg, kind, force_goal, state)


func _shot_state(p: MatchPlayer, goal: Vector2, gkk: MatchPlayer, xg: float, power: float, aim_y: float,
		aim_z: float, dist: float, pressure: float, force_goal: bool) -> Dictionary:
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var corner: float = goal.y + side * minf(GOAL_W * 0.5 - 0.12, rng.randf_range(2.1, 3.45))
	var framed_y: float = goal.y + clampf(aim_y, -GOAL_W * 0.5 + 0.30, GOAL_W * 0.5 - 0.30)
	var speed = Attrs.shot_speed(p, power) * rng.randf_range(0.94, 1.06)
	var priced_save := clampf(line_save_chance(gkk, 1 - p.team, corner, speed), 0.0, 1.0)
	var frame_aim := ""
	var branch_kind := ""
	ball.shot_branch = ""
	ball.planned_goal = false
	var plan := {}
	if force_goal:
		plan = MatchPricingSheet.shot_branch(xg, priced_save, true, 0.0)
	else:
		plan = MatchPricingSheet.shot_branch(xg, priced_save, false, rng.randf())
	branch_kind = str(plan["branch"])
	ball.planned_goal = bool(plan["planned_goal"])
	if force_goal:
		var keeper_y: float = goal.y
		if gkk != null and not gkk.sent_off:
			keeper_y = gkk.pos.y
		var keep_side: float = 1.0 if keeper_y <= goal.y else -1.0
		corner = goal.y + keep_side * minf(GOAL_W * 0.5 - 1.0, rng.randf_range(1.8, 2.4))
		framed_y = corner
		speed *= float(plan["speed_scale"])
	elif bool(plan["planned_goal"]):
		framed_y = corner
	elif branch_kind == "save":
		framed_y = corner
		speed *= float(plan["speed_scale"])
	elif gkk != null and MatchPricingSheet.woodwork_hit(rng.randf()):
		frame_aim = MatchPricingSheet.frame_aim(rng.randf())
		branch_kind = "frame"
		if frame_aim == "bar":
			framed_y = goal.y + side * rng.randf_range(0.6, GOAL_W * 0.5 - 0.2)
		else:
			framed_y = goal.y + side * (GOAL_W * 0.5 + 0.07)
	else:
		framed_y = goal.y + side * (GOAL_W * 0.5 + _miss_spray(p, dist, pressure))
	var ang = atan2(framed_y - p.pos.y, goal.x - p.pos.x)
	var dir = Vector2(cos(ang), sin(ang))
	var aim_dist: float = dist
	if frame_aim != "":
		aim_dist = p.pos.distance_to(Vector2(goal.x, framed_y))
	var flight: float = maxf(0.12, aim_dist / maxf(speed, 1.0))
	var drag: float = clampf(0.055 * flight, 0.0, 0.85)
	flight = maxf(0.12, -log(1.0 - drag) / 0.055)
	var zt = clampf(aim_z + rng.randf_range(-0.35, 0.35), 0.12, 2.6)
	if ball.planned_goal:
		zt = clampf(zt, 0.15, 1.9)
	elif frame_aim == "bar":
		zt = GOAL_H + 0.05
	elif frame_aim == "post":
		zt = clampf(rng.randf_range(0.35, 1.5), 0.15, GOAL_H - 0.2)
	ball.vz = (zt - 0.11) / flight + 0.5 * 9.81 * flight
	ball.vz = clampf(ball.vz, -1.0, 9.0)
	ball.vel = dir * speed
	ball.z = 0.11
	ball.spin = 0.0
	return {
		"save_p": float(plan["save_p"]), "branch_kind": branch_kind, "framed_y": framed_y, "zt": zt,
	}


func _commit_shot(p: MatchPlayer, goal: Vector2, dist: float, pressure: float, xg: float,
		kind: String, force_goal: bool, state: Dictionary) -> void:
	ball.owner_id = -1
	_note_touch(p)
	_note_play(p, "kick")
	ball.last_kick_id = p.id
	var commit := MatchStatsSheet.shot_commit(p.team, float(state["save_p"]))
	ball.shot_team = int(commit["shot_team"])
	ball.shot_time = clock
	ball.shot_saved = false
	ball.shot_save_p = float(commit["shot_save_p"])
	ball.shot_branch = str(state["branch_kind"])
	if kind == "penalty":
		penalty_live = true
		penalty_live_taker_id = p.id
		penalty_live_team = p.team
	_mark_offside_at_kick(p)
	if not force_goal:
		ball.assist_id = -1
	var framed_y: float = float(state["framed_y"])
	var zt: float = float(state["zt"])
	if absf(framed_y - goal.y) < GOAL_W * 0.5 and zt < GOAL_H and zt > -0.1:
		p.stats["on_target"] += 1
		stats[p.team]["on_target"] += 1
	p.has_ball = false
	p.cooldown = 0.45
	p.state = str(commit["state"])
	p.action_t = 0.4
	ball.shot_xg = xg
	shot_buckets[int(dist / 5)] = shot_buckets.get(int(dist / 5), 0) + 1
	_stats_shot(p, xg, kind)
	_add_involvement(p, "shot", "Shot (%.2f xG)" % xg, p.pos)
	stats[p.team]["xg"] += xg
	if xg > 0.28:
		stats[p.team]["big_chances"] += 1
	_emit_shot(p, xg, dist, pressure, kind, goal)


func _emit_shot(p: MatchPlayer, xg: float, dist: float, pressure: float, kind: String,
		goal: Vector2) -> void:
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

func expected_goals(pos: Vector2, aim_y: float, team: int, shooter: Variant = null) -> float:
	var goal: Vector2 = target_goal_pos(team)
	var d: float = pos.distance_to(goal)
	var ang: float = opponent_goal_angle_for(pos, goal)
	var xg: float = exp(-0.125 * d) * (0.22 + ang * 0.55)
	xg *= 1.0 - clampf((absf(aim_y) - 1.0) * 0.06, 0.0, 0.25)
	xg *= 1.0 - 0.55 * shot_block_share(pos, goal, team)
	xg = xg * XG_SCALE * float(xg_form[team]) * _specialist_factor(shooter, team)
	return clampf(xg, 0.006, 0.86)


func _specialist_factor(shooter: Variant, team: int) -> float:
	if shooter == null:
		return 1.0
	var skill: float = Attrs.shooting_skill(shooter)
	var mean: float = float(team_finishing_mean[team])
	var factor: float = LiveAttrs.specialist_multiplier(skill, mean)
	if AttrLiveConstraints.enabled:
		AttrLiveConstraints.audit("specialist", {"shooter": skill, "mean": mean, "mult": factor})
	return factor


func _miss_spray(p: MatchPlayer, dist: float, pressure: float) -> float:
	var sigma: float = Attrs.shot_sigma_deg(p, dist, pressure) * condition_shot_sigma
	var factor: float = clampf(sigma / 10.0, 0.55, 2.6)
	return clampf(rng.randf_range(0.30, 1.60) * factor, 0.20, 3.20)


func shot_block_share(pos: Vector2, goal: Vector2, team: int) -> float:
	var to_goal: Vector2 = (goal - pos).normalized()
	var dist: float = pos.distance_to(goal)
	var flight: float = dist / 20.0
	var share := 0.0
	for q in outfield_of(1 - team):
		var rel: Vector2 = q.pos - pos
		var along: float = rel.dot(to_goal)
		if along <= 0.7 or along >= dist - 1.0:
			continue
		var perp: float = absf(rel.cross(to_goal))
		if perp < 2.0:
			var react: float = along / 20.0 + perp / 6.0
			share += clampf(1.0 - react / maxf(flight, 0.05), 0.0, 1.0)
	return clampf(share, 0.0, 1.0)


func opponent_goal_angle_for(pos: Vector2, goal: Vector2) -> float:
	var dx = absf(goal.x - pos.x)
	var half = GOAL_W * 0.5
	return clampf(atan2(half, maxf(dx, 0.4)) / 0.9, 0.0, 1.0)


func clear_ball(p: MatchPlayer, point: Vector2, mark_offside: bool = true) -> void:
	var dist: float = p.pos.distance_to(point)
	ball.vz = sqrt(2.0 * 9.81 * clampf(dist * 0.22, 4.0, 11.0))
	var flight = 2.0 * ball.vz / 9.81
	ball.vel = (point - p.pos).normalized() * clampf(dist / maxf(flight, 0.2), 8.0, 28.0)
	ball.z = 0.2
	ball.owner_id = -1
	_note_touch(p)
	_note_play(p, "kick")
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


func would_be_offside(receiver: MatchPlayer) -> bool:
	var t: int = receiver.team
	var ax_ball: float = attacking_x(t, ball.pos)
	var xs := offside_xs(t)
	if xs.size() < 2:
		return false
	var line: float = xs[1]
	var ax: float = attacking_x(t, receiver.pos)
	return ax > ax_ball + 0.35 and ax > L * 0.5 and ax > line + 0.45


func _mark_offside_at_pass(p: MatchPlayer) -> void:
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
		if keeper_hand_offence(gk) == "":
			_gk_claim(gk, gk.pos.distance_to(ball.pos))
		else:
			_try_control(gk, gk.pos.distance_to(ball.pos))
