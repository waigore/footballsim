extends "res://scripts/sim/match_engine/match_engine_offside.gd"


func _best_outlet(p):
	var best = null
	var bs = -1e9
	for q in teammates_of(p):
		if q.is_gk:
			continue
		var d: float = p.pos.distance_to(q.pos)
		var adv: float = attacking_x(p.team, q.pos) - attacking_x(p.team, p.pos)
		var s = -absf(d - 14.0) * 0.2 + adv * 0.08 + rng.randf_range(0.0, 2.0)
		if s > bs:
			bs = s
			best = q
	return best


func _stats_shot(p, xg: float, kind: String) -> void:
	p.stats["shots"] += 1
	stats[p.team]["shots"] += 1

func _header(p) -> void:
	if p.offside_flag:
		_offside(p)
		return
	var goal: Vector2 = target_goal_pos(p.team)
	var to_goal: Vector2 = goal - p.pos
	var attacking = false
	if ball.last_touch_team == p.team or ball.last_touch_team == -1:
		attacking = true
	p.jump_t = 0.45
	p.cooldown = 0.7
	_note_touch(p)
	_note_play(p, "header")
	ball.shot_team = -1
	ball.assist_id = -1
	ball.planned_goal = false
	_mark_offside_at_kick(p)


	if (p.team == possession_team or attacking) and to_goal.length() < 18.0 \
			and absf(to_goal.x) > absf(to_goal.y) * 0.3:
		var hxg: float = 0.18 * float(xg_form[p.team])
		var gkk = _gk_of(1 - p.team)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var ty: float = goal.y + side * minf(GOAL_W * 0.5 - 0.15, rng.randf_range(1.9, 3.2))
		var wing: float = goal.y + side * (GOAL_W * 0.5 + rng.randf_range(0.30, 1.20))
		var speed: float = rng.randf_range(14.0, 18.0)
		var priced_save := clampf(line_save_chance(gkk, 1 - p.team, ty, speed), 0.0, 1.0)
		var split := MatchPricingSheet.shot_split(hxg, priced_save)
		var roll: float = rng.randf()
		ball.shot_branch = "planned" if roll < float(split[0]) else ("save" if roll < float(split[0]) + float(split[1]) else "miss")
		if roll < float(split[0]):
			ball.vel = (Vector2(goal.x, ty) - p.pos).normalized() * speed
			ball.planned_goal = true
			p.stats["on_target"] += 1
			stats[p.team]["on_target"] += 1
		elif roll < float(split[0]) + float(split[1]):
			ball.vel = (Vector2(goal.x, ty) - p.pos).normalized() * speed * 0.94
			p.stats["on_target"] += 1
			stats[p.team]["on_target"] += 1
		else:
			ball.vel = (Vector2(goal.x, wing) - p.pos).normalized() * speed * 0.94
		ball.vz = 0.4
		ball.z = maxf(ball.z, 1.1)
		ball.shot_time = clock
		ball.shot_saved = false
		ball.shot_save_p = priced_save
		_emit("header", _narrate("header", {"player": p.name, "dist": to_goal.length(), "xg": hxg, "pressure": pressure_on(p)}), p.team, p)
		_stats_shot(p, hxg, "header")
		stats[p.team]["xg"] += hxg
	elif p.team == possession_team or attacking:
		var mate = _best_outlet(p)
		var tp: Vector2 = mate.pos if mate != null else p.pos + Vector2(attacking_dir(p.team) * 8.0, 0.0)
		ball.vel = (tp - ball.pos).normalized() * 9.0
		ball.vz = 1.0
	else:
		var away = Vector2(attacking_dir(p.team) * 24.0, rng.randf_range(-14.0, 14.0))
		ball.vel = away.normalized() * rng.randf_range(10.0, 16.0)
		ball.vz = 5.5
		ball.z = maxf(ball.z, 1.8)
		_emit("clearance", _narrate("clearance", {"player": p.name, "headed": true}), p.team, p)
		ball_kicked.emit(0.5)


func _attempt_tackle(d, carrier) -> void:
	if _keeper_held(carrier):
		MatchKeeperChecks.audit("hold", {"holding": true, "stripped": false})
		return
	var protected := _keeper_feet_protected(carrier)
	if protected:
		MatchKeeperChecks.audit("contest", {"protected": true, "stripped": false,
			"touch_transferred": false})
	d.cooldown = 0.52
	d.state = "tackle"
	d.action_t = 0.25
	var dist = d.pos.distance_to(carrier.pos)
	var def: float = d.attr["def"] / 100.0
	var dri: float = carrier.attr["dri"] / 100.0
	var rel: Vector2 = carrier.pos - d.pos
	var align: float = clampf(d.facing.dot(rel.normalized()) if rel.length() > 0.01 else 0.0, -1.0, 1.0)
	var speed_adv: float = clampf((carrier.vel.length() - d.vel.length()) / 8.0, -1.0, 1.0)
	var chance: float = 0.10 + def * 0.50 - dri * 0.30 + (1.0 - dist / 1.9) * 0.22 + align * 0.10 - maxf(0.0, speed_adv) * 0.14
	if not neutral_venue:
		chance += 0.020 if d.team == home_team else -0.015


	chance += MatchContact.tackle_bonus(style_of(d.team))
	chance = clampf(chance, 0.04, 0.60)
	if rng.randf() < chance:
		if protected:
			return
		d.stats["tackles"] += 1
		stats[d.team]["tackles"] += 1
		carrier.stats["dispossessions"] = int(carrier.stats.get("dispossessions", 0)) + 1
		carrier.has_ball = false
		carrier.cooldown = 0.45
		ball.owner_id = -1
		_note_touch(d)
		ball.shot_team = -1
		ball.assist_id = -1
		ball.pos = carrier.pos + (d.pos - carrier.pos).normalized() * 0.35
		var away_dir := Vector2(attacking_dir(d.team), rng.randf_range(-0.75, 0.75)).normalized()
		ball.vel = away_dir * rng.randf_range(2.0, 4.5)
		ball.z = 0.0
		ball.vz = 0.0
		possession_team = d.team
		possession_loose = true
		_add_involvement(d, "tackle", "Tackle won", d.pos)
		_flash(0.25)
	else:
		var foul_p: float = 0.0055 + (1.0 - def) * 0.007
		if d.pos.distance_to(own_goal_pos(carrier.team)) < 30.0:
			foul_p += 0.02
		if in_penalty_box(carrier.pos, d.team):
			foul_p *= 0.40


		foul_p *= MatchContact.foul_multiplier(style_of(d.team))
		if rng.randf() < foul_p:
			_award_foul(d, carrier)

func _award_foul(fouler, victim) -> void:
	var box = in_penalty_box(victim.pos, fouler.team)
	stats[fouler.team]["fouls"] += 1
	fouler.stats["fouls"] += 1

	var already: bool = fouler.yellow > 0
	var ax: float = attacking_x(victim.team, victim.pos)
	var advanced: bool = ax > L * FoulConstraints.DOGSO_PROGRESS
	var cover_outfield := 0
	var keeper_goal_side := false
	for q in players:
		if q == fouler or q.team != fouler.team or q.sent_off:
			continue
		if attacking_x(victim.team, q.pos) <= ax:
			continue
		if q.is_gk:
			keeper_goal_side = true
		else:
			cover_outfield += 1
	var cover: int = cover_outfield + (1 if keeper_goal_side else 0)
	var dogso: bool = advanced and cover <= 1

	var roll: float = rng.randf()
	var card := ""
	if dogso and not box:
		card = "red"
	elif dogso:
		card = "yellow"
	elif roll < FoulConstraints.YELLOW_P:
		card = "yellow"
	if card == "yellow":
		fouler.yellow += 1
		stats[fouler.team]["yellow"] += 1
		if fouler.yellow >= 2:
			card = "red_second"
	elif card == "red":
		stats[fouler.team]["red"] += 1
	if card != "":
		_send_off_or_book(fouler, card, "penalty" if box else "free_kick")
	var spot = victim.pos
	if box:
		spot = penalty_spot_pos(victim.team)
		_emit("foul", _narrate("foul", {"fouler": fouler.name, "victim": victim.name, "penalty": true}), victim.team, victim)
		_start_restart("penalty", victim.team, spot, false, {}, card != "")
	else:
		_emit("foul", _narrate("foul", {"fouler": fouler.name, "victim": victim.name, "penalty": false}), victim.team, victim)
		_start_restart("free_kick", victim.team, spot, false, {}, card != "")
	var at: Vector2 = restart.get("pos", Vector2.ZERO)
	_audit_foul(fouler, {"advanced": advanced, "cover": cover,
		"cover_outfield": cover_outfield, "keeper_goal_side": keeper_goal_side,
		"dogso": dogso, "in_box": box, "restart": str(restart.get("type", "")),
		"pos_x": at.x, "pos_y": at.y, "card": card, "already_booked": already,
		"sent_off": bool(fouler.sent_off)})
	_flash(0.4)

	if rng.randf() < 0.05:
		_injure(victim, "foul")


func _award_handball(q) -> void:
	var box: bool = in_penalty_box(q.pos, q.team)
	var keeper: bool = bool(q.is_gk)
	var already: bool = q.yellow > 0
	if keeper and box:
		_audit_handball(q, {"keeper": true, "in_box": true, "awarded": false,
			"restart": "", "pos_x": q.pos.x, "pos_y": q.pos.y, "card": "",
			"already_booked": already, "sent_off": false})
		return
	var attack: int = 1 - q.team
	stats[q.team]["handballs"] += 1
	q.stats["handballs"] = int(q.stats.get("handballs", 0)) + 1
	ball.shot_team = -1
	_note_touch(q)
	possession_team = attack
	_flash(0.4)
	var card := ""
	if box:
		card = _book_handball(q)
	_emit("handball", _narrate("handball", {"player": q.name, "penalty": box}), attack, q)
	_add_involvement(q, "handball", "Handball", q.pos)
	if box:
		var spot := penalty_spot_pos(attack)
		_start_restart("penalty", attack, spot)
	else:
		_start_restart("free_kick", attack, q.pos)
	var at: Vector2 = restart.get("pos", Vector2.ZERO)
	_audit_handball(q, {"keeper": keeper, "in_box": box, "awarded": true,
		"restart": str(restart.get("type", "")), "pos_x": at.x, "pos_y": at.y,
		"card": card, "already_booked": already, "sent_off": bool(q.sent_off)})


func _book_handball(q: MatchPlayer) -> String:
	q.yellow += 1
	stats[q.team]["yellow"] += 1
	var card := "yellow"
	if q.yellow >= 2:
		card = "red_second"
	_send_off_or_book(q, card, "penalty")
	return card


func _audit_handball(q: MatchPlayer, record: Dictionary) -> void:
	if not HandballConstraints.enabled:
		return
	record["defending_dir"] = attacking_dir(q.team)
	HandballConstraints.audit("handball", record)


func _audit_foul(fouler: MatchPlayer, record: Dictionary) -> void:
	if not FoulConstraints.enabled:
		return
	record["defending_dir"] = attacking_dir(fouler.team)
	FoulConstraints.audit("foul", record)


func _send_off_or_book(p, card: String, restart: String = "") -> void:
	var line: String = _narrate("card", {"player": p.name, "card": card})
	if card == "yellow":
		_emit("card", line, p.team, p)
	elif card == "red_second":
		p.red = true
		p.sent_off = true
		_touch_squad()
		_emit("card", line, p.team, p)
		stats[p.team]["red"] += 1
		_remove_body(p)
	else:
		p.red = true
		p.sent_off = true
		_touch_squad()
		_emit("card", line, p.team, p)
		_remove_body(p)
	_credit_stoppage("card", restart)

	manager.on_event("card", {"team": p.team, "red": card != "yellow"})
	if card != "yellow":
		check_floor()

func _remove_body(p) -> void:
	p.vel = Vector2.ZERO
	p.has_ball = false
	if ball.owner_id == p.id:
		ball.owner_id = -1
	p.mark_id = -1
	_add_involvement(p, "card", "Sent off", p.pos)

func on_pitch_counts() -> Array:
	return [team_players(0).size(), team_players(1).size()]


func floor_breached() -> bool:
	var counts := on_pitch_counts()
	return MatchFloor.any_short(int(counts[0]), int(counts[1]))


func check_floor() -> bool:
	if abandoned or finished:
		return false
	var counts := on_pitch_counts()
	if not MatchFloor.any_short(int(counts[0]), int(counts[1])):
		return false
	abandoned = true
	abandon_count = counts.duplicate()
	abandon_side = MatchFloor.offender(counts)
	abandon_reason = MatchFloor.reason(counts)
	var live := [int(score[0]), int(score[1])]
	abandon_live = live.duplicate()
	if abandon_reason == MatchFloor.REASON_SIDE:
		var awarded := MatchFloor.award(live, abandon_side)
		score = [int(awarded[0]), int(awarded[1])]
	else:
		score = MatchFloor.void_score()
	teams[0]["score"] = score[0]
	teams[1]["score"] = score[1]
	_emit("abandoned", _narrate("abandoned",
		{"a_short": str(teams[0]["data"]["short"]), "b_short": str(teams[1]["data"]["short"]),
		"a_score": score[0], "b_score": score[1], "reason": abandon_reason}, 0), -1, null)
	_abandon_award()
	return true


func _abandon_award() -> void:
	pass
