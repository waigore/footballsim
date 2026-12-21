extends "res://scripts/sim/match_engine/match_engine_play.gd"


func _check_rules() -> void:
	if out_of_play:
		return
	if ball.pos.x <= 0.0 or ball.pos.x >= L:
		var at_left: bool = ball.pos.x <= 0.0
		var goal_line: float = 0.0 if at_left else L
		var goal_team: int = defending_team(ball.pos)
		if goal_team < 0:
			return
		var cross := MatchStats.goal_plane_point(
			ball.pos, ball.vel, ball.z, ball.vz, goal_line)
		var verdict := MatchGoalLineSheet.verdict(cross, W * 0.5, GOAL_W, GOAL_H,
			ball.shot_branch, ball.planned_goal)
		goal_line_audit = {
			"cross": cross, "verdict": verdict, "shot_branch": ball.shot_branch,
			"planned_goal": ball.planned_goal, "goal_line": goal_line,
			"goal_team": goal_team, "last_touch_team": int(ball.last_touch_team),
		}
		MatchPhaseConstraints.audit("goal_line", self)
		if verdict == "goal_mouth":
			_resolve_goal_mouth(goal_team, cross)
			return
		if (verdict == "post" or verdict == "bar") \
				and _woodwork(goal_team, verdict, goal_line, cross):
			return
		_goal_line_out(goal_team, goal_line, cross.x)
		return
	if ball.pos.y <= 0.0 or ball.pos.y >= W:
		_lock_ball_out()
		return


func _resolve_goal_mouth(goal_team: int, cross: Vector2) -> void:
	var carrier = by_id.get(ball.owner_id, null) if ball.owner_id >= 0 else null
	var carried := MatchKeeperSheet.goal_line_carrier_scores(ball, carrier, goal_team)
	if bool(carried["scored"]):
		if bool(carried["attacker_shot"]):
			stats[carrier.team]["xg"] += 0.85
			stats[carrier.team]["shots"] += 1
			stats[carrier.team]["on_target"] += 1
			if trace_enabled:
				_trace("shot", MatchTrace.shot_fields(carrier, "carried", 0.85, ball))
		_score_goal(goal_team)
		return
	var was_shot: bool = ball.shot_team >= 0 and not ball.shot_saved
	var gk = _gk_of(goal_team)
	if gk != null:
		var cross_y: float = cross.x
		var save_p: float = ball.shot_save_p
		if save_p < 0.0:
			save_p = line_save_chance(gk, goal_team, cross_y, ball.vel.length())
		gk_debug.append("GOALCHECK reach_p=%.2f z=%.1f speed=%.1f" % [save_p, ball.z, ball.vel.length()])
		var contact := keeper_contact(gk, goal_team, cross_y)
		if MatchKeeperSheet.keeper_line_hold(save_p, bool(contact["reachable"]),
				ball.planned_goal, rng.randf()):
			var incoming_speed: float = ball.vel.length()
			MatchKeeperSheet.place_line_save(gk, ball, contact, ball.vel,
				attacking_dir(gk.team), rng.randf())
			ball.shot_team = -1
			ball.shot_saved = true
			ball.shot_save_p = -1.0
			ball.shot_branch = ""
			gk.cooldown = 0.5
			if was_shot:
				gk.stats["saves"] += 1
				stats[goal_team]["saves"] += 1
				if trace_enabled:
					_trace("save", MatchTrace.save_fields(gk, "goal_line", ball))
				_emit("save", _narrate("save", {"player": gk.name, "credit": _shot_credit(gk), "how": "goal_line", "xg": ball.shot_xg}), goal_team, gk)
				_flash(1.0)
			MatchKeeperSheet.audit_contact_save(contact, true, incoming_speed, ball.vel.length())
			return
		MatchKeeperSheet.audit_contact_save(contact, false)
	_score_goal(goal_team)


func _score_goal(conceding_team: int, end_period: bool = false) -> void:
	_reset_duel()
	var credit := _credit_goal(conceding_team)
	var scoring_team: int = int(credit["scoring_team"])
	var scorer = credit["scorer"]
	var own_goal: bool = bool(credit["own_goal"])
	var penalty: bool = bool(credit["penalty"])
	var assister = credit["assister"]
	phase = "goal"
	goal_timer = 3.4
	ball.planned_goal = false
	ball.owner_id = -1
	ball.vel *= 0.2
	ball.vz = 0.0
	ball.z = 0.0
	ball.spin = 0.0
	ball.shot_team = -1
	_resolve_goal_net()
	_credit_stoppage("goal")
	_advance_stoppage(scoring_team)
	var goal_extra := MatchGoalSheet.goal_extra(own_goal, penalty, assister)
	_emit("goal", _narrate("goal", {"player": scorer.name if scorer != null else "Unknown",
		"assist": str(last_goal.get("assist", "")), "own_goal": own_goal,
		"penalty": penalty,
		"team_short": teams[scoring_team]["data"]["short"],
		"other_short": teams[conceding_team]["data"]["short"],
		"home_short": teams[0]["data"]["short"], "away_short": teams[1]["data"]["short"],
		"home_goals": score[0], "away_goals": score[1],
		"minute": minute_of(clock)}, 0 if own_goal else 1), scoring_team, scorer,
		goal_extra)
	flash = 1.0
	var hub: Vector2 = scorer.pos if scorer != null and not own_goal else ball.pos
	MatchGoalSheet.celebration(players, scoring_team,
		scorer.id if scorer != null else -1, hub)
	_flash(1.0)
	if not directed:
		manager.on_event("goal", {"team": scoring_team})
	if scorer != null:
		if own_goal:
			_add_involvement(scorer, "own_goal", "Own goal", scorer.pos)
		else:
			_add_involvement(scorer, "goal", "Goal", scorer.pos)
	ball.assist_id = -1
	if end_period:
		kickoff_after_period_goal = false
	MatchPhaseConstraints.audit("goal", self)


func _credit_goal(conceding_team: int) -> Dictionary:
	var scoring_team: int = 1 - conceding_team
	var credit := MatchGoalSheet.scorer_of(ball, by_id, conceding_team)
	var scorer = credit["scorer"]
	var own_goal: bool = bool(credit["own_goal"])
	var penalty: bool = bool(penalty_live) and penalty_live_team == scoring_team
	score[scoring_team] += 1
	teams[scoring_team]["score"] = score[scoring_team]
	stats[scoring_team]["goals"] += 1
	var scorer_name = "Unknown"
	var assister = null
	if own_goal:
		scorer_name = scorer.name
		scorer.stats["own_goals"] = scorer.stats.get("own_goals", 0) + 1
		var helper_id: int = int((ball.last_touch_by_team as Array)[scoring_team])
		var helper_time: float = float((ball.last_touch_time_by_team as Array)[scoring_team])
		assister = MatchGoalSheet.assister_for(scorer, by_id.get(helper_id, null),
			scoring_team, clock - helper_time)
		if verbose:
			var recent := []
			for i in range(maxi(0, events.size() - 4), events.size()):
				recent.append(events[i]["type"])
			_vlog("OWNGOAL %s gk=%s team=%d conceding=%d pos=(%.1f,%.1f) vel=(%.1f,%.1f) z=%.2f lasttouch=%.1fs shot_team=%d dirs=%d/%d recent=%s" % [scorer.name, str(scorer.is_gk), scorer.team, conceding_team, ball.pos.x, ball.pos.y, ball.vel.x, ball.vel.y, ball.z, clock - ball.last_touch_time, ball.shot_team, teams[0]["dir"], teams[1]["dir"], str(recent)])
	elif scorer != null:
		scorer_name = scorer.name
		scorer.stats["goals"] += 1
		scorer.celebrate = 3.0
		assister = MatchGoalSheet.assister_for(scorer, by_id.get(int(ball.assist_id), null),
			scoring_team, clock - float(ball.assist_time))
	if assister != null:
		assister.stats["assists"] += 1
		_add_involvement(assister, "assist", "Assist for %s" % scorer_name, assister.pos)
	last_goal = MatchGoalSheet.goal_record(scoring_team, conceding_team, scorer_name,
		assister, own_goal, penalty, minute_of(clock))
	return {"scoring_team": scoring_team, "scorer": scorer, "own_goal": own_goal,
		"penalty": penalty, "assister": assister}


func _woodwork(goal_team: int, frame: String, goal_line: float, cross: Vector2) -> bool:
	var shooting: int = 1 - goal_team
	var shooter = by_id.get(ball.last_touch_id, null)
	var incoming: Vector2 = ball.vel
	var shot_branch: String = ball.shot_branch
	var planned_goal: bool = ball.planned_goal
	var before: int = int(stats[shooting].get("woodwork", 0))
	var credit := MatchGoalLineSheet.woodwork_credit(stats[shooting], shooting, ball.last_touch_team)
	var after: int = int(stats[shooting].get("woodwork", 0))
	woodwork_audit = {
		"goal_team": goal_team, "frame": frame, "goal_line": goal_line, "cross": cross,
		"shot_branch": shot_branch, "planned_goal": planned_goal,
		"last_touch_team": int(ball.last_touch_team), "credited": bool(credit["credited"]),
		"incoming_vel": incoming, "woodwork_before": before, "woodwork_after": after,
	}
	if not bool(credit["credited"]):
		MatchPhaseConstraints.audit("woodwork", self)
		return false
	var across := 0.0
	if frame != "bar":
		across = rng.randf_range(1.5, 4.0)
	var rebound := MatchGoalLineSheet.woodwork_rebound(frame, cross.x, incoming, cross.y,
		ball.vz, goal_line, L, W, GOAL_H, pitch_x(goal_team, 0.55), across)
	var pos: Vector2 = rebound["pos"]
	var vel: Vector2 = rebound["vel"]
	ball.pos = pos
	ball.z = float(rebound["z"])
	ball.vz = float(rebound["vz"])
	ball.vel = vel
	var cleared := MatchGoalLineSheet.shot_cleared_state()
	ball.shot_team = int(cleared["shot_team"])
	ball.shot_saved = bool(cleared["shot_saved"])
	ball.shot_save_p = float(cleared["shot_save_p"])
	ball.shot_branch = str(cleared["shot_branch"])
	ball.planned_goal = bool(cleared["planned_goal"])
	ball.loose_t = float(cleared["loose_t"])
	woodwork_audit["rebound_pos"] = pos
	woodwork_audit["rebound_vel"] = vel
	woodwork_audit["shot_cleared"] = ball.shot_team < 0 and ball.shot_branch == "" \
		and not ball.planned_goal
	woodwork_audit["ball_branch"] = ball.shot_branch
	woodwork_audit["ball_planned_goal"] = ball.planned_goal
	woodwork_audit["out_of_play"] = out_of_play
	if trace_enabled:
		_trace("woodwork", {"variant": frame, "player": MatchTrace.pid(shooter), "team": shooting, "cross": cross, "incoming": incoming, "rebound_pos": pos, "rebound_vel": vel})
	if shooter != null:
		_add_involvement(shooter, "woodwork", "Off the %s" % frame, shooter.pos)
	_emit(str(credit["event"]), _narrate("woodwork", {"player": shooter.name if shooter != null else "The shot", "frame": frame}),
		shooting, shooter)
	_flash(0.6)
	MatchPhaseConstraints.audit("woodwork", self)
	return true

func _goal_line_out(defending_team: int, goal_line: float, cross_y: float) -> void:
	var y := clampf(cross_y, 0.0, W)
	_lock_out({"line": "goal_line", "axis": "x", "side": goal_line,
		"cross": Vector2(goal_line, y)}, defending_team)

func _offside(p, reason: String = "play") -> void:
	if not p.offside_flag:
		return
	stats[p.team]["offsides"] += 1
	p.stats["offsides"] = int(p.stats.get("offsides", 0)) + 1
	offside_whistles += 1
	_emit("offside", _narrate("offside", {"player": p.name}), p.team, p)
	_add_involvement(p, "offside", "Caught offside", p.pos)
	_clear_offside()
	var spot: Vector2 = p.pos
	_start_restart("free_kick", 1 - p.team, spot, true)
	MatchPhaseOffside.audit(self, "whistle", {"player": p.id, "reason": reason})

func _update_possession(dt: float) -> void:
	if ball.owner_id >= 0:
		var p = by_id.get(ball.owner_id, null)
		if p != null:
			possession_team = p.team
			possession_loose = false
	elif ball.last_touch_team >= 0 and ball.vel.length() < 6.0:
		possession_team = ball.last_touch_team
		possession_loose = true
	stats[0]["possession"] += dt if possession_team == 0 else 0.0
	stats[1]["possession"] += dt if possession_team == 1 else 0.0


	var fade: float = MatchStats.decay(dt)
	momentum[0] = float(momentum[0]) * fade
	momentum[1] = float(momentum[1]) * fade

func _update_trails(dt: float) -> void:
	if not record_trails:
		return
	for p in players:
		p.trail_t += dt
		if p.trail_t >= 1.0:
			p.trail_t = 0.0
			p.trail.append(p.pos)
			if p.trail.size() > 6200:
				p.trail.pop_front()
