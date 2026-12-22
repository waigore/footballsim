class_name MatchRestartSheet
extends RefCounted


const SHORT_CORNER_REACH := 8.0
const SHORT_CORNER_OFFSET := 6.0
const SHORT_OUTLET_RANGE := 34.0
const SHORT_OUTLET_STYLE := 0.58
const THROW_IN_RANGE := 26.0
const KICKOFF_MATE_OFFSET := 6.0
const KICKOFF_AIM_OFFSET := 2.0
const PENALTY_POWER := 0.92


static func find_taker(kind: String, team: int, pos: Vector2, players: Array,
		clock: float, recovery_until: Dictionary) -> MatchPlayer:
	if kind == "goal_kick":
		return _gk_of(players, team)
	if kind == "penalty":
		return best_penalty_taker(players, team)
	var best: MatchPlayer = null
	var bd := 1e9
	var fallback: MatchPlayer = null
	var fbd := 1e9
	for p in players:
		if p.team != team or p.sent_off or p.is_gk:
			continue
		var d: float = p.pos.distance_to(pos)
		if fallback == null or d < fbd - 0.0001 \
				or (absf(d - fbd) <= 0.0001 and p.number < fallback.number):
			fallback = p
			fbd = d
		if clock < float(recovery_until.get(p.id, -1.0)) - MatchContact.LOCKOUT_EPS:
			continue
		if d < bd - 0.0001:
			best = p
			bd = d
		elif absf(d - bd) <= 0.0001 and best != null and p.number < best.number:
			best = p
	return best if best != null else fallback


static func _gk_of(players: Array, team: int) -> MatchPlayer:
	for p in players:
		if p.team == team and p.is_gk and not p.sent_off:
			return p
	return null


static func best_penalty_taker(players: Array, team: int) -> MatchPlayer:
	var best: MatchPlayer = null
	var bs := -1.0
	for p in players:
		if p.team != team or p.sent_off or p.is_gk:
			continue
		var s: float = float(p.attr["sho"]) * 1.4 + float(p.attr["ovr"])
		if s > bs:
			bs = s
			best = p
	return best


static func arrange_penalty(players: Array, team: int, taker: MatchPlayer,
		pos: Vector2, dir: int, field_l: float, field_w: float,
		rng: RandomNumberGenerator) -> void:
	for q in players:
		if q.sent_off:
			continue
		if q.team != team and q.is_gk:
			continue
		if taker != null and q.id == taker.id:
			continue
		if q.is_gk:
			q.pos = Vector2(field_l - 0.5 if dir == 1 else 0.5, field_w * 0.5)
			q.target = q.pos
			continue
		var behind_x: float = pos.x - float(dir) * (4.5 + rng.randf_range(0.0, 7.0))
		var yy: float = clampf(field_w * 0.5 + rng.randf_range(-14.0, 14.0),
			3.0, field_w - 3.0)
		q.pos = Vector2(behind_x, yy)
		q.target = q.pos


static func nearest_teammate(players: Array, pos: Vector2, team: int,
		exclude_id: int) -> MatchPlayer:
	var best: MatchPlayer = null
	var bd := 1e9
	for p in players:
		if p.team != team or p.sent_off or p.id == exclude_id or p.is_gk:
			continue
		var d: float = p.pos.distance_squared_to(pos)
		if d < bd:
			bd = d
			best = p
	return best


static func nearest_opponent_dist(players: Array, pos: Vector2, team: int) -> float:
	var found = null
	var bd := 1e9
	for p in players:
		if p.team == team or p.sent_off:
			continue
		var d: float = pos.distance_squared_to(p.pos)
		if d < bd:
			bd = d
			found = p
	if found == null:
		return 99.0
	return pos.distance_to(found.pos)


static func best_short_outlet(players: Array, team: int, taker: MatchPlayer,
		dir: int) -> MatchPlayer:
	var best: MatchPlayer = null
	var bs := -1e9
	for p in players:
		if p.team != team or p.sent_off or p.id == taker.id or p.is_gk:
			continue
		var d: float = taker.pos.distance_to(p.pos)
		if d > SHORT_OUTLET_RANGE:
			continue
		var openness: float = nearest_opponent_dist(players, p.pos, p.team)
		var prog: float = MatchPitchSheet.attacking_x(dir, p.pos)
		var s: float = openness * 0.9 - d * 0.12 + prog * 0.02
		if s > bs:
			bs = s
			best = p
	return best


static func best_throw_target(players: Array, team: int, taker: MatchPlayer,
		dir: int) -> MatchPlayer:
	var best: MatchPlayer = null
	var bs := -1e9
	for p in players:
		if p.team != team or p.sent_off or p.id == taker.id:
			continue
		var d: float = taker.pos.distance_to(p.pos)
		if d > THROW_IN_RANGE:
			continue
		var s: float = -absf(d - 10.0) * 0.3 \
			+ nearest_opponent_dist(players, p.pos, p.team) * 0.6 \
			+ MatchPitchSheet.attacking_x(dir, p.pos) * 0.01
		if s > bs:
			bs = s
			best = p
	return best


static func kickoff_plan(players: Array, taker: MatchPlayer, team: int, dir: int,
		rng: RandomNumberGenerator) -> Dictionary:
	var mate_spot: Vector2 = taker.pos \
		+ Vector2(-float(dir) * KICKOFF_MATE_OFFSET, 0.0)
	var mate: MatchPlayer = nearest_teammate(players, mate_spot, team, taker.id)
	if mate == null:
		return {"action": "claim", "mate": null}
	return {
		"action": "pass",
		"mate": mate,
		"target": mate.pos + Vector2(-float(dir) * KICKOFF_AIM_OFFSET,
			rng.randf_range(-1.0, 1.0)),
	}


static func throw_in_plan(players: Array, taker: MatchPlayer, team: int,
		dir: int) -> Dictionary:
	var mate: MatchPlayer = best_throw_target(players, team, taker, dir)
	if mate == null:
		return {"action": "claim", "mate": null, "play_kind": "throw_in"}
	return {
		"action": "pass",
		"mate": mate,
		"target": mate.pos,
		"lofted": true,
		"mark_offside": false,
		"play_kind": "throw_in",
	}


static func goal_kick_plan(players: Array, taker: MatchPlayer, team: int, dir: int,
		live_style: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var possession: float = float(live_style.get("possession", 0.0))
	if possession > SHORT_OUTLET_STYLE:
		var mate: MatchPlayer = best_short_outlet(players, team, taker, dir)
		if mate != null:
			return {"action": "pass", "mate": mate, "target": mate.pos}
	var aim := Vector2(MatchPitchSheet.L * 0.5 + float(dir) * 12.0,
		MatchPitchSheet.W * 0.5 + rng.randf_range(-16.0, 16.0))
	return {"action": "clear", "aim": aim}


static func corner_plan(players: Array, taker: MatchPlayer, team: int, dir: int,
		corner_pos: Vector2, routine: String, rng: RandomNumberGenerator) -> Dictionary:
	var reach_spot: Vector2 = corner_pos \
		+ Vector2(-float(dir) * SHORT_CORNER_OFFSET, 0.0)
	var near: MatchPlayer = nearest_teammate(players, reach_spot, team, taker.id)
	if routine == "short" and near != null \
			and near.pos.distance_to(reach_spot) <= SHORT_CORNER_REACH:
		return {
			"kind": "pass",
			"routine": "short",
			"aim": near.pos,
			"mate": near,
			"lofted": false,
			"mark_offside": false,
			"counts_cross": true,
		}
	var used_routine: String = routine if routine != "short" else "far_post"
	var aim: Vector2 = MatchRestartGeometry.corner_target(used_routine, corner_pos)
	aim.y += rng.randf_range(-1.5, 1.5)
	return {
		"kind": "cross",
		"routine": used_routine,
		"aim": aim,
		"mate": null,
		"lofted": true,
		"mark_offside": false,
		"counts_cross": true,
	}


static func free_kick_plan(players: Array, taker: MatchPlayer, team: int, dir: int,
		indirect: bool, direct: bool, rng: RandomNumberGenerator) -> Dictionary:
	var goal: Vector2 = MatchPitchSheet.target_goal_pos(dir)
	var d: float = taker.pos.distance_to(goal)
	var shoot_p: float = 0.45 if direct else 0.15
	if indirect:
		shoot_p = 0.0
	if d < 27.0 and MatchPitchSheet.opponent_goal_angle(dir, taker.pos) > 0.16 \
			and rng.randf() < shoot_p:
		return {
			"kind": "shoot",
			"routine": "direct" if direct else "worked",
			"indirect": indirect,
			"distance": d,
			"aim": goal,
			"aim_y": rng.randf_range(-2.6, 2.6),
			"aim_z": rng.randf_range(0.4, 1.9),
		}
	if d < 45.0 and absf(taker.pos.y - MatchPitchSheet.W * 0.5) > 12.0:
		var target := Vector2(goal.x - float(dir) * 8.0,
			MatchPitchSheet.W * 0.5 + rng.randf_range(-3.0, 3.0))
		return {
			"kind": "cross",
			"routine": "direct" if direct else "worked",
			"indirect": indirect,
			"distance": d,
			"aim": target,
			"lofted": true,
		}
	var mate: MatchPlayer = best_short_outlet(players, team, taker, dir)
	return {
		"kind": "pass",
		"routine": "direct" if direct else "worked",
		"indirect": indirect,
		"distance": d,
		"aim": mate.pos if mate != null else taker.pos,
		"target": mate.pos + Vector2(float(dir) * 3.0, 0.0) if mate != null else taker.pos,
		"mate": mate,
	}


static func penalty_plan(rng: RandomNumberGenerator) -> Dictionary:
	var side: float = 1.0 if rng.randf() < 0.5 else -1.0
	return {
		"kind": "penalty",
		"power": PENALTY_POWER,
		"aim_y": side * rng.randf_range(1.6, 3.3),
		"aim_z": rng.randf_range(0.3, 1.5),
		"event": "penalty_taken",
	}


static func keeper_clear_point(from: Vector2, bars: Dictionary, aim: Vector2,
		rng: RandomNumberGenerator) -> Vector2:
	var s: float = MatchKicking.scatter(bars)
	if s > 0.0:
		return MatchKicking.landing(bars, from, aim,
			rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
	return MatchKicking.aim_point(bars, from, aim)


static func clear_ball_velocity(from: Vector2, point: Vector2) -> Dictionary:
	var dist: float = from.distance_to(point)
	var vz: float = sqrt(2.0 * 9.81 * clampf(dist * 0.22, 4.0, 11.0))
	var flight: float = 2.0 * vz / 9.81
	var vel: Vector2 = (point - from).normalized() \
		* clampf(dist / maxf(flight, 0.2), 8.0, 28.0)
	return {"vel": vel, "vz": vz, "z": 0.2}


static func corner_aim(routine: String, corner: Vector2, field_w: float) -> float:
	if routine == "short":
		return field_w * 0.5
	return MatchRestartGeometry.corner_target(routine, corner).y
