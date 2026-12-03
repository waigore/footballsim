extends "res://scripts/sim/match_engine/match_engine_kicks.gd"


const SMOTHER_RADIUS := 2.1
const SMOTHER_BOX := 3.0

func _move_players(dt: float) -> void:
	_sep_x.resize(players.size())
	_sep_y.resize(players.size())
	var idx := 0
	for q: Player in players:
		if q.sent_off:
			continue
		_sep_x[idx] = q.pos.x
		_sep_y[idx] = q.pos.y
		q._sep_idx = idx
		idx += 1
	_sep_count = idx
	for p: Player in players:
		if p.sent_off:
			continue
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
		if p.celebrate > 0.0:
			p.celebrate = maxf(0.0, p.celebrate - dt)
			if p.celebrate <= 0.0:
				p.speed_scale = 1.0
			else:
				p.speed_scale = 0.58
		elif phase == "goal":
			p.target = p.pos
			p.vel *= 0.82

		var to := p.target - p.pos
		var d := to.length()
		var fat := 0.70 + 0.30 * p.stamina
		var spd_cap := p.spd_max * fat * p.speed_scale * condition_speed
		var acc := p.acc * fat
		if p.celebrate > 0.0:
			spd_cap = minf(spd_cap, 4.2)
			acc *= 0.75
		if ball.owner_id == p.id:
			spd_cap = p.dri_speed * fat * p.speed_scale * condition_speed
			acc *= 0.86
		elif p.is_gk:
			spd_cap = minf(spd_cap, 5.6 + float(p.gk["spd"]) * 0.022)
		var desired_speed: float = spd_cap
		if d < 3.0:
			desired_speed = minf(spd_cap, d * 2.4)
		var desired_vel := Vector2.ZERO
		if d > 0.02:
			desired_vel = to / d * desired_speed

		desired_vel += _separation(p, p._sep_idx) * 1.4
		var dv := desired_vel - p.vel
		var max_dv := acc * dt
		if dv.length() > max_dv:
			dv = dv.normalized() * max_dv
		p.vel += dv

		var vl := p.vel.length()
		if vl > spd_cap * 1.25:
			p.vel = p.vel.normalized() * spd_cap * 1.25
			vl = p.vel.length()
		p.pos += p.vel * dt

		_sep_x[p._sep_idx] = p.pos.x
		_sep_y[p._sep_idx] = p.pos.y
		var moved := vl * dt
		p.stats["distance"] += moved
		if vl > 0.3:
			p.facing = p.vel.normalized()

		var intensity := clampf(vl / maxf(1.0, p.spd_max), 0.0, 1.0)
		var per_sec := Attrs.STAMINA_BASE + intensity * intensity * Attrs.STAMINA_EXERTION
		var venue_drain: float = 1.0
		if not neutral_venue:
			venue_drain = 0.96 if p.team == home_team else 1.02
		var drain: float = per_sec * dt * p.drain_phy * venue_drain
		p.stamina = maxf(Attrs.STAMINA_FLOOR, p.stamina - drain)

		p.pos.x = clampf(p.pos.x, -3.0, L + 3.0)
		p.pos.y = clampf(p.pos.y, -3.0, W + 3.0)
		if p.has_ball and ball.owner_id != p.id:
			p.has_ball = false

func _separation(p: Player, self_idx: int) -> Vector2:
	var push := Vector2.ZERO
	var px: float = p.pos.x
	var py: float = p.pos.y
	for j in _sep_count:
		if j == self_idx:
			continue


		var dx: float = px - _sep_x[j]
		if dx > 1.7 or dx < -1.7:
			continue
		var dy: float = py - _sep_y[j]
		if dy > 1.7 or dy < -1.7:
			continue
		var d2: float = dx * dx + dy * dy
		if d2 < 1.7 * 1.7 and d2 > 0.0001:
			var d := sqrt(d2)
			var w := (1.7 - d) / 1.7
			push += Vector2(dx, dy) / d * w * 0.55
	return push

func _ball_physics(dt: float, goal_mode: bool = false) -> void:
	if ball.owner_id >= 0:
		var p = by_id.get(ball.owner_id, null)
		if p == null:
			ball.owner_id = -1
		else:
			var lead = 0.55 + 0.18 * sin(clock * 9.0 + p.id)
			var ahead = p.facing * lead + p.vel * 0.045
			var target = p.pos + ahead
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

func _ball_interactions(dt: float) -> void:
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
	var owned_at_entry: bool = ball.owner_id >= 0
	if owned_at_entry:
		var own = by_id.get(ball.owner_id, null)
		if own == null or own.pos.distance_to(ball.pos) > 2.4:
			ball.owner_id = -1
		else:
			ball.loose_t = 0.0
			for q in players:
				if q.team == own.team or q.sent_off or q.is_gk or q.cooldown > 0.0:
					continue
				if clip_guard >= 0 and q.team != clip_guard and own.team == clip_guard:
					continue
				if q.pos.distance_to(own.pos) < 1.85:
					_attempt_tackle(q, own)
					if ball.owner_id < 0:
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

func _claim_keeper_window(in_flight: bool) -> void:
	var def_team := defending_team(ball.pos)
	var kgk = _gk_of(def_team)
	var keeper_guard: bool = clip_guard >= 0 and def_team != clip_guard
	if kgk != null and not kgk.sent_off and kgk.cooldown <= 0.0 and ball.owner_id < 0 \
			and not in_flight and not keeper_guard:
		var gdx = absf(kgk.pos.x - ball.pos.x)
		if gdx < 2.4:
			var d = kgk.pos.distance_to(ball.pos)
			var reach = 1.75 if ball.z < 2.6 else 1.2
			if d < reach:
				_gk_claim(kgk, d)

func _resolve_shot_block() -> void:
	if ball.shot_team < 0 or ball.z >= 1.9 or clock - ball.shot_time >= 0.9:
		return
	for q in players:
		if q.team == ball.shot_team or q.sent_off or q.is_gk or q.cooldown > 0.0:
			continue
		if q.pos.distance_to(ball.pos) < 1.75:
			if rng.randf() < HANDBALL_P:
				_award_handball(q)
				break
			var phase: Dictionary = offside_keep_snapshot()
			var defl: Vector2 = ball.vel.rotated(rng.randf_range(-0.9, 0.9)) * rng.randf_range(0.25, 0.5)
			if q.pos.distance_to(own_goal_pos(q.team)) < 22.0 and defl.dot(own_goal_pos(q.team) - q.pos) > 0.0:
				defl = Vector2(attacking_dir(q.team), rng.randf_range(-1.0, 1.0)).normalized() * defl.length()
			ball.vel = defl
			ball.vz = rng.randf_range(0.5, 2.0)
			ball.z = maxf(ball.z, 0.3)
			ball.shot_team = -1
			ball.planned_goal = false
			ball.last_touch_id = q.id
			ball.last_touch_team = q.team
			q.cooldown = 0.5
			_emit("block", _narrate("block", {"player": q.name, "shooter": _last_kicker_name(q.team)}), q.team, q)
			_flash(0.35)
			if not phase.is_empty():
				MatchPhaseOffside.audit(self, "keep", phase)
			break

func _scatter_loose_crowd() -> void:
	if ball.owner_id >= 0 or ball.loose_t <= 1.2:
		return
	var crowd := 0
	for p in players:
		if not p.sent_off and p.pos.distance_to(ball.pos) < 2.6:
			crowd += 1
	if crowd < 3:
		return
	ball.loose_t = 0.0
	var dir_out := Vector2.from_angle(rng.randf_range(0.0, TAU))
	if ball.pos.x < 12.0:
		dir_out = Vector2(1.0, rng.randf_range(-0.8, 0.8)).normalized()
	elif ball.pos.x > L - 12.0:
		dir_out = Vector2(-1.0, rng.randf_range(-0.8, 0.8)).normalized()
	ball.vel = dir_out * rng.randf_range(5.0, 9.0)
	ball.vz = rng.randf_range(0.5, 2.5)
	ball.z = 0.3
	for p in players:
		if not p.sent_off and p.pos.distance_to(ball.pos) < 2.0:
			p.cooldown = maxf(p.cooldown, 0.3)

func _resolve_aerial() -> void:
	if ball.z <= 0.9 or ball.z >= 3.1 or ball.owner_id >= 0:
		return
	var winner = null
	var wscore := -1.0
	for p in players:
		if p.sent_off or p.cooldown > 0.0:
			continue
		if clip_guard >= 0 and p.team != clip_guard:
			continue
		var d = p.pos.distance_to(ball.pos)
		if d < 1.35:
			var a = Attrs.aerial(p)
			if a > wscore:
				wscore = a
				winner = p
	if winner != null:
		_header(winner)


func _check_offside_involvement() -> void:
	if phase != "play" or not offside_active:
		return
	if clip_guard >= 0 and ball.planned_goal:
		return
	var t := offside_phase_team
	var flagged: Array = []
	for p in players:
		if p.offside_flag and p.team == t and not p.sent_off:
			flagged.append(p)
	if flagged.is_empty():
		offside_active = false
		return
	var carrier = by_id.get(ball.owner_id, null)
	var keeper = _gk_of(1 - t)
	var sight_live: bool = keeper != null and not keeper.sent_off and is_attacking_third(t, ball.pos)
	for p in flagged:
		if _offside_challenges(p, carrier):
			_offside(p, "challenge")
			return
		if _offside_blocks_sight(p, keeper, sight_live):
			_offside(p, "sight")
			return
		if _offside_blocks_run(p, t):
			_offside(p, "run")
			return


func _offside_challenges(p: Player, carrier: Player) -> bool:
	if carrier == null or carrier.team == p.team or carrier.sent_off:
		return false
	if p.pos.distance_to(carrier.pos) > 1.9:
		return false
	return _closing_speed(p, carrier) >= 0.5


func _offside_blocks_sight(p: Player, keeper: Player, sight_live: bool) -> bool:
	if not sight_live:
		return false
	if ball.pos.distance_to(keeper.pos) < 0.5:
		return false
	if not _on_segment(p.pos, ball.pos, keeper.pos):
		return false
	return _segment_distance(p.pos, ball.pos, keeper.pos) <= 1.0


func _offside_blocks_run(p: Player, t: int) -> bool:
	for q in players:
		if q.team == t or q.sent_off:
			continue
		if q.pos.distance_to(p.pos) > 1.0:
			continue
		if q.target.distance_to(ball.pos) > q.pos.distance_to(ball.pos):
			continue
		if not _on_segment(q.pos, p.pos, ball.pos):
			continue
		if _segment_distance(q.pos, p.pos, ball.pos) <= 1.0:
			return true
	return false


func _smother_carrier() -> void:
	var def_team := defending_team(ball.pos)
	var gk = _gk_of(def_team)
	if gk == null or gk.sent_off or gk.cooldown > 0.0:
		return
	if clip_guard >= 0 and def_team != clip_guard:
		return
	var own: Vector2 = own_goal_pos(gk.team)
	if absf(ball.pos.x - own.x) > SMOTHER_BOX:
		return
	var carried = by_id.get(ball.owner_id, null)
	if carried != null and carried.team != gk.team and gk.pos.distance_to(carried.pos) < SMOTHER_RADIUS:
		_gk_claim(gk, gk.pos.distance_to(ball.pos))
