class_name MatchContactSheet
extends RefCounted


const DT := 1.0 / 60.0

static func keeper_contact(gk: MatchPlayer, attack_dir: int, cross_y: float) -> Dictionary:
	var stretch: float = AttrKeeper.stretch(gk)
	var line := Vector2(MatchPitchSheet.own_goal_pos(attack_dir).x, cross_y)
	var crossing := Vector2(MatchPitchSheet.pitch_x(attack_dir, MatchContact.PLAY_ON_INSET),
		cross_y)
	var body: Vector2 = gk.pos
	var distance: float = body.distance_to(crossing)
	return {
		"body": body, "line": line, "crossing": crossing, "stretch": stretch,
		"distance": distance, "reachable": distance <= stretch,
		"contact": MatchContact.reachable_point(body, crossing, stretch),
	}

static func place_save(gk: MatchPlayer, ball: MatchBall, contact: Dictionary,
		incoming: Vector2, attack_dir: int, rng: RandomNumberGenerator) -> float:
	var point: Vector2 = contact["contact"]
	var body: Vector2 = contact["body"]
	gk.pos = point
	gk.target = point
	gk.vel = Vector2.ZERO
	gk.cooldown = 0.5
	var inward := Vector2(float(attack_dir), 0.0)
	var out_speed: float = AttrKeeper.rebound_speed(gk, incoming.length(), rng.randf())
	ball.pos = point
	ball.vel = MatchContact.deflect(incoming, point - body, inward, out_speed)
	ball.z = AttrKeeper.REBOUND_Z
	ball.vz = AttrKeeper.REBOUND_VZ
	return out_speed

static func audit_save(contact: Dictionary, saved: bool, incoming_speed: float = 0.0,
		outgoing_speed: float = 0.0) -> void:
	if not MatchContactConstraints.enabled:
		return
	var body: Vector2 = contact["body"]
	var point: Vector2 = contact["contact"] if saved else body
	var line: Vector2 = contact["line"]
	var record := {
		"reachable": bool(contact["reachable"]), "saved": saved, "mutated": saved,
		"stretch": float(contact["stretch"]),
		"origin_distance": point.distance_to(body) if saved else 0.0,
		"origin_gap": point.distance_to(line) if saved else 0.0,
	}
	if saved:
		record["incoming_speed"] = incoming_speed
		record["outgoing_speed"] = outgoing_speed
	MatchContactConstraints.audit("save", record)

static func resolve_shot_block(players: Array, ball: MatchBall, clock: float,
		attack_dir_fn: Callable, handball_p: float,
		rng: RandomNumberGenerator) -> Dictionary:
	var res := MatchDuelSheet.resolve_shot_block(players, ball, clock, attack_dir_fn,
		handball_p, rng)
	if str(res.get("outcome", "")) == "block" and MatchContactConstraints.enabled:
		MatchContactConstraints.audit("block", {
			"reachable": true, "blocked": true, "mutated": true,
			"stretch": float(res["stretch"]),
			"origin_distance": float(res["origin_distance"]), "origin_gap": 0.0,
		})
	return res

static func period_parry(gk: MatchPlayer, ball: MatchBall, attack_dir: int,
		keeper_line: float, save_p: float, rng: RandomNumberGenerator) -> Dictionary:
	var cross_y: float = MatchStats.goal_plane_point(ball.pos, ball.vel, ball.z, ball.vz,
		keeper_line).x
	var contact := keeper_contact(gk, attack_dir, cross_y)
	if save_p <= 0.0 or not bool(contact["reachable"]) or rng.randf() >= save_p:
		audit_save(contact, false)
		return {"saved": false}
	var incoming_speed: float = ball.vel.length()
	place_save(gk, ball, contact, ball.vel, attack_dir, rng)
	ball.shot_team = -1
	ball.shot_saved = true
	ball.shot_save_p = -1.0
	ball.shot_branch = ""
	audit_save(contact, true, incoming_speed, ball.vel.length())
	return {"saved": true}

static func claim_contact(gk: MatchPlayer, ball: MatchBall, attack_dir: int, clock: float,
		field_l: float, field_w: float, rng: RandomNumberGenerator) -> Dictionary:
	var res := MatchKeeperSheet.resolve_claim(gk, ball, attack_dir, clock, field_l, field_w,
		rng)
	if str(res["outcome"]) != "hold" and MatchContactConstraints.enabled:
		MatchContactConstraints.audit("save", {
			"reachable": true, "saved": true, "mutated": true,
			"stretch": AttrKeeper.stretch(gk),
			"origin_distance": 0.0, "origin_gap": 0.0,
			"incoming_speed": float(res["speed"]),
			"outgoing_speed": ball.vel.length(),
		})
	return res

static func flight_step(ball: MatchBall, dt: float) -> void:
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

static func tackle_roll(d: MatchPlayer, carrier: MatchPlayer, is_home: bool,
		neutral_venue: bool, style_bonus: float, protected: bool,
		rng: RandomNumberGenerator) -> Dictionary:
	var dist: float = d.pos.distance_to(carrier.pos)
	var def: float = float(d.attr["def"]) / 100.0
	var dri: float = float(carrier.attr["dri"]) / 100.0
	var rel: Vector2 = carrier.pos - d.pos
	var align: float = clampf(
		d.facing.dot(rel.normalized()) if rel.length() > 0.01 else 0.0, -1.0, 1.0)
	var speed_adv: float = clampf((carrier.vel.length() - d.vel.length()) / 8.0, -1.0, 1.0)
	var chance: float = MatchStatsSheet.tackle_chance(def, dri, dist, align, speed_adv,
		is_home, neutral_venue, style_bonus)
	var roll: float = rng.randf()
	var outcome := MatchStatsSheet.tackle_outcome(chance, roll, protected)
	return {"def": def, "chance": chance, "roll": roll, "outcome": outcome}

static func tackle_foul(def: float, d: MatchPlayer, own_goal: Vector2, in_box: bool,
		style_multiplier: float, rng: RandomNumberGenerator) -> Dictionary:
	var chance: float = MatchStatsSheet.foul_chance(def, d.pos.distance_to(own_goal),
		in_box, style_multiplier)
	var roll: float = rng.randf()
	return {"chance": chance, "roll": roll, "called": MatchStatsSheet.foul_called(roll, chance)}

static func tackle_win(d: MatchPlayer, carrier: MatchPlayer, ball: MatchBall,
		side_stats: Dictionary, chance: float, roll: float, def_skill: float,
		attack_dir: int, own_goal: Vector2, in_box: bool,
		rng: RandomNumberGenerator) -> Dictionary:
	MatchStatsSheet.record_tackle("won", side_stats, d.stats, carrier.stats)
	return MatchDuelSheet.resolve_tackle_win(d, carrier, ball, chance, roll, def_skill,
		attack_dir, own_goal, in_box, rng)

static func duel_touch_update(state: Dictionary, p: Variant, clock: float,
		directed: bool) -> Dictionary:
	if directed:
		return state
	var a: int = int(state.get("a", -1))
	var b: int = int(state.get("b", -1))
	var pair_team: int = int(state.get("team", -1))
	if a >= 0 and int(p.id) != a and (b < 0 or int(p.id) != b) \
			and (b >= 0 or int(p.team) == pair_team):
		duel_reset(state, clock, false, "", "event", {}, directed)
		return MatchContact.duel_touch({}, int(p.id), int(p.team), clock)
	return MatchContact.duel_touch(state, int(p.id), int(p.team), clock)

static func duel_reset(state: Dictionary, clock: float, resolved: bool, backstop: String,
		reason: String, extra: Dictionary, directed: bool) -> Dictionary:
	var b: int = int(state.get("b", -1))
	if b >= 0 and MatchContactConstraints.enabled and not directed:
		var record: Dictionary = {
			"active": true, "resolved": resolved, "backstop": backstop, "reason": reason,
			"elapsed": clock - float(state.get("started", clock)),
			"transfers": int(state.get("transfers", 0)),
		}
		for key in extra.keys():
			record[key] = extra[key]
		MatchContactConstraints.audit("duel", record)
	return {}

static func duel_backstop(pa: MatchPlayer, pb: MatchPlayer, owner: Variant, ball: MatchBall,
		owner_in_pair: bool, def_team: int, own_goal: Vector2, possession_team: int,
		attack_dir: int, own_box: bool, rng: RandomNumberGenerator) -> Dictionary:
	var foul: bool = owner_in_pair and rng.randf() < MatchContact.DUEL_FOUL_SHARE
	if foul:
		var victim: MatchPlayer = pa if ball.owner_id == pa.id else pb
		var challenger: MatchPlayer = pb if victim == pa else pa
		return {"foul": true, "fouler": challenger, "victim": victim, "extra": {}}
	if owner != null:
		owner.has_ball = false
	ball.owner_id = -1
	var mid: Vector2 = (pa.pos + pb.pos) * 0.5
	var dir: Vector2 = MatchContact.duel_clear_direction(ball.pos, mid, attack_dir, own_goal,
		own_box, rng.randf_range(-MatchContact.DUEL_SPREAD, MatchContact.DUEL_SPREAD))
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
	return {
		"foul": false, "fouler": null, "victim": null,
		"extra": {
			"clear_speed": ball.vel.length(), "clear_z": ball.z, "clear_vz": ball.vz,
			"clear_mid_dot": dir.dot((ball.pos - mid).normalized())
				if (ball.pos - mid).length() > 0.0001 else 0.0,
			"own_box": own_box,
			"clear_own_goal_dot": dir.dot((ball.pos - own_goal).normalized())
				if (own_box and (ball.pos - own_goal).length() > 0.0001) else 0.0,
		},
	}

static func loose_eligible(p: MatchPlayer, ball: MatchBall, in_flight: bool, clip_guard: int,
		last_touch_team: int) -> bool:
	if p.sent_off or p.cooldown > 0.0 or in_flight or p.is_gk:
		return false
	if absf(p.pos.x - ball.pos.x) > 2.2:
		return false
	if p.pos.distance_to(ball.pos) > Attrs.control_radius(p) or ball.z >= 2.1:
		return false
	if ball.owner_id >= 0:
		return false
	if clip_guard >= 0 and p.team != clip_guard and last_touch_team == clip_guard:
		return false
	return true

static func touch_breach(p: MatchPlayer, clock: float, recovery_until: Dictionary) -> bool:
	return clock < float(recovery_until.get(p.id, -1.0)) - MatchContact.LOCKOUT_EPS
