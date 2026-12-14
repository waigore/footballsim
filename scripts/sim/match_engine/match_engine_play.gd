extends "res://scripts/sim/match_engine/match_engine_ball.gd"


const EDGE_INSET := 0.32
const GOAL_LINE_INSET := 1.2

func _move_players(dt: float) -> void:
	_rebuild_separation_grid()
	for p: MatchPlayer in players:
		if p.sent_off:
			continue
		_tick_animation(p, dt)
		_steer_player(p, dt)
		_drain_stamina(p, dt)
		_keep_on_the_pitch(p)
		if p.has_ball and ball.owner_id != p.id:
			p.has_ball = false

func _keep_on_the_pitch(p: MatchPlayer) -> void:
	var side_inset: float = 1.4 if p.is_gk else EDGE_INSET
	if out_of_play and not p.is_gk:
		side_inset = -OUT_PLAYER_STEP
	var end_inset: float = MatchContact.PLAY_ON_INSET if p.is_gk else -GOAL_LINE_INSET
	p.pos.x = clampf(p.pos.x, end_inset, L - end_inset)
	p.pos.y = clampf(p.pos.y, side_inset, W - side_inset)

func _tick_animation(p: MatchPlayer, dt: float) -> void:
	_tick_timers(p, dt)
	_tick_celebration(p, dt)

func _tick_timers(p: MatchPlayer, dt: float) -> void:
	if p.cooldown > 0.0:
		p.cooldown = maxf(0.0, p.cooldown - dt)
	if p.action_t > 0.0:
		p.action_t = maxf(0.0, p.action_t - dt)
	if p.jump_t > 0.0:
		p.jump_t = maxf(0.0, p.jump_t - dt)
		p.z = sin((1.0 - p.jump_t / 0.45) * PI) * 0.55 if p.jump_t > 0.0 else 0.0
	else:
		p.z = 0.0
	if p.dive_t > 0.0:
		p.dive_t = maxf(0.0, p.dive_t - dt)
		if p.dive_t <= 0.0:
			p.dive = Vector2.ZERO

func _tick_celebration(p: MatchPlayer, dt: float) -> void:
	if p.celebrate > 0.0:
		p.celebrate = maxf(0.0, p.celebrate - dt)
		if p.celebrate <= 0.0:
			p.speed_scale = 1.0
		else:
			p.speed_scale = 0.58
	elif phase == "goal":
		p.target = p.pos
		p.vel *= 0.82

func _steer_player(p: MatchPlayer, dt: float) -> void:
	if out_of_play:
		p.target = Vector2(clampf(p.target.x, 1.0, L - 1.0),
			clampf(p.target.y, 0.5, W - 0.5))
	var fat := 0.70 + 0.30 * p.stamina
	var spd_cap := _run_speed_cap(p, fat)
	var acc := _run_accel(p, fat)
	var desired_vel := _desired_velocity(p, spd_cap)
	p.vel += _clamped_accel(desired_vel - p.vel, acc * dt)
	var vl := p.vel.length()
	if vl > spd_cap * 1.25:
		p.vel = p.vel.normalized() * spd_cap * 1.25
		vl = p.vel.length()
	p.pos += p.vel * dt
	_sep_x[p._sep_idx] = p.pos.x
	_sep_y[p._sep_idx] = p.pos.y
	p.stats["distance"] += vl * dt
	if vl > 0.3:
		p.facing = p.vel.normalized()

func _clamped_accel(dv: Vector2, max_dv: float) -> Vector2:
	if dv.length() > max_dv:
		return dv.normalized() * max_dv
	return dv

func _run_speed_cap(p: MatchPlayer, fat: float) -> float:
	var cap := p.spd_max * fat * p.speed_scale * condition_speed
	if p.celebrate > 0.0:
		cap = minf(cap, 4.2)
	if ball.owner_id == p.id:
		cap = p.dri_speed * fat * p.speed_scale * condition_speed
	elif p.is_gk:
		cap = minf(cap, 5.6 + float(p.gk["spd"]) * 0.022)
	return cap

func _run_accel(p: MatchPlayer, fat: float) -> float:
	var acc := p.acc * fat
	if p.celebrate > 0.0:
		acc *= 0.75
	if ball.owner_id == p.id:
		acc *= 0.86
	return acc

func _desired_velocity(p: MatchPlayer, spd_cap: float) -> Vector2:
	var to := p.target - p.pos
	var d := to.length()
	var desired_speed: float = spd_cap
	if d < 3.0:
		desired_speed = minf(spd_cap, d * 2.4)
	var desired_vel := Vector2.ZERO
	if d > 0.02:
		desired_vel = to / d * desired_speed
	return desired_vel + _separation(p, p._sep_idx) * 1.4

func _drain_stamina(p: MatchPlayer, dt: float) -> void:
	var intensity := clampf(p.vel.length() / maxf(1.0, p.spd_max), 0.0, 1.0)
	var per_sec := AttrStamina.BASE + intensity * intensity * AttrStamina.EXERTION
	var venue_drain: float = 1.0
	if not neutral_venue:
		venue_drain = 0.96 if p.team == home_team else 1.02
	var drain: float = per_sec * dt * p.drain_phy * venue_drain
	p.stamina = maxf(AttrStamina.FLOOR, p.stamina - drain)
