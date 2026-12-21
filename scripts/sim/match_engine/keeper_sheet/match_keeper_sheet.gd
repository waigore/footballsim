class_name MatchKeeperSheet
extends RefCounted


const PARRY_WIDE := 0.85


static func parry_away(attack_dir: int, ball_y: float, field_width: float) -> Vector2:
	var wide: float = -1.0 if ball_y < field_width * 0.5 else 1.0
	return Vector2(float(attack_dir), PARRY_WIDE * wide).normalized()


static func control_chance(p: MatchPlayer, speed: float, pressure: float) -> float:
	var q: float = Attrs.first_touch_quality(p)
	return clampf(0.80 + q * 0.26 - speed * 0.006 - pressure * 0.09, 0.42, 0.99)


static func resolve_control(p: MatchPlayer, ball: MatchBall, pressure: float,
		rng: RandomNumberGenerator) -> Dictionary:
	var speed: float = ball.vel.length()
	var chance: float = control_chance(p, speed, pressure)
	if rng.randf() > chance:
		var ang: float = rng.randf_range(-1.2, 1.2)
		ball.vel = p.facing.rotated(ang) * rng.randf_range(2.0, 5.0)
		ball.shot_team = -1
		ball.planned_goal = false
		ball.last_touch_id = p.id
		ball.last_touch_team = p.team
		p.cooldown = 0.25
		return {"controlled": false, "chance": chance, "speed": speed}
	return {"controlled": true, "chance": chance, "speed": speed}


static func catch_chance(gk: MatchPlayer, speed: float) -> float:
	var handle: float = AttrKeeper.handling(gk)
	return clampf(0.55 + handle * 0.5 - speed * 0.018, 0.25, 0.98)


static func resolve_claim(gk: MatchPlayer, ball: MatchBall, attack_dir: int, clock: float,
		field_l: float, field_w: float, rng: RandomNumberGenerator) -> Dictionary:
	var speed: float = ball.vel.length()
	var catch_p: float = catch_chance(gk, speed)
	var was_shot: bool = ball.shot_team == 1 - gk.team and clock - ball.shot_time < 4.0 and not ball.shot_saved
	gk.cooldown = 0.4
	if rng.randf() < catch_p:
		ball.owner_id = gk.id
		ball.pos = gk.pos + Vector2(float(attack_dir), 0.0) * 0.35
		ball.pos.x = clampf(ball.pos.x, 0.45, field_l - 0.45)
		ball.pos.y = clampf(ball.pos.y, 0.45, field_w - 0.45)
		gk.facing = Vector2(float(attack_dir), 0.0)
		ball.vel = Vector2.ZERO
		ball.z = 0.0
		ball.vz = 0.0
		ball.shot_team = -1
		ball.assist_id = -1
		gk.has_ball = true
		ball.last_touch_id = gk.id
		ball.last_touch_team = gk.team
		gk.hand_since = clock
		ball.planned_goal = false
		if was_shot:
			ball.shot_saved = true
			gk.stats["saves"] = int(gk.stats.get("saves", 0)) + 1
		gk.action_t = 0.8
		gk.state = "gk_hold"
		return {"outcome": "hold", "was_shot": was_shot, "speed": speed}
	var away: Vector2 = parry_away(attack_dir, ball.pos.y, field_w)
	away = away.rotated(rng.randf_range(-0.35, 0.35))
	var out_speed: float = AttrKeeper.rebound_speed(gk, speed, rng.randf())
	ball.pos = gk.pos + away * 0.3
	ball.pos.x = clampf(ball.pos.x, 0.45, field_l - 0.45)
	ball.pos.y = clampf(ball.pos.y, 0.45, field_w - 0.45)
	ball.vel = away.rotated(rng.randf_range(-0.5, 0.5)) * out_speed
	ball.vz = AttrKeeper.REBOUND_VZ
	ball.z = AttrKeeper.REBOUND_Z
	ball.owner_id = -1
	ball.shot_team = -1
	ball.shot_save_p = -1.0
	ball.shot_branch = ""
	gk.hand_since = -1.0
	if was_shot:
		ball.shot_saved = true
		gk.stats["saves"] = int(gk.stats.get("saves", 0)) + 1
	return {"outcome": "parry", "was_shot": was_shot, "speed": speed}


static func can_claim_loose(gk: MatchPlayer, ball: MatchBall, in_flight: bool,
		keeper_guard: bool) -> bool:
	if gk == null or gk.sent_off or gk.cooldown > 0.0 or ball.owner_id >= 0:
		return false
	if in_flight or keeper_guard:
		return false
	if absf(gk.pos.x - ball.pos.x) >= 2.4:
		return false
	var reach: float = 1.75 if ball.z < 2.6 else 1.2
	return gk.pos.distance_to(ball.pos) < reach


static func can_smother_carrier(gk: MatchPlayer, carrier: MatchPlayer, ball: MatchBall,
		own_goal_x: float, smother_box: float, smother_radius: float,
		keeper_guard: bool) -> bool:
	if gk == null or gk.sent_off or gk.cooldown > 0.0 or keeper_guard:
		return false
	if absf(ball.pos.x - own_goal_x) > smother_box:
		return false
	return carrier != null and carrier.team != gk.team \
		and gk.pos.distance_to(carrier.pos) < smother_radius


static func goal_line_carrier_scores(ball: MatchBall, carrier: MatchPlayer,
		goal_team: int) -> Dictionary:
	if ball.owner_id < 0 or carrier == null:
		return {"scored": false, "attacker_shot": false}
	return {"scored": true, "attacker_shot": carrier.team != goal_team}


static func keeper_line_hold(save_p: float, reachable: bool, planned_goal: bool,
		roll: float) -> bool:
	return save_p > 0.0 and reachable and roll < save_p and not planned_goal


static func place_line_save(gk: MatchPlayer, ball: MatchBall, contact: Dictionary,
		incoming: Vector2, attack_dir: int, roll: float) -> void:
	var point: Vector2 = contact["contact"]
	var body: Vector2 = contact["body"]
	gk.pos = point
	gk.target = point
	gk.vel = Vector2.ZERO
	var inward := Vector2(float(attack_dir), 0.0)
	var out_speed: float = AttrKeeper.rebound_speed(gk, incoming.length(), roll)
	ball.pos = point
	ball.vel = MatchContact.deflect(incoming, point - body, inward, out_speed)
	ball.z = AttrKeeper.REBOUND_Z
	ball.vz = AttrKeeper.REBOUND_VZ


static func audit_contact_save(contact: Dictionary, saved: bool,
		incoming_speed: float = 0.0, outgoing_speed: float = 0.0) -> void:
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
