class_name GoalClipCast
extends RefCounted


static func dir(d: GoalClipDirector) -> int:
	return int(d.engine.teams[d.team]["dir"])


static func goal_x(d: GoalClipDirector) -> float:
	return GoalClipDirector.GOAL_LINE if dir(d) == 1 else 0.0


static func find(d: GoalClipDirector, key: String):
	if key == "":
		return null
	for p in d.engine.players:
		if str(p.key) == key:
			return p
	return null


static func fallback_scorer(d: GoalClipDirector):
	for p in d.engine.players:
		if p.team == d.team and not p.is_gk:
			return p
	return null


static func place_players(d: GoalClipDirector) -> void:
	var facing := dir(d)
	var goal := goal_x(d)
	var attacking: Array = []
	var defending: Array = []
	for p in d.engine.players:
		if p.team == d.team:
			attacking.append(p)
		else:
			defending.append(p)
	for i in range(attacking.size()):
		var p = attacking[i]
		var y := 10.0 + (float(i) / float(maxi(attacking.size() - 1, 1))) * (GoalClipDirector.PITCH_W - 20.0)
		var depth := 20.0 + float(i % 4) * 6.0
		p.pos = Vector2(goal - float(facing) * depth, y)
	for i in range(defending.size()):
		var p = defending[i]
		if p.is_gk:
			continue
		var y := 12.0 + (float(i) / float(maxi(defending.size() - 1, 1))) * (GoalClipDirector.PITCH_W - 24.0)
		var depth := 4.0 + float(i % 4) * 5.0
		p.pos = Vector2(goal - float(facing) * depth, y)
	var keeper = d.engine._gk_of(1 - d.team)
	if keeper != null:
		keeper.pos = Vector2(goal - float(facing) * 1.2, GoalClipDirector.PITCH_W * 0.5)
	for p in d.engine.players:
		p.vel = Vector2.ZERO
		p.target = p.pos
		p.facing = Vector2(facing if p.team == d.team else -facing, 0)
	if d.scorer != null:
		d.scorer.pos = Vector2(
			goal - float(facing) * 20.0,
			clampf(GoalClipDirector.PITCH_W * 0.5 + d.engine.rng.randf_range(-2.0, 2.0), 10.0,
				GoalClipDirector.PITCH_W - 10.0)
		)
		d.scorer.target = Vector2(goal - float(facing) * 15.0, d.scorer.pos.y)
		d.scorer.facing = Vector2(facing, 0)
	if d.carrier != null and d.carrier != d.scorer:
		d.carrier.pos = Vector2(
			goal - float(facing) * 26.0,
			clampf(GoalClipDirector.PITCH_W * 0.5 + d.engine.rng.randf_range(-6.0, 6.0), 10.0,
				GoalClipDirector.PITCH_W - 10.0)
		)
		d.carrier.target = Vector2(goal - float(facing) * 18.0, d.carrier.pos.y)
		d.carrier.facing = Vector2(facing, 0)


static func begin_possession(d: GoalClipDirector) -> void:
	d.engine.ball.pos = d.carrier.pos + d.carrier.facing * 0.45
	d.engine.ball.vel = Vector2.ZERO
	d.engine.ball.z = 0.11
	d.engine.ball.vz = 0.0
	d.engine.ball.spin = 0.0
	d.engine.ball.owner_id = d.carrier.id
	d.engine.ball.last_touch_id = d.carrier.id
	d.engine.ball.last_touch_team = d.team
	d.engine.ball.last_kick_id = d.carrier.id
	d.engine.ball.assist_id = -1
	d.engine.ball.assist_time = -10.0
	d.engine.ball.shot_team = -1
	d.engine.ball.planned_goal = false
	d.carrier.has_ball = true
	d.engine.possession_team = d.team
	d.engine.possession_loose = false
