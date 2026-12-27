extends "res://scripts/sim/match_engine/match_engine_restart_holds.gd"


func _start_restart(kind: String, team: int, pos: Vector2,
		indirect: bool = false, out_facts: Dictionary = {}, credited: bool = false) -> void:
	if phase == "goal":
		return
	_reset_duel()
	_note_penalty_clear()
	if kind == "goal_kick":
		pos = goal_kick_pos(team)
	elif kind == "penalty":
		pos = penalty_spot_pos(team)
	phase = "restart"
	possession_team = team
	possession_loose = false
	_advance_stoppage(team)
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
	var d := MatchRestartPace.wait_for(kind)
	match kind:
		"corner":
			stats[team]["corners"] += 1
			MatchStats.bump(momentum, team, "corner")
	_credit_stoppage(kind)
	restart = {"type": kind, "team": team, "pos": pos, "timer": d, "taker": taker.id if taker != null else -1,
		"base_delay": d, "wait": 0.0, "patience": MatchRestarts.patience(self, taker, kind, team), "called_wait": false,
		"indirect": indirect, "fresh": true, "credited": credited,
		"place_elapsed": 0.0, "place_clock": float(clock), "place_rng_ok": true}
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
	return MatchRestartSheet.find_taker(kind, team, pos, players, clock, recovery_until)


func _arrange_penalty(team: int, taker: MatchPlayer, pos: Vector2) -> void:
	MatchRestartSheet.arrange_penalty(players, team, taker, pos, attacking_dir(team),
		L, W, rng)

func _restart_text(kind: String, team: int, taker: MatchPlayer) -> String:
	var who: String = taker.name if taker != null else ""
	var steps := 0 if (kind == "goal_kick" and who == "") else 1
	return _narrate("restart", {"restart": kind, "team_short": teams[team]["data"]["short"],
		"taker": who, "waiting": false}, steps)

func _best_penalty_taker(t: int):
	return MatchRestartSheet.best_penalty_taker(players, t)

func _update_restart(dt: float) -> void:
	var rng_before: int = rng.state
	if not restart.is_empty():
		restart["place_elapsed"] = float(restart.get("place_elapsed", 0.0)) + dt
		restart["place_rng_ok"] = rng.state == rng_before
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
			if MatchRestartPace.earns_significant_restart(half, added, str(restart["type"]),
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
	_run_restart_kick(kind, team, taker)
	MatchPhaseConstraints.audit("kick", self)
	MatchPhaseOffside.audit(self, "exempt", {"kind": kind, "phases": phases_before})


func _run_restart_kick(kind: String, team: int, taker: MatchPlayer) -> void:
	if trace_enabled:
		_trace("restart_exec", MatchTrace.restart_fields(kind, team, restart["pos"], taker))
	match kind:
		"kickoff":
			_run_kickoff(team, taker)
		"throw_in":
			_run_throw_in(team, taker)
		"goal_kick":
			_run_goal_kick(team, taker)
		"corner":
			_run_corner(team, taker)
		"free_kick":
			_run_free_kick(team, taker)
		"penalty":
			restart["kick"] = {"kind": "penalty"}
			_take_penalty(taker, team)
		_:
			_claim_ball(taker)


func _run_kickoff(team: int, taker: MatchPlayer) -> void:
	var plan := MatchRestartSheet.kickoff_plan(players, taker, team,
		attacking_dir(team), rng)
	if str(plan["action"]) == "pass":
		pass_ball(taker, plan["target"])
	else:
		_claim_ball(taker)


func _run_throw_in(team: int, taker: MatchPlayer) -> void:
	var plan := MatchRestartSheet.throw_in_plan(players, taker, team,
		attacking_dir(team))
	if str(plan["action"]) == "pass":
		pass_ball(taker, plan["target"], bool(plan["lofted"]), plan["mate"], "pass",
			bool(plan["mark_offside"]))
	else:
		_claim_ball(taker)
	ball.last_play_kind = str(plan["play_kind"])


func _run_goal_kick(team: int, taker: MatchPlayer) -> void:
	var plan := MatchRestartSheet.goal_kick_plan(players, taker, team,
		attacking_dir(team), style_of(team), rng)
	if str(plan["action"]) == "pass":
		pass_ball(taker, plan["target"], false, plan["mate"], "pass", false)
	else:
		keeper_clear(taker, plan["aim"], false)


func _run_corner(team: int, taker: MatchPlayer) -> void:
	var routine := "far_post"
	if manager != null:
		routine = manager.tactics_for(team).corner_routine()
	var plan := MatchRestartSheet.corner_plan(players, taker, team,
		attacking_dir(team), restart["pos"], routine, rng)
	restart["kick"] = {"kind": plan["kind"], "routine": plan["routine"],
		"aim": plan["aim"]}
	if str(plan["kind"]) == "pass":
		pass_ball(taker, plan["aim"], false, plan["mate"], "pass", false)
	else:
		pass_ball(taker, plan["aim"], true, null, "cross", false)
	if bool(plan["counts_cross"]):
		stats[team]["crosses"] = stats[team].get("crosses", 0) + 1


func _run_free_kick(team: int, taker: MatchPlayer) -> void:
	var direct: bool = manager == null \
		or manager.tactics_for(team).free_kick_routine() == "direct"
	var plan := MatchRestartSheet.free_kick_plan(players, taker, team,
		attacking_dir(team), bool(restart.get("indirect", false)), direct, rng)
	restart["kick"] = {"kind": plan["kind"], "routine": plan["routine"],
		"indirect": plan["indirect"], "distance": plan["distance"],
		"aim": plan["aim"]}
	match str(plan["kind"]):
		"shoot":
			shoot_ball(taker, plan["aim_y"], plan["aim_z"], 1.0, "freekick")
		"cross":
			pass_ball(taker, plan["aim"], true, null, "cross")
		_:
			if plan["mate"] != null:
				pass_ball(taker, plan["target"], false, plan["mate"])
			else:
				_claim_ball(taker)


func _take_penalty(taker: MatchPlayer, team: int) -> void:
	var plan := MatchRestartSheet.penalty_plan(rng)
	shoot_ball(taker, plan["aim_y"], plan["aim_z"], float(plan["power"]), "penalty")
	ball.pos = restart["pos"]
	phase = "play"
	_emit(str(plan["event"]),
		_narrate(str(plan["event"]), {"player": taker.name}), team, taker)
	_note_penalty_taken(taker, team)


func _best_short_outlet(team: int, taker: MatchPlayer):
	return MatchRestartSheet.best_short_outlet(players, team, taker,
		attacking_dir(team))


func keeper_clear(p: MatchPlayer, aim: Vector2, mark_offside: bool = true) -> void:
	var landing: Vector2 = MatchRestartSheet.keeper_clear_point(
		p.pos, p.gk, aim, rng)
	clear_ball(p, landing, mark_offside)


func _corner_aim(team: int, corner: Vector2 = Vector2(-1.0, -1.0)) -> float:
	var routine := "far_post"
	if manager != null:
		routine = manager.tactics_for(team).corner_routine()
	return MatchRestartSheet.corner_aim(routine, corner, W)
