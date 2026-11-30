class_name GoalClipDrive
extends RefCounted


static func tick_once(d: GoalClipDirector) -> void:
	d.tick_count += 1
	if d.penalty:
		if d.tick_count == d.pass_tick:
			penalty_setup(d)
	else:
		if d.tick_count == d.pass_tick and d.assister != null and d.assister != d.scorer:
			d.engine.pass_ball(d.carrier, d.scorer.pos, false, d.scorer)
	if d.tick_count == d.strike_tick:
		strike(d)
	d.engine.tick()
	if d.goal_tick < 0 and d.engine.phase == "goal":
		d.goal_tick = d.tick_count
	if d.tick_count % GoalClipDirector.TICK_PER_SAMPLE == 0:
		sample(d)
	if d.tick_count >= GoalClipDirector.TOTAL_TICKS:
		d.done = true


static func penalty_setup(d: GoalClipDirector) -> void:
	var facing := GoalClipCast.dir(d)
	var goal := GoalClipCast.goal_x(d)
	var spot := Vector2(goal - float(facing) * 11.0, GoalClipDirector.PITCH_W * 0.5)
	d.engine._start_restart("penalty", d.team, spot)
	d.engine.restart["taker"] = d.scorer.id
	d.engine.restart_timer = 999.0
	if d.scorer != null:
		d.scorer.pos = spot
		d.scorer.target = spot
		d.scorer.facing = Vector2(facing, 0)
	d.engine.ball.owner_id = -1


static func strike(d: GoalClipDirector) -> void:
	var facing := GoalClipCast.dir(d)
	var goal := GoalClipCast.goal_x(d)
	var distance := 11.0 if d.penalty else 16.0
	d.engine.phase = "play"
	d.engine.restart = {}
	d.engine.restart_timer = 0.0
	d.scorer.pos = Vector2(
		goal - float(facing) * distance,
		clampf(GoalClipDirector.PITCH_W * 0.5 + d.engine.rng.randf_range(-1.5, 1.5), 22.0,
			GoalClipDirector.PITCH_W - 22.0)
	)
	d.scorer.target = d.scorer.pos
	d.scorer.facing = Vector2(facing, 0)
	d.engine.ball.owner_id = d.scorer.id
	d.engine.ball.pos = d.scorer.pos + d.scorer.facing * 0.45
	d.engine.ball.vel = Vector2.ZERO
	d.engine.ball.z = 0.11
	d.engine.ball.vz = 0.0
	d.engine.ball.spin = 0.0
	d.engine.ball.last_touch_id = d.scorer.id
	d.engine.ball.last_touch_team = d.team
	d.engine.ball.last_kick_id = d.scorer.id
	if d.assister != null:
		d.engine.ball.assist_id = d.assister.id
		d.engine.ball.assist_time = d.engine.clock - 1.0
	d.engine.shoot_ball(d.scorer, 0.0, 0.7, 1.0, "penalty" if d.penalty else "shot", true)


static func sample(d: GoalClipDirector) -> void:
	var flat: Array = []
	for p in d.engine.players:
		flat.append(snappedf(p.pos.x, 0.01))
		flat.append(snappedf(p.pos.y, 0.01))
	var scored: bool = d.goal_tick >= 0 and d.tick_count >= d.goal_tick
	if scored and d.goal_frame < 0:
		d.goal_frame = d.frames.size()
	var ref = d.engine.referee
	var frame := {
		"t": snappedf(float(d.tick_count) / 60.0, 0.01),
		"c": snappedf(d.engine.clock, 0.01),
		"s": [int(d.engine.score[0]), int(d.engine.score[1])],
		"g": 1 if scored else 0,
		"b":
		[
			snappedf(d.engine.ball.pos.x, 0.01),
			snappedf(d.engine.ball.pos.y, 0.01),
			snappedf(d.engine.ball.z, 0.01)
		],
		"p": flat,
		"r":
		[
			snappedf(ref.pos.x, 0.01),
			snappedf(ref.pos.y, 0.01),
			snappedf(ref.facing.x, 0.01),
			snappedf(ref.facing.y, 0.01)
		],
	}
	d.frames.append(frame)


static func goal_block(d: GoalClipDirector) -> Dictionary:
	var event: Dictionary = {}
	for e in d.engine.events:
		if str((e as Dictionary).get("type", "")) == "goal":
			event = e
	var scored: Dictionary = d.engine.last_goal
	var minute := int(scored.get("minute", int(d.request.get("minute", 1))))
	return {
		"scorer_key": str(d.scorer.key) if d.scorer != null else "",
		"scorer": str(scored.get("scorer", "")),
		"assist_key": str(scored.get("assist_key", "")),
		"assist": str(scored.get("assist", "")),
		"team": int(scored.get("team", d.team)),
		"minute": minute,
		"clock": float(event.get("clock", d.engine.clock)),
		"penalty": d.penalty,
		"goal_frame": d.goal_frame,
	}
