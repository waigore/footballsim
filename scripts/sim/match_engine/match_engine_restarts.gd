extends "res://scripts/sim/match_engine/match_engine_decider.gd"


func _start_restart(kind: String, team: int, pos: Vector2,
		indirect: bool = false, out_facts: Dictionary = {}, credited: bool = false) -> void:
	if phase == "goal":
		return
	_note_penalty_clear()
	if kind == "goal_kick":
		pos = goal_kick_pos(team)
	elif kind == "penalty":
		pos = penalty_spot_pos(team)
	phase = "restart"
	possession_team = team
	possession_loose = false
	stoppage_seq += 1
	ball.owner_id = -1
	ball.vel = Vector2.ZERO
	ball.vz = 0.0
	ball.z = 0.0
	ball.spin = 0.0
	ball.planned_goal = false
	ball.pos = pos
	_forget_touches()
	ball.last_touch_fair = true
	ball.fair_touch_id = -1
	ball.fair_touch_team = -1
	ball.last_play_id = -1
	ball.last_play_team = -1
	ball.last_play_kind = ""
	ball.last_play_time = -10.0
	for q in players:
		if q.is_gk:
			q.hand_since = -1.0
	offside_phase_team = -1
	offside_active = false
	for q in players:
		q.offside_flag = false
	var taker = _restart_taker(kind, team, pos)
	var d := MatchRestarts.wait_for(kind)
	match kind:
		"corner":
			stats[team]["corners"] += 1
			MatchStats.bump(momentum, team, "corner")
	_credit_stoppage(kind)
	restart = {"type": kind, "team": team, "pos": pos, "timer": d, "taker": taker.id if taker != null else -1,
		"base_delay": d, "wait": 0.0, "patience": MatchRestarts.patience(self, taker, kind, team), "called_wait": false,
		"indirect": indirect, "fresh": true, "credited": credited}
	if not out_facts.is_empty():
		restart["out"] = out_facts.duplicate(true)
	restart_timer = d
	if kind in ["throw_in", "corner", "free_kick"]:
		_hold_ring(kind)
	elif kind == "goal_kick":
		_hold_box(team)
	elif kind == "penalty":
		_arrange_penalty(team, taker, pos)
	_hold_team_standoff(kind, team, pos)
	MatchPhaseConstraints.audit("restart", self)
	MatchPhaseOffside.audit(self, "restart", {"kind": kind})
	if taker != null:
		taker.target = pos + (pos - own_goal_pos(team)).normalized() * 0.9
		taker.speed_scale = 1.0
		ball.last_touch_team = team
	_vlog("RESTART %s team %s at (%.1f,%.1f)" % [kind, teams[team]["id"], pos.x, pos.y])
	if kind == "penalty":
		_note_penalty_award(taker, team)
	_emit(kind, _restart_text(kind, team, taker), team, taker)

	if manager != null and not directed:
		manager.on_stoppage(kind, team)


func _restart_taker(kind: String, team: int, pos: Vector2):
	if kind == "goal_kick":
		return _gk_of(team)
	if kind == "penalty":
		return _best_penalty_taker(team)
	var best = null
	var bd := 1e9
	for p in players:
		if p.team != team or p.sent_off or p.is_gk:
			continue
		var d: float = p.pos.distance_to(pos)
		if d < bd - 0.0001:
			best = p
			bd = d
		elif absf(d - bd) <= 0.0001 and best != null and p.number < best.number:
			best = p
	return best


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


func _arrange_penalty(team: int, taker: MatchPlayer, pos: Vector2) -> void:
	var dir: int = attacking_dir(team)
	for q in players:
		if q.sent_off:
			continue
		if q.team != team and q.is_gk:
			continue
		if taker != null and q.id == taker.id:
			continue
		if q.is_gk:
			q.pos = Vector2(L - 0.5 if dir == 1 else 0.5, W * 0.5)
			q.target = q.pos
			continue
		var behind_x: float = pos.x - dir * (4.5 + rng.randf_range(0.0, 7.0))
		var yy = clampf(W * 0.5 + rng.randf_range(-14.0, 14.0), 3.0, W - 3.0)
		q.pos = Vector2(behind_x, yy)
		q.target = q.pos

func _restart_text(kind: String, team: int, taker: MatchPlayer) -> String:
	var who: String = taker.name if taker != null else ""
	var steps := 0 if (kind == "goal_kick" and who == "") else 1
	return _narrate("restart", {"restart": kind, "team_short": teams[team]["data"]["short"],
		"taker": who, "waiting": false}, steps)

func _best_penalty_taker(t: int):
	var best = null
	var bs = -1.0
	for p in players:
		if p.team != t or p.sent_off or p.is_gk:
			continue
		var s = penalty_taker_score(p)
		if s > bs:
			bs = s
			best = p
	return best

func _update_restart(dt: float) -> void:
	restart_timer -= dt
	brain.update_restart(dt, restart)
	MatchShapeConstraints.audit(self, "shape")
	var kind_now := str(restart.get("type", ""))
	var team_now := int(restart.get("team", -1))
	if kind_now == "corner":
		_arrange_corner(team_now, restart["pos"])
	if kind_now in ["throw_in", "corner", "free_kick"]:
		_hold_ring(kind_now)
	elif kind_now == "goal_kick":
		_hold_box(team_now)
	var exempt: Array = restart.get("corner_runners", []) if kind_now == "corner" else []
	_hold_team_standoff(kind_now, team_now, restart["pos"], exempt)
	restart["fresh"] = false
	var taker = by_id.get(restart.get("taker", -1), null)
	if taker != null and not taker.sent_off:
		var spot: Vector2 = restart["pos"]
		var stand: Vector2 = spot + (spot - own_goal_pos(taker.team)).normalized() * 0.75
		taker.target = stand
		taker.speed_scale = 1.0
		if restart["type"] == "penalty":
			taker.target = restart["pos"] + Vector2(-attacking_dir(taker.team) * 2.2, 0)
			taker.pos = taker.target

	MatchPhaseConstraints.audit("restart", self)
	if restart_timer <= 0.0:
		var ready := 1.0
		if taker != null and not taker.sent_off:
			var pic := MatchRestarts.picture(self, int(restart["team"]), taker, restart["pos"])
			ready = pic.x
			MatchRestarts.note_picture(restart, pic)
		if MatchRestarts.should_wait(self, restart, ready, taker):


			restart["wait"] = float(restart.get("wait", 0.0)) + MatchRestarts.WAIT_STEP
			restart_timer = MatchRestarts.WAIT_STEP
			if not bool(restart.get("called_wait", false)):
				restart["called_wait"] = true
				_emit("restart_wait",
					_narrate("restart_wait", {"restart": str(restart["type"]),
						"team_short": teams[restart["team"]]["data"]["short"],
						"taker": taker.name if taker != null else ""}), int(restart["team"]), taker)
			if MatchRestarts.earns_significant_restart(half, added, str(restart["type"]),
					float(restart["wait"]), bool(restart.get("credited", false))):
				_credit_stoppage("significant_restart", str(restart["type"]), false, {
					"wait": float(restart["wait"]), "half": half,
					"board_open": (half == 1 or half == 2) and float(added[half - 1]) < 0.0,
					"already_credited": bool(restart.get("credited", false))})
				_emit("restart_delay",
					_narrate("restart_delay", {"restart": str(restart["type"]),
						"team_short": teams[restart["team"]]["data"]["short"],
						"taker": taker.name if taker != null else ""}, 0), int(restart["team"]), taker)
			if verbose:
				_vlog("RESTART WAIT %s ready=%.2f/%.2f waited=%.1f/%.1f" % [restart["type"], ready,
					MatchRestarts.ready_needed(self, taker), float(restart.get("wait", 0.0)), float(restart.get("patience", 0.0))])
		else:
			_execute_restart()

func _arrange_corner(team: int, corner: Vector2) -> void:
	var dir: int = 1 if corner.x > L * 0.5 else -1
	var mouth := Vector2(L if dir == 1 else 0.0, W * 0.5)
	var spots: Array = [Vector2(mouth.x - dir * 4.2, W * 0.5 - 5.4),
		Vector2(mouth.x - dir * 4.2, W * 0.5 + 5.4),
		Vector2(mouth.x - dir * 2.6, W * 0.5 - 1.7),
		Vector2(mouth.x - dir * 2.6, W * 0.5 + 1.7)]
	var runners: Array = []
	for p in players:
		if p.team != team or p.sent_off or p.is_gk:
			continue
		if p.role in ["ST", "RCB", "LCB", "CAM", "RW", "LW", "RDM", "LDM"]:
			runners.append(p)
	runners.sort_custom(func(a, b): return a.pos.distance_to(mouth) < b.pos.distance_to(mouth))
	for i in range(mini(runners.size(), spots.size())):
		runners[i].target = spots[i]
	var ids: Array = []
	for i in range(mini(runners.size(), spots.size())):
		ids.append(runners[i].id)
	restart["corner_runners"] = ids

func _execute_restart() -> void:
	var kind: String = restart["type"]
	var team: int = restart["team"]
	var phases_before: int = int(offside_phases)
	var taker = by_id.get(restart.get("taker", -1), null)
	if taker == null or taker.sent_off:
		taker = _restart_taker(kind, team, restart["pos"])
	if taker == null:
		phase = "play"
		MatchPhaseConstraints.audit("play", self)
		return
	taker.pos = restart["pos"] - (restart["pos"] - own_goal_pos(team)).normalized() * 0.55
	ball.pos = restart["pos"]
	ball.owner_id = taker.id
	ball.last_touch_id = taker.id
	ball.last_touch_team = team
	_note_touch(taker)
	if taker.is_gk and in_penalty_box(taker.pos, taker.team):
		_arm_keeper_feet_guard(taker)
	phase = "play"
	possession_team = team
	possession_loose = false
	MatchPhaseConstraints.audit("play", self)
	MatchRestartKicksSheet.execute(self, taker)
	MatchPhaseConstraints.audit("kick", self)
	MatchPhaseOffside.audit(self, "exempt", {"kind": kind, "phases": phases_before})

func _best_short_outlet(team: int, taker: MatchPlayer):
	var best = null
	var bs = -1e9
	for p in players:
		if p.team != team or p.sent_off or p.id == taker.id or p.is_gk:
			continue
		var d: float = taker.pos.distance_to(p.pos)
		if d > 34.0:
			continue
		var openness: float = nearest_opponent_dist(p.pos, p.team)
		var prog: float = attacking_x(team, p.pos)
		var s: float = openness * 0.9 - d * 0.12 + prog * 0.02
		if s > bs:
			bs = s
			best = p
	return best


func keeper_clear(p: MatchPlayer, aim: Vector2, mark_offside: bool = true) -> void:
	var s: float = MatchKicking.scatter(p.gk)
	var landing: Vector2 = aim
	if s > 0.0:
		landing = MatchKicking.landing(p.gk, p.pos, aim, rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
	else:
		landing = MatchKicking.aim_point(p.gk, p.pos, aim)
	clear_ball(p, landing, mark_offside)


func _corner_aim(team: int, corner: Vector2 = Vector2(-1.0, -1.0)) -> float:
	var routine := "far_post"
	if manager != null:
		routine = manager.tactics_for(team).corner_routine()
	if routine == "short":
		return W * 0.5
	return MatchRestarts.corner_target(routine, corner).y
