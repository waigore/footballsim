class_name MatchDuelSheet
extends RefCounted


static func aerial_winner(players: Array, ball: MatchBall, clip_guard: int) -> MatchPlayer:
	if ball.z <= 0.9 or ball.z >= 3.1 or ball.owner_id >= 0:
		return null
	var winner: MatchPlayer = null
	var wscore := -1.0
	for p in players:
		if p.sent_off or p.cooldown > 0.0:
			continue
		if clip_guard >= 0 and p.team != clip_guard:
			continue
		if p.pos.distance_to(ball.pos) < 1.35:
			var a: float = Attrs.aerial(p)
			if a > wscore:
				wscore = a
				winner = p
	return winner


static func header_kind(p: MatchPlayer, ball: MatchBall, possession_team: int,
		goal: Vector2) -> String:
	var to_goal: Vector2 = goal - p.pos
	var attacking: bool = ball.last_touch_team == p.team or ball.last_touch_team == -1
	if (p.team == possession_team or attacking) and to_goal.length() < 18.0 \
			and absf(to_goal.x) > absf(to_goal.y) * 0.3:
		return "shot"
	if p.team == possession_team or attacking:
		return "outlet"
	return "clearance"


static func resolve_header(p: MatchPlayer, ball: MatchBall, possession_team: int,
		goal: Vector2, attack_dir: int, xg_form_team: float, priced_save: float,
		outlet_pos: Vector2, goal_w: float, clock: float,
		rng: RandomNumberGenerator, kind_override: String = "") -> Dictionary:
	var kind: String = kind_override if kind_override != "" else header_kind(p, ball, possession_team, goal)
	p.jump_t = 0.45
	p.cooldown = 0.7
	ball.last_touch_id = p.id
	ball.last_touch_team = p.team
	ball.shot_team = -1
	ball.assist_id = -1
	ball.planned_goal = false
	if kind == "shot":
		var hxg: float = 0.18 * xg_form_team
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var ty: float = goal.y + side * minf(goal_w * 0.5 - 0.15, rng.randf_range(1.9, 3.2))
		var wing: float = goal.y + side * (goal_w * 0.5 + rng.randf_range(0.30, 1.20))
		var speed: float = rng.randf_range(14.0, 18.0)
		var save_p: float = clampf(priced_save, 0.0, 1.0)
		var split := MatchPricingSheet.shot_split(hxg, save_p)
		var roll: float = rng.randf()
		var on_target := false
		ball.shot_branch = "planned" if roll < float(split[0]) else (
			"save" if roll < float(split[0]) + float(split[1]) else "miss")
		if roll < float(split[0]):
			ball.vel = (Vector2(goal.x, ty) - p.pos).normalized() * speed
			ball.planned_goal = true
			on_target = true
		elif roll < float(split[0]) + float(split[1]):
			ball.vel = (Vector2(goal.x, ty) - p.pos).normalized() * speed * 0.94
			on_target = true
		else:
			ball.vel = (Vector2(goal.x, wing) - p.pos).normalized() * speed * 0.94
		ball.vz = 0.4
		ball.z = maxf(ball.z, 1.1)
		ball.shot_time = clock
		ball.shot_saved = false
		ball.shot_save_p = save_p
		return {"kind": "shot", "xg": hxg, "on_target": on_target}
	if kind == "outlet":
		ball.vel = (outlet_pos - ball.pos).normalized() * 9.0
		ball.vz = 1.0
		return {"kind": "outlet", "xg": 0.0, "on_target": false}
	var away := Vector2(float(attack_dir) * 24.0, rng.randf_range(-14.0, 14.0))
	ball.vel = away.normalized() * rng.randf_range(10.0, 16.0)
	ball.vz = 5.5
	ball.z = maxf(ball.z, 1.8)
	return {"kind": "clearance", "xg": 0.0, "on_target": false}


static func resolve_tackle_win(d: MatchPlayer, carrier: MatchPlayer, ball: MatchBall,
		chance: float, roll: float, def: float, attack_dir: int, own_goal: Vector2,
		in_box: bool, rng: RandomNumberGenerator) -> Dictionary:
	carrier.has_ball = false
	carrier.cooldown = MatchContact.CARRIER_RECOVERY_LOCKOUT
	ball.owner_id = -1
	ball.shot_team = -1
	ball.assist_id = -1
	var release: String = MatchContact.tackle_release(chance, roll, def)
	var knock_dir := Vector2.ZERO
	d.cooldown = MatchContact.tackler_lockout(release)
	if release == "clean":
		d.cooldown = MatchContact.CLEAN_TACKLE_LOCKOUT
		d.action_t = MatchContact.CLEAN_ACTION_TIME
	else:
		knock_dir = MatchContact.knock_direction(d.pos, carrier.pos, attack_dir, own_goal, in_box,
			rng.randf_range(-MatchContact.KNOCK_SPREAD, MatchContact.KNOCK_SPREAD))
		ball.pos = d.pos + knock_dir * MatchContact.KNOCK_START_OFFSET
		ball.vel = knock_dir * rng.randf_range(
			MatchContact.KNOCK_SPEED_MIN, MatchContact.KNOCK_SPEED_MAX)
		ball.z = 0.0
		ball.vz = 0.0
		ball.last_touch_id = d.id
		ball.last_touch_team = d.team
	return {"release": release, "knock_dir": knock_dir}


static func foul_card(fouler: MatchPlayer, victim: MatchPlayer, players: Array,
		in_box: bool, field_l: float, attack_x_fn: Callable, roll: float) -> Dictionary:
	var ax: float = float(attack_x_fn.call(victim.team, victim.pos))
	var advanced: bool = ax > field_l * FoulConstraints.DOGSO_PROGRESS
	var cover_outfield := 0
	var keeper_goal_side := false
	for q in players:
		if q == fouler or q.team != fouler.team or q.sent_off:
			continue
		if float(attack_x_fn.call(victim.team, q.pos)) <= ax:
			continue
		if q.is_gk:
			keeper_goal_side = true
		else:
			cover_outfield += 1
	var cover: int = cover_outfield + (1 if keeper_goal_side else 0)
	var dogso: bool = advanced and cover <= 1
	var card := ""
	if dogso and not in_box:
		card = "red"
	elif dogso:
		card = "yellow"
	elif roll < FoulConstraints.YELLOW_P:
		card = "yellow"
	var add_yellow := false
	var add_red := false
	if card == "yellow":
		fouler.yellow += 1
		add_yellow = true
		if fouler.yellow >= 2:
			card = "red_second"
	elif card == "red":
		add_red = true
	return {
		"card": card,
		"add_yellow": add_yellow,
		"add_red": add_red,
		"restart": "penalty" if in_box else "free_kick",
		"restart_team": victim.team,
		"advanced": advanced,
		"cover": cover,
		"cover_outfield": cover_outfield,
		"keeper_goal_side": keeper_goal_side,
		"dogso": dogso,
	}


static func apply_card(p: MatchPlayer, ball: MatchBall, card: String,
		team_stats: Dictionary) -> bool:
	if card == "yellow":
		return false
	p.red = true
	p.sent_off = true
	if card == "red_second":
		team_stats["red"] = int(team_stats.get("red", 0)) + 1
	p.vel = Vector2.ZERO
	p.has_ball = false
	if ball.owner_id == p.id:
		ball.owner_id = -1
	p.mark_id = -1
	return true


static func resolve_shot_block(players: Array, ball: MatchBall, clock: float,
		attack_dir_fn: Callable, handball_p: float, rng: RandomNumberGenerator) -> Dictionary:
	if ball.shot_team < 0 or ball.shot_branch == "save" or ball.z >= 1.9 \
			or clock - ball.shot_time >= 0.9:
		return {"outcome": "none"}
	for q in players:
		if q.team == ball.shot_team or q.sent_off or q.is_gk or q.cooldown > 0.0:
			continue
		var stretch: float = Attrs.outfield_stretch(q)
		var body_before: Vector2 = q.pos
		if body_before.distance_to(ball.pos) >= stretch:
			continue
		if rng.randf() < handball_p:
			return {"outcome": "handball", "player": q}
		var contact: Vector2 = MatchContact.reachable_point(body_before, ball.pos, stretch)
		var inward := Vector2(float(attack_dir_fn.call(q.team)), 0.0)
		var speed: float = ball.vel.length() * rng.randf_range(0.25, 0.5)
		var incoming: Vector2 = ball.vel
		q.pos = contact
		q.target = contact
		q.vel = Vector2.ZERO
		ball.pos = contact
		ball.vel = MatchContact.deflect(incoming, contact - body_before, inward, speed)
		ball.vz = rng.randf_range(0.5, 2.0)
		ball.z = maxf(ball.z, 0.3)
		ball.shot_team = -1
		ball.planned_goal = false
		ball.last_touch_id = q.id
		ball.last_touch_team = q.team
		q.cooldown = 0.5
		return {
			"outcome": "block",
			"player": q,
			"origin_distance": contact.distance_to(body_before),
			"stretch": stretch,
		}
	return {"outcome": "none"}


static func scatter_loose_crowd(players: Array, ball: MatchBall, def_team: int,
		in_six_yard: bool, def_attack_dir: int, field_l: float,
		rng: RandomNumberGenerator) -> Dictionary:
	if ball.owner_id >= 0 or ball.loose_t <= 1.2:
		return {"scattered": false, "crowd": 0}
	var crowd := 0
	for p in players:
		if not p.sent_off and p.pos.distance_to(ball.pos) < 2.6:
			crowd += 1
	if crowd < 3:
		return {"scattered": false, "crowd": crowd}
	ball.loose_t = 0.0
	var dir_out := Vector2.from_angle(rng.randf_range(0.0, TAU))
	if def_team >= 0 and in_six_yard:
		dir_out = Vector2(float(def_attack_dir), rng.randf_range(-0.8, 0.8)).normalized()
	elif ball.pos.x < 12.0:
		dir_out = Vector2(1.0, rng.randf_range(-0.8, 0.8)).normalized()
	elif ball.pos.x > field_l - 12.0:
		dir_out = Vector2(-1.0, rng.randf_range(-0.8, 0.8)).normalized()
	ball.vel = dir_out * rng.randf_range(5.0, 9.0)
	ball.vz = rng.randf_range(0.5, 2.5)
	ball.z = 0.3
	for p in players:
		if not p.sent_off and p.pos.distance_to(ball.pos) < 2.0:
			p.cooldown = maxf(p.cooldown, 0.3)
	return {"scattered": true, "crowd": crowd}
