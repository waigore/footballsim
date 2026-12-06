extends "res://scripts/sim/match_engine/match_engine_decider.gd"


const SHORT_CORNER_REACH := 8.0


func _start_restart(kind: String, team: int, pos: Vector2,
		indirect: bool = false, out_facts: Dictionary = {}) -> void:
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
		"indirect": indirect, "fresh": true}
	if not out_facts.is_empty():
		restart["out"] = out_facts.duplicate(true)
	restart_timer = d
	if kind in ["throw_in", "corner", "free_kick"]:
		_hold_ring(kind)
	elif kind == "penalty":
		_arrange_penalty(team, taker, pos)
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


func _hold_ring(kind: String) -> void:
	var pos: Vector2 = restart["pos"]
	var team: int = restart["team"]
	for q in players:
		if q.team == team or q.sent_off:
			continue
		var own_x: float = own_goal_pos(q.team).x
		var spot: Vector2 = MatchRestarts.ring_aim(pos, q.pos, kind, own_x)
		if spot != q.pos:
			q.pos = spot
		var aims: Vector2 = MatchRestarts.ring_target(pos, q.pos, q.target, kind, own_x)
		if aims != q.target:
			q.target = aims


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
	if str(restart.get("type", "")) in ["throw_in", "corner", "free_kick"]:
		_hold_ring(str(restart["type"]))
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

	if restart["type"] == "corner":
		_arrange_corner(restart["team"], restart["pos"])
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
	phase = "play"
	possession_team = team
	possession_loose = false
	MatchPhaseConstraints.audit("play", self)
	match kind:
		"kickoff":
			var mate = _nearest_teammate_to(taker.pos + Vector2(-attacking_dir(team) * 6.0, 0.0), team, false, taker.id)
			if mate != null:
				pass_ball(taker, mate.pos + Vector2(-attacking_dir(team) * 2.0, rng.randf_range(-1.0, 1.0)))
			else:
				_claim_ball(taker)
		"throw_in":
			var mate = _best_throw_target(team, taker)
			if mate != null:
				pass_ball(taker, mate.pos, true, mate, "pass", false)
			else:
				_claim_ball(taker)
			ball.last_play_kind = "throw_in"
		"goal_kick":
			var style: float = float(style_of(team)["possession"])
			if style > 0.58:
				var mate = _best_short_outlet(team, taker)
				if mate != null:
					pass_ball(taker, mate.pos, false, mate, "pass", false)
				else:
					_clear_long(taker, team)
			else:
				_clear_long(taker, team)
		"corner":
			var corner_pos: Vector2 = restart["pos"]
			var routine: String = "far_post"
			if manager != null:
				routine = manager.tactics_for(team).corner_routine()
			var near = _nearest_teammate_to(corner_pos + Vector2(-attacking_dir(team) * 6.0, 0.0),
				team, false, taker.id)
			if routine == "short" and near != null and near.pos.distance_to(
					corner_pos + Vector2(-attacking_dir(team) * 6.0, 0.0)) <= SHORT_CORNER_REACH:
				restart["kick"] = {"kind": "pass", "routine": "short", "aim": near.pos}
				pass_ball(taker, near.pos, false, near, "pass", false)
			else:
				var aim: Vector2 = MatchRestarts.corner_target(
					routine if routine != "short" else "far_post", corner_pos)
				aim.y += rng.randf_range(-1.5, 1.5)
				restart["kick"] = {"kind": "cross", "routine": routine if routine != "short" else "far_post",
					"aim": aim}
				pass_ball(taker, aim, true, null, "cross", false)
			stats[team]["crosses"] = stats[team].get("crosses", 0) + 1
		"free_kick":
			var goal: Vector2 = target_goal_pos(team)
			var d: float = taker.pos.distance_to(goal)
			var indirect_fk: bool = bool(restart.get("indirect", false))
			var direct: bool = manager == null or manager.tactics_for(team).free_kick_routine() == "direct"
			var shoot_p: float = 0.45 if direct else 0.15
			if indirect_fk:
				shoot_p = 0.0
			if d < 27.0 and opponent_goal_angle(taker) > 0.16 and rng.randf() < shoot_p:
				restart["kick"] = {"kind": "shoot", "routine": "direct" if direct else "worked",
					"indirect": indirect_fk, "distance": d, "aim": goal}
				shoot_ball(taker, rng.randf_range(-2.6, 2.6), rng.randf_range(0.4, 1.9), 1.0, "freekick")
			elif d < 45.0 and absf(taker.pos.y - W * 0.5) > 12.0:
				var target = Vector2(goal.x - attacking_dir(team) * 8.0, W * 0.5 + rng.randf_range(-3.0, 3.0))
				restart["kick"] = {"kind": "cross", "routine": "direct" if direct else "worked",
					"indirect": indirect_fk, "distance": d, "aim": target}
				pass_ball(taker, target, true, null, "cross")
			else:
				var mate = _best_short_outlet(team, taker)
				restart["kick"] = {"kind": "pass", "routine": "direct" if direct else "worked",
					"indirect": indirect_fk, "distance": d, "aim": mate.pos if mate != null else taker.pos}
				if mate != null:
					pass_ball(taker, mate.pos + Vector2(attacking_dir(team) * 3.0, 0.0), false, mate)
				else:
					_claim_ball(taker)
		"penalty":
			restart["kick"] = {"kind": "penalty"}
			_take_penalty(taker, team)
		_:
			_claim_ball(taker)
	MatchPhaseConstraints.audit("kick", self)
	MatchPhaseOffside.audit(self, "exempt", {"kind": kind, "phases": phases_before})

func _take_penalty(taker: MatchPlayer, team: int) -> void:
	var side = 1.0 if rng.randf() < 0.5 else -1.0
	var aim_y = side * rng.randf_range(1.6, 3.3)
	var aim_z = rng.randf_range(0.3, 1.5)
	shoot_ball(taker, aim_y, aim_z, 0.92, "penalty")
	ball.pos = restart["pos"]
	phase = "play"
	_emit("penalty_taken", _narrate("penalty_taken", {"player": taker.name}), team, taker)
	_note_penalty_taken(taker, team)

func _best_throw_target(team: int, taker: MatchPlayer):
	var best = null
	var bs = -1e9
	for p in players:
		if p.team != team or p.sent_off or p.id == taker.id:
			continue
		var d: float = taker.pos.distance_to(p.pos)
		if d > 26.0:
			continue
		var s = -absf(d - 10.0) * 0.3 + nearest_opponent_dist(p.pos, p.team) * 0.6 + attacking_x(team, p.pos) * 0.01
		if s > bs:
			bs = s
			best = p
	return best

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

func _clear_long(taker: MatchPlayer, team: int) -> void:
	var aim = Vector2(L * 0.5 + attacking_dir(team) * 12.0, W * 0.5 + rng.randf_range(-16.0, 16.0))
	keeper_clear(taker, aim, false)


func _corner_aim(team: int, corner: Vector2 = Vector2(-1.0, -1.0)) -> float:
	var routine := "far_post"
	if manager != null:
		routine = manager.tactics_for(team).corner_routine()
	if routine == "short":
		return W * 0.5
	return MatchRestarts.corner_target(routine, corner).y
