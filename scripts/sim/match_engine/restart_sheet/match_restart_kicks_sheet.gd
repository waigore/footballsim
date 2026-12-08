class_name MatchRestartKicksSheet
extends RefCounted


const SHORT_CORNER_REACH := 8.0


static func execute(engine: MatchEngine, taker: MatchPlayer) -> void:
	match str(engine.restart["type"]):
		"kickoff":
			kickoff(engine, taker)
		"throw_in":
			throw_in(engine, taker)
		"goal_kick":
			goal_kick(engine, taker)
		"corner":
			corner(engine, taker)
		"free_kick":
			free_kick(engine, taker)
		"penalty":
			penalty(engine, taker)
		_:
			engine._claim_ball(taker)


static func kickoff(engine: MatchEngine, taker: MatchPlayer) -> void:
	var team: int = int(engine.restart["team"])
	var dir: int = engine.attacking_dir(team)
	var mate = engine._nearest_teammate_to(
		taker.pos + Vector2(-dir * 6.0, 0.0), team, false, taker.id)
	if mate != null:
		engine.pass_ball(taker, mate.pos + Vector2(-dir * 2.0, engine.rng.randf_range(-1.0, 1.0)))
	else:
		engine._claim_ball(taker)


static func throw_in(engine: MatchEngine, taker: MatchPlayer) -> void:
	var team: int = int(engine.restart["team"])
	var mate = best_throw_target(engine, team, taker)
	if mate != null:
		engine.pass_ball(taker, mate.pos, true, mate, "pass", false)
	else:
		engine._claim_ball(taker)
	engine.ball.last_play_kind = "throw_in"


static func goal_kick(engine: MatchEngine, taker: MatchPlayer) -> void:
	var team: int = int(engine.restart["team"])
	var style: float = float(engine.style_of(team)["possession"])
	if style > 0.58:
		var mate = engine._best_short_outlet(team, taker)
		if mate != null:
			engine.pass_ball(taker, mate.pos, false, mate, "pass", false)
		else:
			clear_long(engine, taker, team)
	else:
		clear_long(engine, taker, team)


static func corner(engine: MatchEngine, taker: MatchPlayer) -> void:
	var team: int = int(engine.restart["team"])
	var corner_pos: Vector2 = engine.restart["pos"]
	var routine: String = "far_post"
	if engine.manager != null:
		routine = engine.manager.tactics_for(team).corner_routine()
	var near = engine._nearest_teammate_to(
		corner_pos + Vector2(-engine.attacking_dir(team) * 6.0, 0.0),
		team, false, taker.id)
	if routine == "short" and near != null and near.pos.distance_to(
			corner_pos + Vector2(-engine.attacking_dir(team) * 6.0, 0.0)) <= SHORT_CORNER_REACH:
		engine.restart["kick"] = {"kind": "pass", "routine": "short", "aim": near.pos}
		engine.pass_ball(taker, near.pos, false, near, "pass", false)
	else:
		var aim: Vector2 = MatchRestarts.corner_target(
			routine if routine != "short" else "far_post", corner_pos)
		aim.y += engine.rng.randf_range(-1.5, 1.5)
		engine.restart["kick"] = {"kind": "cross",
			"routine": routine if routine != "short" else "far_post", "aim": aim}
		engine.pass_ball(taker, aim, true, null, "cross", false)
	engine.stats[team]["crosses"] = engine.stats[team].get("crosses", 0) + 1


static func free_kick(engine: MatchEngine, taker: MatchPlayer) -> void:
	var team: int = int(engine.restart["team"])
	var goal: Vector2 = engine.target_goal_pos(team)
	var d: float = taker.pos.distance_to(goal)
	var indirect_fk: bool = bool(engine.restart.get("indirect", false))
	var direct: bool = engine.manager == null or engine.manager.tactics_for(team).free_kick_routine() == "direct"
	var shoot_p: float = 0.45 if direct else 0.15
	if indirect_fk:
		shoot_p = 0.0
	if d < 27.0 and engine.opponent_goal_angle(taker) > 0.16 and engine.rng.randf() < shoot_p:
		engine.restart["kick"] = {"kind": "shoot", "routine": "direct" if direct else "worked",
			"indirect": indirect_fk, "distance": d, "aim": goal}
		engine.shoot_ball(taker, engine.rng.randf_range(-2.6, 2.6),
			engine.rng.randf_range(0.4, 1.9), 1.0, "freekick")
	elif d < 45.0 and absf(taker.pos.y - engine.W * 0.5) > 12.0:
		var target := Vector2(goal.x - engine.attacking_dir(team) * 8.0,
			engine.W * 0.5 + engine.rng.randf_range(-3.0, 3.0))
		engine.restart["kick"] = {"kind": "cross", "routine": "direct" if direct else "worked",
			"indirect": indirect_fk, "distance": d, "aim": target}
		engine.pass_ball(taker, target, true, null, "cross")
	else:
		var mate = engine._best_short_outlet(team, taker)
		engine.restart["kick"] = {"kind": "pass", "routine": "direct" if direct else "worked",
			"indirect": indirect_fk, "distance": d, "aim": mate.pos if mate != null else taker.pos}
		if mate != null:
			engine.pass_ball(taker, mate.pos + Vector2(engine.attacking_dir(team) * 3.0, 0.0), false, mate)
		else:
			engine._claim_ball(taker)


static func penalty(engine: MatchEngine, taker: MatchPlayer) -> void:
	engine.restart["kick"] = {"kind": "penalty"}
	take_penalty(engine, taker, int(engine.restart["team"]))


static func take_penalty(engine: MatchEngine, taker: MatchPlayer, team: int) -> void:
	var side: float = 1.0 if engine.rng.randf() < 0.5 else -1.0
	var aim_y: float = side * engine.rng.randf_range(1.6, 3.3)
	var aim_z: float = engine.rng.randf_range(0.3, 1.5)
	engine.shoot_ball(taker, aim_y, aim_z, 0.92, "penalty")
	engine.ball.pos = engine.restart["pos"]
	engine.phase = "play"
	engine._emit("penalty_taken",
		engine._narrate("penalty_taken", {"player": taker.name}), team, taker)
	engine._note_penalty_taken(taker, team)


static func best_throw_target(engine: MatchEngine, team: int, taker: MatchPlayer):
	var best = null
	var bs := -1e9
	for p in engine.players:
		if p.team != team or p.sent_off or p.id == taker.id:
			continue
		var d: float = taker.pos.distance_to(p.pos)
		if d > 26.0:
			continue
		var s: float = -absf(d - 10.0) * 0.3 + engine.nearest_opponent_dist(p.pos, p.team) * 0.6 + engine.attacking_x(team, p.pos) * 0.01
		if s > bs:
			bs = s
			best = p
	return best


static func clear_long(engine: MatchEngine, taker: MatchPlayer, team: int) -> void:
	var aim := Vector2(engine.L * 0.5 + engine.attacking_dir(team) * 12.0,
		engine.W * 0.5 + engine.rng.randf_range(-16.0, 16.0))
	engine.keeper_clear(taker, aim, false)
