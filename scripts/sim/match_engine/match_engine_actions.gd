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
	var intercepted: bool = p.team != ball.last_touch_team and ball.last_touch_team >= 0 \
		and ball.shot_team < 0 and ball.assist_id >= 0 and ball.last_touch_id == ball.assist_id \
		and ball.vel.length() >= MatchStats.INTERCEPTION_SPEED \
		and clock - ball.assist_time <= MatchStats.INTERCEPTION_WINDOW
	if ball.assist_id >= 0 and ball.last_touch_team == p.team and p.id != ball.assist_id:
		var passer = by_id.get(ball.assist_id, null)
		if passer != null:
			passer.stats["passes_ok"] += 1
			stats[p.team]["passes_ok"] += 1
	if p.team != ball.last_touch_team:
		ball.assist_id = -1
	ball.shot_team = -1
	if intercepted:
		p.stats["interceptions"] += 1
		stats[p.team]["interceptions"] += 1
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
	ball.planned_goal = false
	p.has_ball = true
	p.action_t = maxf(p.action_t, 0.14)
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


func _gk_claim(gk, d: float) -> void:
	var speed = ball.vel.length()
	var handle = AttrKeeper.handling(gk)
	var catch_chance = clampf(0.55 + handle * 0.5 - speed * 0.018 - condition_parry, 0.25, 0.98)
	var was_shot: bool = ball.shot_team == 1 - gk.team and clock - ball.shot_time < 4.0 and not ball.shot_saved
	var phase: Dictionary = offside_keep_snapshot()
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
		ball.vel = away.rotated(rng.randf_range(-0.5, 0.5)) * rng.randf_range(6.0, 11.0)
		ball.vz = 1.6
		ball.z = 0.2
		ball.owner_id = -1
		ball.shot_team = -1
		ball.shot_save_p = -1.0
		ball.shot_branch = ""
		if was_shot:
			ball.shot_saved = true
			gk.stats["saves"] += 1
			stats[gk.team]["saves"] += 1
			_emit("save", _narrate("save", {"player": gk.name, "credit": _shot_credit(gk), "how": "parry", "xg": ball.shot_xg}), gk.team, gk)
			_flash(0.8)
	if not phase.is_empty():
		MatchPhaseOffside.audit(self, "keep", phase)
