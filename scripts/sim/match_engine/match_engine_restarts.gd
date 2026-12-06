extends "res://scripts/sim/match_engine/match_engine_decider.gd"


const THROW_IN_STANDOFF := 2.0
const THROW_IN_MARGIN := 0.35


func _start_restart(kind: String, team: int, pos: Vector2, delay: float = -1.0,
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
	offside_phase_team = -1
	offside_active = false
	for q in players:
		q.offside_flag = false
	var taker = null
	if kind == "goal_kick":
		taker = _gk_of(team)
	elif kind == "penalty":
		taker = _best_penalty_taker(team)
	else:
		taker = _nearest_teammate_to(pos, team, kind == "goal_kick")
	var d = 2.2
	if delay > 0.0:
		d = delay
	match kind:
		"throw_in":
			d = 1.5
		"corner":
			stats[team]["corners"] += 1
			MatchStats.bump(momentum, team, "corner")
			d = 3.2
		"goal_kick":
			d = 2.4
		"free_kick":
			d = 2.8
		"penalty":
			d = 3.6
	_credit_stoppage(kind)
	restart = {"type": kind, "team": team, "pos": pos, "timer": d, "taker": taker.id if taker != null else -1,
		"base_delay": d, "wait": 0.0, "patience": MatchRestarts.patience(self, taker, kind, team), "called_wait": false,
		"indirect": indirect}
	if not out_facts.is_empty():
		restart["out"] = out_facts.duplicate(true)
	restart_timer = d
	if kind in ["free_kick", "corner"]:
		var min_d = 9.15
		for q in players:
			if q.team == team or q.sent_off:
				continue
			var dq: float = q.pos.distance_to(pos)
			if dq < min_d:
				var away: Vector2 = (q.pos - pos).normalized()
				if away.length() < 0.1:
					away = Vector2(0, 1)
				q.pos = pos + away * (min_d + 0.4)
	elif kind == "throw_in":
		_hold_throw_in(pos, team)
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


func _hold_throw_in(pos: Vector2, team: int) -> void:
	for q in players:
		if q.team == team or q.sent_off:
			continue
		var off: Vector2 = q.pos - pos
		if off.length() < THROW_IN_STANDOFF:
			if off.length() < 0.1:
				off = Vector2(0.0, -1.0 if pos.y < W * 0.5 else 1.0)
			off = off.normalized()
			q.pos = pos + off * (THROW_IN_STANDOFF + THROW_IN_MARGIN)
			q.target = q.pos
			continue
		var radius: float = maxf(off.length(), THROW_IN_STANDOFF + THROW_IN_MARGIN)
		var aim: Vector2 = q.target - pos
		if aim.length() >= radius:
			continue
		if aim.length() < 0.1:
			aim = off
		q.target = pos + aim.normalized() * radius


func _arrange_penalty(team: int, taker: Player, pos: Vector2) -> void:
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

func _restart_text(kind: String, team: int, taker: Player) -> String:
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
	if str(restart.get("type", "")) == "throw_in":
		_hold_throw_in(restart["pos"], int(restart["team"]))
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
	var box_x = L - 8.0 if corner.x > L * 0.5 else 8.0
	var spots = [Vector2(box_x, 30.0), Vector2(box_x, 38.0), Vector2(box_x + (6.0 if corner.x > L * 0.5 else -6.0), 34.0), Vector2(box_x - (3.0 if corner.x > L * 0.5 else -3.0), 27.0)]
	var idx = 0
	for p in players:
		if p.team != team or p.sent_off or p.is_gk:
			continue
		if idx < spots.size() and (p.role in ["ST", "RCB", "LCB", "CAM", "RW", "LW", "RDM", "LDM"]):
			p.target = spots[idx]
			idx += 1

func _execute_restart() -> void:
	var kind: String = restart["type"]
	var team: int = restart["team"]
	var phases_before: int = int(offside_phases)
	var taker = by_id.get(restart.get("taker", -1), null)
	if taker == null or taker.sent_off:
		taker = _nearest_teammate_to(restart["pos"], team, true)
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
			var target = Vector2(L - 7.5 if restart["pos"].x > L * 0.5 else 7.5, _corner_aim(team) + rng.randf_range(-1.5, 1.5))
			var short: bool = manager != null and manager.tactics_for(team).corner_routine() == "short"
			var near = _nearest_teammate_to(restart["pos"] + Vector2(-attacking_dir(team) * 6.0, 0.0), team, false, taker.id)
			if short and near != null:
				pass_ball(taker, near.pos, false, near, "pass", false)
			else:
				pass_ball(taker, target, true, null, "cross", false)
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
				shoot_ball(taker, rng.randf_range(-2.6, 2.6), rng.randf_range(0.4, 1.9), 1.0, "freekick")
			elif d < 45.0 and absf(taker.pos.y - W * 0.5) > 12.0:
				var target = Vector2(goal.x - attacking_dir(team) * 8.0, W * 0.5 + rng.randf_range(-3.0, 3.0))
				pass_ball(taker, target, true, null, "cross")
			else:
				var mate = _best_short_outlet(team, taker)
				if mate != null:
					pass_ball(taker, mate.pos + Vector2(attacking_dir(team) * 3.0, 0.0), false, mate)
				else:
					_claim_ball(taker)
		"penalty":
			_take_penalty(taker, team)
		_:
			_claim_ball(taker)
	MatchPhaseOffside.audit(self, "exempt", {"kind": kind, "phases": phases_before})

func _take_penalty(taker: Player, team: int) -> void:
	var side = 1.0 if rng.randf() < 0.5 else -1.0
	var aim_y = side * rng.randf_range(1.6, 3.3)
	var aim_z = rng.randf_range(0.3, 1.5)
	shoot_ball(taker, aim_y, aim_z, 0.92, "penalty")
	ball.pos = restart["pos"]
	phase = "play"
	_emit("penalty_taken", _narrate("penalty_taken", {"player": taker.name}), team, taker)
	_note_penalty_taken(taker, team)

func _best_throw_target(team: int, taker: Player):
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

func _best_short_outlet(team: int, taker: Player):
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


func keeper_clear(p: Player, aim: Vector2, mark_offside: bool = true) -> void:
	var s: float = MatchKicking.scatter(p.gk)
	var landing: Vector2 = aim
	if s > 0.0:
		landing = MatchKicking.landing(p.gk, p.pos, aim, rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
	else:
		landing = MatchKicking.aim_point(p.gk, p.pos, aim)
	clear_ball(p, landing, mark_offside)

func _clear_long(taker: Player, team: int) -> void:
	var aim = Vector2(L * 0.5 + attacking_dir(team) * 12.0, W * 0.5 + rng.randf_range(-16.0, 16.0))
	keeper_clear(taker, aim, false)


func _corner_aim(team: int) -> float:
	var routine := "far_post"
	if manager != null:
		routine = manager.tactics_for(team).corner_routine()
	match routine:
		"near_post":
			return W * 0.5 - 5.5
		"short":
			return W * 0.5
	return W * 0.5 + 5.5
