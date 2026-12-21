extends "res://scripts/sim/match_engine/match_engine_kicks.gd"


func _ball_physics(dt: float, goal_mode: bool = false) -> void:
	if goal_mode:
		ball.z = 0.0
		ball.vz = 0.0
		ball.spin = 0.0
	if ball.owner_id >= 0:
		var p = by_id.get(ball.owner_id, null)
		if p == null:
			ball.owner_id = -1
		else:
			var lead = 0.55 + 0.18 * sin(clock * 9.0 + p.id)
			var ahead = p.facing * lead + p.vel * 0.045
			if p.is_gk:
				ahead = Vector2(float(attacking_dir(p.team)), 0.0) * lead
			var target = p.pos + ahead
			if p.is_gk:
				target.x = clampf(target.x, 0.45, L - 0.45)
				target.y = clampf(target.y, 0.45, W - 0.45)
			ball.pos = ball.pos.lerp(target, clampf(dt * 16.0, 0.0, 1.0))
			ball.vel = p.vel
			ball.z = 0.0
			ball.vz = 0.0
			return
	if ball.z > 0.001 or ball.vz > 0.0:
		ball.vz -= 9.81 * dt
		ball.z += ball.vz * dt

		if absf(ball.spin) > 0.01:
			var perp = Vector2(-ball.vel.y, ball.vel.x).normalized()
			ball.vel += perp * ball.spin * 0.35 * dt
		ball.vel *= (1.0 - 0.055 * dt)
		if ball.z <= 0.0:
			ball.z = 0.0
			if ball.vz < -0.6:
				ball.vz = -ball.vz * 0.48
				ball.vel *= 0.88
				ball.pos += ball.vel * dt
			else:
				ball.vz = 0.0
	else:
		var sp = ball.vel.length()
		if sp > 0.01:
			var dec = 0.95 + 0.055 * sp
			var ns = maxf(0.0, sp - dec * dt)
			ball.vel = ball.vel.normalized() * ns
		else:
			ball.vel = Vector2.ZERO
		ball.spin *= (1.0 - 2.2 * dt)
	if not goal_mode:
		ball.pos += ball.vel * dt
	else:
		ball.pos += ball.vel * dt * 0.55
		_resolve_goal_net()


func goal_net_frame() -> Dictionary:
	var conceded := int(last_goal.get("conceded_by", -1))
	if conceded >= 0 and conceded <= 1:
		return {"line": own_goal_pos(conceded).x, "out": -float(attacking_dir(conceded))}
	var line := 0.0 if ball.pos.x <= L * 0.5 else L
	return {"line": line, "out": -1.0 if line <= 0.0 else 1.0}


func _resolve_goal_net() -> void:
	var frame: Dictionary = goal_net_frame()
	var stepped: Dictionary = MatchGoalLineSheet.net_step(ball.pos, ball.vel,
		float(frame["line"]), float(frame["out"]), W, GOAL_W, GOAL_D,
		MatchPitchSheet.GOAL_NET_INSET)
	var pos: Vector2 = stepped["pos"]
	var vel: Vector2 = stepped["vel"]
	ball.pos = pos
	ball.vel = vel

func _ball_interactions(dt: float) -> void:
	if out_of_play:
		return
	_lock_ball_out()
	if out_of_play:
		return
	if ball.pos.x <= 0.0 or ball.pos.x >= L:
		return
	_check_keeper_eight()
	if out_of_play or phase != "play":
		return
	if ball.planned_goal:
		return
	var owned_at_entry := _settle_possession(dt)
	var in_flight := _ball_in_flight()
	if not owned_at_entry:
		_try_loose_control(in_flight)
	if ball.owner_id >= 0:
		_smother_carrier()
		if ball.owner_id >= 0:
			return
	_claim_keeper_window(in_flight)
	_resolve_shot_block()
	_scatter_loose_crowd()
	_resolve_aerial()

func _settle_possession(dt: float) -> bool:
	_clear_keeper_feet_guard()
	var owned_at_entry: bool = ball.owner_id >= 0
	if owned_at_entry:
		var own = by_id.get(ball.owner_id, null)
		if own == null or own.pos.distance_to(ball.pos) > 2.4:
			ball.owner_id = -1
		else:
			ball.loose_t = 0.0
			if _keeper_held(own):
				MatchKeeperChecks.audit("hold", {"holding": true, "stripped": false})
				return owned_at_entry
			if own.is_gk and in_penalty_box(own.pos, own.team) \
					and keeper_feet_guard_id != own.id:
				_arm_keeper_feet_guard(own)
			if _keeper_feet_protected(own):
				MatchKeeperChecks.audit("contest", {"protected": true, "stripped": false,
					"touch_transferred": false})
			for q in players:
				if q.team == own.team or q.sent_off or q.is_gk or q.cooldown > 0.0:
					continue
				if clip_guard >= 0 and q.team != clip_guard and own.team == clip_guard:
					continue
				if q.pos.distance_to(own.pos) < 1.85:
					_attempt_tackle(q, own)
					if int(ball.owner_id) != int(own.id):
						break
	else:
		ball.loose_t += dt
	return owned_at_entry

func _ball_in_flight() -> bool:
	return ball.shot_team >= 0 and ball.vel.length() > 14.0

func _try_loose_control(in_flight: bool) -> void:
	for p in players:
		if p.sent_off or p.cooldown > 0.0 or in_flight:
			continue
		if p.is_gk:
			continue
		var dx = p.pos.x - ball.pos.x
		if absf(dx) > 2.2:
			continue
		var d = p.pos.distance_to(ball.pos)
		var cr = Attrs.control_radius(p)
		if d <= cr and ball.z < 2.1:
			if ball.owner_id >= 0:
				continue
			if clip_guard >= 0 and p.team != clip_guard \
					and ball.last_touch_team == clip_guard:
				continue
			_try_control(p, d)

func _check_keeper_eight() -> void:
	if ball.owner_id < 0:
		return
	var gk = by_id.get(ball.owner_id, null)
	if gk == null or not gk.is_gk or gk.hand_since < 0.0:
		return
	var held: float = clock - gk.hand_since
	if held <= MatchKeeperChecks.EIGHT_SECONDS:
		return
	var attack: int = 1 - gk.team
	var own_x: float = own_goal_pos(gk.team).x
	var near_y: float = 0.0 if gk.pos.y <= W * 0.5 else W
	gk.hand_since = -1.0
	gk.has_ball = false
	ball.owner_id = -1
	ball.vel = Vector2.ZERO
	ball.vz = 0.0
	ball.z = 0.0
	_flash(0.4)
	_emit("handball", _narrate("handball", {"player": gk.name, "penalty": false}), attack, gk)
	_start_restart("corner", attack, Vector2(own_x, near_y))
	MatchKeeperChecks.audit("eight", {"hands_used": true, "hand_seconds": held,
		"restart": "corner", "corner_side_ok": true})


func _claim_keeper_window(in_flight: bool) -> void:
	var def_team := defending_team(ball.pos)
	var kgk = _gk_of(def_team)
	var keeper_guard: bool = clip_guard >= 0 and def_team != clip_guard
	if MatchKeeperSheet.can_claim_loose(kgk, ball, in_flight, keeper_guard):
		var d: float = kgk.pos.distance_to(ball.pos)
		if keeper_hand_offence(kgk) == "":
			MatchKeeperChecks.audit("decide", {"attempted_illegal": false})
			_gk_claim(kgk, d)
		else:
			MatchKeeperChecks.audit("decide", {"attempted_illegal": false})
			_try_control(kgk, d)

func _resolve_shot_block() -> void:
	var phase: Dictionary = offside_keep_snapshot()
	var res := MatchDuelSheet.resolve_shot_block(players, ball, clock,
		Callable(self, "attacking_dir"), HANDBALL_P, rng)
	var outcome: String = str(res["outcome"])
	if outcome == "handball":
		_award_handball(res["player"])
	elif outcome == "block":
		var q = res["player"]
		_note_touch(q)
		_emit("block", _narrate("block", {"player": q.name, "shooter": _last_kicker_name(q.team)}), q.team, q)
		_flash(0.35)
		_audit_contact_block(float(res["origin_distance"]), float(res["stretch"]))
		if not phase.is_empty():
			MatchPhaseOffside.audit(self, "keep", phase)


func _tick_duel() -> void:
	if directed:
		return
	var a: int = int(duel_state.get("a", -1))
	var b: int = int(duel_state.get("b", -1))
	if a < 0 or b < 0:
		return
	var pa = by_id.get(a, null)
	var pb = by_id.get(b, null)
	if pa == null or pb == null or pa.sent_off or pb.sent_off:
		_reset_duel(false, "", "invalid")
		return
	var owner = by_id.get(ball.owner_id, null) if ball.owner_id >= 0 else null
	var owner_in_pair: bool = owner != null and (owner.id == a or owner.id == b)
	if owner_in_pair and pa.pos.distance_to(pb.pos) > MatchContact.DUEL_SEPARATION:
		_reset_duel(false, "", "separation")
		return
	if owner_in_pair and clock - float(duel_state.get("touched", clock)) \
			> MatchContact.DUEL_HOLD_RESET:
		_reset_duel(false, "", "hold")
		return
	var elapsed: float = clock - float(duel_state.get("started", clock))
	if MatchContact.duel_due(elapsed, int(duel_state.get("transfers", 0))):
		_resolve_duel_backstop(pa, pb, owner_in_pair)


func _resolve_duel_backstop(pa: MatchPlayer, pb: MatchPlayer,
		owner_in_pair: bool) -> void:
	var foul: bool = owner_in_pair and rng.randf() < MatchContact.DUEL_FOUL_SHARE
	if foul:
		var victim = pa if ball.owner_id == pa.id else pb
		var challenger = pb if victim == pa else pa
		_reset_duel(true, "foul", "backstop")
		_award_foul(challenger, victim)
		return
	var owner = by_id.get(ball.owner_id, null) if ball.owner_id >= 0 else null
	if owner != null:
		owner.has_ball = false
	ball.owner_id = -1
	var mid: Vector2 = (pa.pos + pb.pos) * 0.5
	var def_team: int = defending_team(ball.pos)
	var own_box: bool = def_team >= 0 and in_penalty_box(ball.pos, def_team)
	var own_goal: Vector2 = own_goal_pos(def_team) if def_team >= 0 else Vector2.ZERO
	var dir: Vector2 = MatchContact.duel_clear_direction(ball.pos, mid,
		attacking_dir(possession_team), own_goal, own_box,
		rng.randf_range(-MatchContact.DUEL_SPREAD, MatchContact.DUEL_SPREAD))
	ball.vel = dir * rng.randf_range(MatchContact.DUEL_CLEAR_SPEED_MIN,
		MatchContact.DUEL_CLEAR_SPEED_MAX)
	ball.vz = rng.randf_range(MatchContact.DUEL_CLEAR_VZ_MIN, MatchContact.DUEL_CLEAR_VZ_MAX)
	ball.z = MatchContact.DUEL_CLEAR_Z
	ball.spin = 0.0
	ball.shot_team = -1
	ball.planned_goal = false
	ball.assist_id = -1
	pa.cooldown = maxf(pa.cooldown, MatchContact.DUEL_CLEAR_LOCKOUT)
	pb.cooldown = maxf(pb.cooldown, MatchContact.DUEL_CLEAR_LOCKOUT)
	possession_loose = true
	_reset_duel(true, "clear", "backstop", {
		"clear_speed": ball.vel.length(), "clear_z": ball.z, "clear_vz": ball.vz,
		"clear_mid_dot": dir.dot((ball.pos - mid).normalized())
			if (ball.pos - mid).length() > 0.0001 else 0.0,
		"own_box": own_box,
		"clear_own_goal_dot": dir.dot((ball.pos - own_goal).normalized())
			if (own_box and (ball.pos - own_goal).length() > 0.0001) else 0.0,
	})


func _audit_contact_block(origin_distance: float, stretch: float) -> void:
	if not MatchContactConstraints.enabled:
		return
	MatchContactConstraints.audit("block", {
		"reachable": true, "blocked": true, "mutated": true,
		"stretch": stretch, "origin_distance": origin_distance, "origin_gap": 0.0,
	})


func _scatter_loose_crowd() -> void:
	var def_team := defending_team(ball.pos)
	var in_six: bool = def_team >= 0 and in_six_yard_box(ball.pos, def_team)
	var def_dir: int = attacking_dir(def_team) if def_team >= 0 else 1
	MatchDuelSheet.scatter_loose_crowd(players, ball, def_team, in_six, def_dir, L, rng)

func _resolve_aerial() -> void:
	var winner := MatchDuelSheet.aerial_winner(players, ball, clip_guard)
	if winner != null:
		_header(winner)
