extends "res://scripts/sim/match_engine/match_engine_duels.gd"


const PARRY_WIDE := 0.85


static func parry_away(attack_dir: int, ball_y: float, field_width: float) -> Vector2:
	var wide: float = -1.0 if ball_y < field_width * 0.5 else 1.0
	return Vector2(float(attack_dir), PARRY_WIDE * wide).normalized()


func _try_control(p, d: float) -> void:
	var speed = ball.vel.length()
	var q = Attrs.first_touch_quality(p)
	var pressure = pressure_on(p)
	var chance := clampf(0.80 + q * 0.26 - speed * 0.006 - pressure * 0.09, 0.42, 0.99)
	if p.offside_flag:
		_offside(p)
		return
	if _penalty_touch_by(p):
		return
	if rng.randf() > chance:
		if verbose:
			_vlog("MISCONTROL %s (speed %.1f chance %.2f)" % [p.name, speed, chance])
		var ang = rng.randf_range(-1.2, 1.2)
		ball.vel = (p.facing.rotated(ang) * rng.randf_range(2.0, 5.0))
		ball.shot_team = -1
		ball.planned_goal = false
		_note_touch(p)
		p.cooldown = 0.25
		return
	_claim_ball(p)
	if speed > 11.0 and p.team == possession_team:
		p.stats["touches"] += 1


func _claim_ball(p) -> void:
	if _penalty_touch_by(p):
		return
	var ledger := MatchStatsSheet.claim_ledger({
		"last_touch_team": ball.last_touch_team,
		"last_touch_id": ball.last_touch_id,
		"assist_id": ball.assist_id,
		"assist_time": ball.assist_time,
		"shot_team": ball.shot_team,
		"speed": ball.vel.length(),
	}, p.team, p.id, clock)
	var passer = by_id.get(int(ledger["passer_id"]), null) if bool(ledger["completed_pass"]) else null
	MatchStatsSheet.apply_claim(ledger, stats[p.team], passer.stats if passer != null else null, p.stats)
	if bool(ledger["clear_assist"]):
		ball.assist_id = -1
	ball.shot_team = -1
	if bool(ledger["intercepted"]):
		_add_involvement(p, "interception", "Interception", p.pos)
	ball.owner_id = p.id
	ball.pos = p.pos + p.facing * 0.45
	ball.pos.x = clampf(ball.pos.x, 0.35, L - 0.35)
	ball.pos.y = clampf(ball.pos.y, 0.35, W - 0.35)
	ball.vel = Vector2.ZERO
	ball.z = 0.0
	ball.vz = 0.0
	ball.spin = 0.0
	_note_touch(p)
	_note_play(p, "control")
	if p.is_gk and p.hand_since < 0.0 and in_penalty_box(p.pos, p.team):
		_arm_keeper_feet_guard(p)
	ball.planned_goal = false
	p.has_ball = true
	p.action_t = maxf(p.action_t, 0.14)
	if brain != null:
		brain.on_ball.hold_after_receive(p)
	p.stats["touches"] += 1
	if verbose:
		_vlog("CLAIM %s at (%.1f,%.1f)" % [p.name, p.pos.x, p.pos.y])
	if possession_team != p.team:
		possession_team = p.team
		possession_loose = false
	if offside_phase_team >= 0 and p.team != offside_phase_team:
		var phase_team: int = offside_phase_team
		_clear_offside()
		MatchPhaseOffside.audit(self, "claim", {"claimant": p.id, "phase_team": phase_team})
	if p.mark_id >= 0:
		p.mark_id = -1


func keeper_hand_offence(gk: Variant) -> String:
	if not in_penalty_box(ball.pos, gk.team):
		return "outside_box"
	var last_team: int = int(ball.last_play_team)
	var last_kind: String = str(ball.last_play_kind)
	var last_id: int = int(ball.last_play_id)
	if last_team == gk.team and last_id != gk.id:
		if last_kind == "kick":
			return "back_pass"
		if last_kind == "throw_in":
			return "throw_in"
	if last_team == gk.team and last_id == gk.id and last_kind in ["kick", "parry"]:
		return "rehandle"
	return ""


func _attempt_tackle(d: MatchPlayer, carrier: MatchPlayer) -> void:
	if _keeper_held(carrier):
		MatchKeeperChecks.audit("hold", {"holding": true, "stripped": false})
		return
	if clock < float(recovery_until.get(d.id, -1.0)) - MatchContact.LOCKOUT_EPS:
		recovery_breaches += 1
	var protected := _keeper_feet_protected(carrier)
	if protected:
		MatchKeeperChecks.audit("contest", {"protected": true, "stripped": false,
			"touch_transferred": false})
	d.state = "tackle"
	d.action_t = 0.25
	var dist = d.pos.distance_to(carrier.pos)
	var def: float = d.attr["def"] / 100.0
	var dri: float = carrier.attr["dri"] / 100.0
	var rel: Vector2 = carrier.pos - d.pos
	var align: float = clampf(d.facing.dot(rel.normalized()) if rel.length() > 0.01 else 0.0, -1.0, 1.0)
	var speed_adv: float = clampf((carrier.vel.length() - d.vel.length()) / 8.0, -1.0, 1.0)
	var chance: float = MatchStatsSheet.tackle_chance(def, dri, dist, align, speed_adv,
		d.team == home_team, neutral_venue, MatchContact.tackle_bonus(style_of(d.team)))
	var roll: float = rng.randf()
	var outcome := MatchStatsSheet.tackle_outcome(chance, roll, protected)
	if outcome == "protected":
		d.cooldown = 0.52
		return
	if outcome == "won":
		MatchStatsSheet.record_tackle(outcome, stats[d.team], d.stats, carrier.stats)
		carrier.has_ball = false
		carrier.cooldown = MatchContact.CARRIER_RECOVERY_LOCKOUT
		recovery_until[carrier.id] = clock + MatchContact.CARRIER_RECOVERY_LOCKOUT
		ball.owner_id = -1
		ball.shot_team = -1
		ball.assist_id = -1
		var release := MatchContact.tackle_release(chance, roll, def)
		var in_box: bool = in_penalty_box(d.pos, d.team)
		var knock_dir := Vector2.ZERO
		d.cooldown = MatchContact.tackler_lockout(release)
		if release == "clean":
			_claim_ball(d)
			d.cooldown = MatchContact.CLEAN_TACKLE_LOCKOUT
			d.action_t = MatchContact.CLEAN_ACTION_TIME
		else:
			knock_dir = MatchContact.knock_direction(d.pos, carrier.pos,
				attacking_dir(d.team), own_goal_pos(d.team), in_box,
				rng.randf_range(-MatchContact.KNOCK_SPREAD, MatchContact.KNOCK_SPREAD))
			ball.pos = d.pos + knock_dir * MatchContact.KNOCK_START_OFFSET
			ball.vel = knock_dir * rng.randf_range(MatchContact.KNOCK_SPEED_MIN,
				MatchContact.KNOCK_SPEED_MAX)
			ball.z = 0.0
			ball.vz = 0.0
			_note_touch(d)
			possession_team = d.team
			possession_loose = true
		_add_involvement(d, "tackle", "Tackle won", d.pos)
		_flash(0.25)
		_audit_tackle(d, carrier, release, knock_dir, in_box)
	else:
		d.cooldown = MatchContact.MISSED_TACKLE_LOCKOUT
		var foul_p := MatchStatsSheet.foul_chance(def,
			d.pos.distance_to(own_goal_pos(carrier.team)),
			in_penalty_box(carrier.pos, d.team),
			MatchContact.foul_multiplier(style_of(d.team)))
		if MatchStatsSheet.foul_called(rng.randf(), foul_p):
			_award_foul(d, carrier)


func _award_keeper_hand_offence(gk: Variant, offence: String) -> void:
	var attack: int = 1 - gk.team
	ball.shot_team = -1
	possession_team = attack
	var spot: Vector2 = ball.pos
	_flash(0.4)
	_emit("handball", _narrate("handball", {"player": gk.name, "penalty": false}), attack, gk)
	if offence == "outside_box":
		_start_restart("free_kick", attack, spot)
	else:
		_start_restart("free_kick", attack, spot, true)
	MatchKeeperChecks.audit("claim", {
		"hands_used": true, "in_box": offence != "outside_box",
		"saved": false, "restart": "free_kick", "indirect": offence != "outside_box",
		"last_team": ball.last_play_team, "keeper_team": gk.team,
		"last_kind": ball.last_play_kind, "last_id": ball.last_play_id,
		"keeper_id": gk.id, "offence": offence})


func _audit_keeper_release(short: bool, possession: float, pressure: float,
		roll: bool, mate_near: bool) -> void:
	MatchKeeperChecks.audit("release", {"short": short, "possession": possession,
		"pressure": pressure, "roll": roll, "mate_near": mate_near})


func _gk_claim(gk, d: float) -> void:
	var offence := keeper_hand_offence(gk)
	if offence != "":
		_award_keeper_hand_offence(gk, offence)
		return
	var speed = ball.vel.length()
	var handle = AttrKeeper.handling(gk)
	var catch_chance = clampf(0.55 + handle * 0.5 - speed * 0.018, 0.25, 0.98)
	var was_shot: bool = ball.shot_team == 1 - gk.team and clock - ball.shot_time < 4.0 and not ball.shot_saved
	var phase: Dictionary = offside_keep_snapshot()
	var in_box: bool = in_penalty_box(gk.pos, gk.team)
	var prev_team: int = int(ball.last_play_team)
	var prev_kind: String = str(ball.last_play_kind)
	var prev_id: int = int(ball.last_play_id)
	gk.cooldown = 0.4
	if rng.randf() < catch_chance:
		ball.owner_id = gk.id
		ball.pos = gk.pos + Vector2(attacking_dir(gk.team), 0.0) * 0.35
		ball.pos.x = clampf(ball.pos.x, 0.45, L - 0.45)
		ball.pos.y = clampf(ball.pos.y, 0.45, W - 0.45)
		gk.facing = Vector2(attacking_dir(gk.team), 0.0)
		ball.vel = Vector2.ZERO
		ball.z = 0.0
		ball.vz = 0.0
		ball.shot_team = -1
		ball.assist_id = -1
		gk.has_ball = true
		_note_touch(gk)
		_note_play(gk, "hand")
		gk.hand_since = clock
		ball.planned_goal = false
		if was_shot:
			ball.shot_saved = true
			gk.stats["saves"] += 1
			stats[gk.team]["saves"] += 1
			_emit("save", _narrate("save", {"player": gk.name, "credit": _shot_credit(gk), "how": "hold", "xg": ball.shot_xg}), gk.team, gk)
			_flash(0.8)
		gk.action_t = 0.8
		gk.state = "gk_hold"
	else:
		var away = parry_away(attacking_dir(gk.team), ball.pos.y, W)
		away = away.rotated(rng.randf_range(-0.35, 0.35))
		var out_speed: float = AttrKeeper.rebound_speed(gk, speed, rng.randf())
		ball.pos = gk.pos + away * 0.3
		ball.pos.x = clampf(ball.pos.x, 0.45, L - 0.45)
		ball.pos.y = clampf(ball.pos.y, 0.45, W - 0.45)
		ball.vel = away.rotated(rng.randf_range(-0.5, 0.5)) * out_speed
		ball.vz = AttrKeeper.REBOUND_VZ
		ball.z = AttrKeeper.REBOUND_Z
		ball.owner_id = -1
		ball.shot_team = -1
		ball.shot_save_p = -1.0
		ball.shot_branch = ""
		gk.hand_since = -1.0
		_note_play(gk, "parry")
		if was_shot:
			ball.shot_saved = true
			gk.stats["saves"] += 1
			stats[gk.team]["saves"] += 1
			_emit("save", _narrate("save", {"player": gk.name, "credit": _shot_credit(gk), "how": "parry", "xg": ball.shot_xg}), gk.team, gk)
			_flash(0.8)
		if MatchContactConstraints.enabled:
			MatchContactConstraints.audit("save", {
				"reachable": true, "saved": true, "mutated": true,
				"stretch": AttrKeeper.stretch(gk),
				"origin_distance": 0.0, "origin_gap": 0.0,
				"incoming_speed": speed, "outgoing_speed": ball.vel.length(),
			})
	MatchKeeperChecks.audit("claim", {
		"hands_used": true, "in_box": in_box, "saved": was_shot,
		"restart": "", "indirect": false,
		"last_team": prev_team, "keeper_team": gk.team,
		"last_kind": prev_kind, "last_id": prev_id,
		"keeper_id": gk.id})
	if not phase.is_empty():
		MatchPhaseOffside.audit(self, "keep", phase)
