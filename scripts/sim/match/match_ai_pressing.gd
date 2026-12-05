class_name MatchAIPressing
extends RefCounted


var e = null
var pq = null


func _init(owner: MatchAIShapes) -> void:
	e = owner.e
	pq = owner.pq


func apply(plans: Dictionary = {}) -> void:
	var owner = e.ball_owner()
	var path: Dictionary = pq.ball_trajectory()
	for t in range(2):
		if owner != null and owner.team == t:
			continue
		var plan: Dictionary = plans.get(t, {})
		if plan.is_empty():
			plan = MatchAIDefence.plan(e, t)
		var in_box: bool = bool(plan.get("in_box", false))
		var ranked: Array = _rank(t, plan, path, owner)
		if ranked.is_empty() and owner == null and e.ball.loose_t > 2.0:
			var nearest = _nearest_outfield(t)
			if nearest != null:
				ranked.append({"p": nearest, "t": 9.9})
		if ranked.is_empty():
			continue
		if owner != null:
			_owned(t, plan, ranked, owner, in_box)
		else:
			_loose(t, ranked, path, in_box)


func _rank(t: int, plan: Dictionary, path: Dictionary, owner: Variant) -> Array:
	var travel: float = float(plan.get("travel", 0.0)) + MatchAIDefence.PRESS_TRAVEL_SLACK
	var ball_depth: float = float(plan.get("ball_depth", 0.0))
	var in_box: bool = bool(plan.get("in_box", false))
	var out: Array = []
	for p in e.outfield_of(t):
		if not _in_reach(p, travel):
			continue
		var rt: float = _reach(p, owner, path)
		if rt >= MatchAIDefence.PRESS_REACH_TIME:
			continue
		if MatchAIDefence.is_centre_back(p) and not in_box \
				and ball_depth > MatchAIDefence.PRESS_THIRD:
			continue
		out.append({"p": p, "t": rt})
	out.sort_custom(func(a, b): return a["t"] < b["t"])
	return out


func _in_reach(p: Variant, travel: float) -> bool:
	return p.pos.distance_to(e.ball.pos) <= travel


func _nearest_outfield(t: int) -> Variant:
	var best = null
	var bd := 1e9
	for p in e.outfield_of(t):
		var d: float = p.pos.distance_to(e.ball.pos)
		if d < bd:
			bd = d
			best = p
	return best


func _reach(p: Variant, owner: Variant, path: Dictionary) -> float:
	if owner != null and owner.team != p.team:
		var spd: float = maxf(0.1, p.spd_max * (0.72 + 0.28 * p.stamina))
		return p.pos.distance_to(owner.pos) / spd
	return pq.reach_time_on(p, path)


func _owned(t: int, plan: Dictionary, ranked: Array, owner: Variant, _in_box: bool) -> void:
	var presser: Variant = _committed(t, ranked)
	_press(presser, owner)
	_record_presser(t, presser)
	var cover = _cover_candidate(t, presser)
	if cover == null:
		return
	var spot: Vector2 = _cover(cover, t, plan)
	_record_cover(t, cover, spot)


func _committed(t: int, ranked: Array) -> Variant:
	var best: Variant = ranked[0]["p"]
	var state: Dictionary = e.pressing[t]
	var held = e.by_id.get(int(state.get("id", -1)), null)
	var current = _sticky(t, held, ranked)
	if current == null:
		return _resticky(t, best)
	return current


func _sticky(t: int, held: Variant, ranked: Array) -> Variant:
	if held == null or held.sent_off or held.is_gk or held.team != t:
		return null
	var since: float = float((e.pressing[t] as Dictionary).get("since", -1.0))
	if e.clock - since < MatchMovementParams.PRESS_SWITCH_MIN:
		return held
	for item in ranked:
		if item["p"] != held:
			continue
		var best_rt: float = float(ranked[0]["t"])
		var held_rt: float = float(item["t"])
		if held_rt <= best_rt + MatchMovementParams.PRESS_HYSTERESIS_EDGE \
				or float(ranked[0]["p"].pos.distance_to(e.ball.pos)) \
				< held.pos.distance_to(e.ball.pos) - MatchMovementParams.PRESS_HYSTERESIS_HOLD:
			return held
		return null
	return null


func _resticky(t: int, best: Variant) -> Variant:
	e.pressing[t] = {"id": int(best.id), "since": e.clock}
	return best


func _cover_candidate(t: int, presser: Variant) -> Variant:
	var target: Vector2 = _cover_point(t)
	var best = null
	var bd := 1e9
	for p in e.outfield_of(t):
		if p == presser:
			continue
		if MatchAIDefence.is_centre_back(p):
			continue
		var d: float = p.pos.distance_to(target)
		if d < bd:
			bd = d
			best = p
	return best


func _loose(t: int, ranked: Array, path: Dictionary, in_box: bool) -> void:
	var taken := 2 if in_box else 1
	var count := 0
	for item in ranked:
		if count >= taken:
			return
		var p: Variant = item["p"]
		p.target = pq.intercept_on(p, path)
		p.speed_scale = 1.0
		p.state = "press"
		_record_presser(t, p)
		count += 1


func _record_presser(t: int, p: Variant) -> void:
	var row: Dictionary = _row(t)
	row["pressers"].append(int(p.id))
	e.shape_pass["teams"][t] = row


func _record_cover(t: int, p: Variant, spot: Vector2) -> void:
	var row: Dictionary = _row(t)
	row["cover"] = int(p.id)
	row["cover_pos"] = spot
	e.shape_pass["teams"][t] = row


func _row(t: int) -> Dictionary:
	if not e.shape_pass is Dictionary:
		e.shape_pass = {"teams": {}}
	var teams: Dictionary = e.shape_pass.get("teams", {})
	if not teams.has(t):
		teams[t] = {"pressers": [], "cover": -1, "cover_pos": Vector2.ZERO}
	e.shape_pass["teams"] = teams
	return teams[t]


func _press(presser: Variant, owner: Variant) -> void:
	var target: Vector2 = owner.pos + owner.vel * 0.20
	target += (e.own_goal_pos(presser.team) - owner.pos).normalized() * 0.5
	target.x = clampf(target.x, 0.5, e.L - 0.5)
	target.y = clampf(target.y, 0.5, e.W - 0.5)
	presser.target = target
	presser.speed_scale = 1.0
	presser.state = "press"


func _cover(second: Variant, t: int, plan: Dictionary) -> Vector2:
	var carrier = e.ball_owner()
	var axis: Vector2 = e.own_goal_pos(t) - e.ball.pos
	if axis.length() < 0.1:
		axis = Vector2(float(e.attacking_dir(t)), 0.0)
	axis = axis.normalized()
	var ball_depth: float = float(plan.get("ball_depth",
		e.attacking_x(t, e.ball.pos)))
	var held: float = float(plan.get("held", 0.0))
	var depth: float = maxf(ball_depth - MatchAIDefence.COVER_BEHIND,
		held - MatchAIDefence.COVER_LINE_SLACK)
	depth = clampf(depth, ball_depth - MatchAIDefence.COVER_MAX_BEHIND,
		ball_depth - MatchAIDefence.COVER_MIN_BEHIND)
	var cover: Vector2 = e.ball.pos + axis * (ball_depth - depth)
	if carrier != null and cover.distance_to(carrier.pos) < MatchAIDefence.COVER_MIN_CLEARANCE:
		cover = carrier.pos + axis * MatchAIDefence.COVER_MIN_CLEARANCE
	second.target = cover
	second.speed_scale = 0.95
	second.state = "cover"
	return cover


func _cover_point(t: int) -> Vector2:
	var axis: Vector2 = e.own_goal_pos(t) - e.ball.pos
	if axis.length() < 0.1:
		axis = Vector2(float(e.attacking_dir(t)), 0.0)
	return e.ball.pos + axis.normalized() * MatchAIDefence.COVER_BEHIND
