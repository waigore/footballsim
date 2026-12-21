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
	if trace_enabled:
		_trace("shot", MatchTrace.shot_fields(p, kind, xg, ball))

func _header(p) -> void:
	if p.offside_flag:
		_offside(p)
		return
	var goal: Vector2 = target_goal_pos(p.team)
	var to_goal: Vector2 = goal - p.pos
	var kind: String = MatchDuelSheet.header_kind(p, ball, possession_team, goal)
	var gkk = _gk_of(1 - p.team)
	var priced_save := 0.0
	if kind == "shot":
		priced_save = line_save_chance(gkk, 1 - p.team, goal.y, 16.0)
	var outlet_pos: Vector2 = p.pos + Vector2(attacking_dir(p.team) * 8.0, 0.0)
	if kind == "outlet":
		var mate = _best_outlet(p)
		if mate != null:
			outlet_pos = mate.pos
	_note_touch(p)
	_note_play(p, "header")
	var res := MatchDuelSheet.resolve_header(p, ball, possession_team, goal,
		attacking_dir(p.team), float(xg_form[p.team]), priced_save, outlet_pos,
		GOAL_W, clock, rng, kind)
	_mark_offside_at_kick(p)
	if str(res["kind"]) == "shot":
		var hxg: float = float(res["xg"])
		if bool(res["on_target"]):
			p.stats["on_target"] += 1
			stats[p.team]["on_target"] += 1
		_emit("header", _narrate("header", {"player": p.name, "dist": to_goal.length(), "xg": hxg, "pressure": pressure_on(p)}), p.team, p)
		_stats_shot(p, hxg, "header")
		stats[p.team]["xg"] += hxg
	elif str(res["kind"]) == "clearance":
		_emit("clearance", _narrate("clearance", {"player": p.name, "headed": true}), p.team, p)
		ball_kicked.emit(0.5)


func _audit_tackle(d: MatchPlayer, carrier: MatchPlayer, release: String,
		knock_dir: Vector2, in_box: bool) -> void:
	if not MatchContactConstraints.enabled:
		return
	var away: Vector2 = d.pos - carrier.pos
	if away.length() <= 0.0001:
		away = Vector2(float(attacking_dir(d.team)), 0.0)
	var away_dir: Vector2 = away.normalized()
	var own_away: Vector2 = d.pos - own_goal_pos(d.team)
	var knock: bool = release == "loose"
	MatchContactConstraints.audit("tackle", {
		"won": true, "stripped": not bool(carrier.has_ball), "release": release,
		"claimed": int(ball.owner_id) == int(d.id),
		"carrier_lockout": float(carrier.cooldown),
		"tackler_lockout": float(d.cooldown),
		"action_time": float(d.action_t),
		"carrier_touched": false,
		"knock_speed": ball.vel.length() if knock else 0.0,
		"knock_z": ball.z if knock else 0.0,
		"knock_vz": ball.vz if knock else 0.0,
		"knock_away_dot": knock_dir.dot(away_dir) if knock else 0.0,
		"knock_start_dot": (ball.pos - carrier.pos).dot(away) if knock else 0.0,
		"knock_start_offset": ball.pos.distance_to(d.pos) if knock else 0.0,
		"in_own_box": in_box,
		"own_goal_dot": knock_dir.dot(own_away.normalized())
			if (knock and in_box and own_away.length() > 0.0001) else 0.0,
	})

func _award_foul(fouler, victim) -> void:
	var box = in_penalty_box(victim.pos, fouler.team)
	stats[fouler.team]["fouls"] += 1
	fouler.stats["fouls"] += 1
	var already: bool = fouler.yellow > 0
	var verdict := MatchDuelSheet.foul_card(fouler, victim, players, box, L,
		Callable(self, "attacking_x"), rng.randf())
	var card: String = str(verdict["card"])
	if bool(verdict["add_yellow"]):
		stats[fouler.team]["yellow"] += 1
	elif bool(verdict["add_red"]):
		stats[fouler.team]["red"] += 1
	if card != "":
		_send_off_or_book(fouler, card, str(verdict["restart"]))
	var spot = victim.pos
	if box:
		spot = penalty_spot_pos(victim.team)
		_emit("foul", _narrate("foul", {"fouler": fouler.name, "victim": victim.name, "penalty": true}), victim.team, victim)
		_start_restart("penalty", victim.team, spot, false, {}, card != "")
	else:
		_emit("foul", _narrate("foul", {"fouler": fouler.name, "victim": victim.name, "penalty": false}), victim.team, victim)
		_start_restart("free_kick", victim.team, spot, false, {}, card != "")
	var at: Vector2 = restart.get("pos", Vector2.ZERO)
	_audit_foul(fouler, {"advanced": bool(verdict["advanced"]), "cover": int(verdict["cover"]),
		"cover_outfield": int(verdict["cover_outfield"]),
		"keeper_goal_side": bool(verdict["keeper_goal_side"]),
		"dogso": bool(verdict["dogso"]), "in_box": box, "restart": str(restart.get("type", "")),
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
	var sent_off: bool = MatchDuelSheet.apply_card(p, ball, card, stats[p.team])
	if sent_off:
		_touch_squad()
		_emit("card", line, p.team, p)
		_add_involvement(p, "card", "Sent off", p.pos)
	else:
		_emit("card", line, p.team, p)
	_credit_stoppage("card", restart)
	if card != "yellow" and phase == "play":
		_advance_stoppage(p.team)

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
