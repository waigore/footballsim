class_name MatchAIPressing
extends RefCounted


const STAMINA_FATIGUE := 0.45
const FATIGUE_PENALTY := 8.0
const OUTLET_MIN := 2.0
const OUTLET_MAX := 22.0
const OUTLET_GAP_MIN := 2.0
const OUTLET_GAP_MAX := 5.0
const SHADE_DEPTH := 60.0
const SHADE_LATERAL_MIN := 4.0
const SHADE_BLEND := 0.45
const ANTI_SWARM := 2


var e = null
var pq = null


func _init(owner: MatchAIShapes) -> void:
	e = owner.e
	pq = owner.pq


static func press_triggered(engine: Variant, t: int) -> bool:
	var owner = engine.ball_owner()
	if owner == null or owner.team == t:
		return false
	if absf(engine.ball.pos.y - engine.W * 0.5) > 29.0:
		return true
	if engine.brain != null and engine.brain.on_ball != null:
		var chain: Array = engine.brain.on_ball.pass_chain[owner.team]
		if chain.size() >= 4:
			return true
	return false


static func press_budget(style: Dictionary, ball_depth: float, triggered: bool) -> int:
	var press := float(style.get("press", 0.5))
	var trig := str(style.get("press_trigger", "standard"))
	if press < 0.35 and trig != "high":
		return 1
	if trig == "high":
		return ANTI_SWARM if ball_depth >= 52.5 else 1
	if press > 0.65:
		return ANTI_SWARM if ball_depth >= 70.0 else 1
	return ANTI_SWARM if triggered and ball_depth >= 52.5 else 1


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
		if p.stamina < STAMINA_FATIGUE:
			rt += (STAMINA_FATIGUE - p.stamina) * FATIGUE_PENALTY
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
	var budget: int = clampi(int(plan.get("budget", 1)), 1, ANTI_SWARM)
	var presser: Variant = _committed(t, ranked, owner)
	if presser == null:
		return
	_press(presser, owner)
	_record_presser(t, presser)
	var taken: Array = [presser]
	if budget >= 2:
		var cutter = _outlet_cutter(ranked, owner, taken)
		if cutter != null:
			_cut_outlet(cutter, owner, t)
			_record_presser(t, cutter)
			taken.append(cutter)
	var cover = _cover_candidate(t, taken)
	if cover == null:
		return
	var spot: Vector2 = _cover(cover, t, plan)
	_record_cover(t, cover, spot)


func _committed(t: int, ranked: Array, owner: Variant) -> Variant:
	if ranked.is_empty():
		return null
	var best: Variant = ranked[0]["p"]
	var state: Dictionary = e.pressing[t]
	var held = e.by_id.get(int(state.get("id", -1)), null)
	var now: int = -1 if owner == null else int(owner.id)
	if now != int(state.get("carrier", -1)):
		return _resticky(t, best, owner)
	var eligible: bool = held != null and not held.sent_off and not held.is_gk \
		and held.team == t and (owner == null or held.team != owner.team)
	if eligible and e.clock - float(state.get("since", -1.0)) < MatchMovementParams.PRESS_SWITCH_MIN:
		return held
	var current = _sticky(t, held, ranked)
	if current == null:
		return _resticky(t, best, owner)
	return current


func _sticky(t: int, held: Variant, ranked: Array) -> Variant:
	if held == null or held.sent_off or held.is_gk:
		return null
	for item in ranked:
		if item["p"] != held:
			continue
		var best_rt: float = float(ranked[0]["t"])
		var held_rt: float = float(item["t"])
		var best_d: float = ranked[0]["p"].pos.distance_to(e.ball.pos)
		var held_d: float = held.pos.distance_to(e.ball.pos)
		if held_rt <= best_rt + MatchMovementParams.PRESS_HYSTERESIS_EDGE \
				or best_d >= held_d - MatchMovementParams.PRESS_HYSTERESIS_HOLD:
			return held
		return null
	return null


func _resticky(t: int, best: Variant, owner: Variant) -> Variant:
	var carrier: int = -1 if owner == null else int(owner.id)
	e.pressing[t] = {"id": int(best.id), "since": e.clock, "carrier": carrier}
	return best


func _outlet_cutter(ranked: Array, owner: Variant, taken: Array) -> Variant:
	var outlet = _primary_outlet(owner)
	var best = null
	var bd := 1e9
	for item in ranked:
		var p: Variant = item["p"]
		if taken.has(p) or MatchAIDefence.is_centre_back(p):
			continue
		var d: float = p.pos.distance_to(outlet.pos) if outlet != null \
			else p.pos.distance_to(owner.pos)
		if d < bd:
			bd = d
			best = p
	return best


func _primary_outlet(owner: Variant) -> Variant:
	if owner == null:
		return null
	var best = null
	var bd := 1e9
	for q in e.outfield_of(owner.team):
		if q.id == owner.id:
			continue
		var d: float = q.pos.distance_to(owner.pos)
		if d < OUTLET_MIN or d > OUTLET_MAX:
			continue
		if d < bd:
			bd = d
			best = q
	return best


func _cut_outlet(cutter: Variant, owner: Variant, t: int) -> void:
	var target: Vector2
	var outlet = _primary_outlet(owner)
	if outlet != null:
		var gap: float = clampf(owner.pos.distance_to(outlet.pos) * 0.5,
			OUTLET_GAP_MIN, OUTLET_GAP_MAX)
		target = owner.pos + (outlet.pos - owner.pos).normalized() * gap
	else:
		target = owner.pos + (e.own_goal_pos(t) - owner.pos).normalized() * OUTLET_GAP_MIN
	target.x = clampf(target.x, 0.5, e.L - 0.5)
	target.y = clampf(target.y, 0.5, e.W - 0.5)
	cutter.target = target
	cutter.speed_scale = 1.0
	cutter.state = "press"


func _cover_candidate(t: int, taken: Array) -> Variant:
	var target: Vector2 = _cover_point(t)
	var best = null
	var bd := 1e9
	for p in e.outfield_of(t):
		if taken.has(p):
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
		teams[t] = {"pressers": [], "cover": -1, "cover_pos": Vector2.ZERO, "shading": false}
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
	var row: Dictionary = _row(t)
	if _cover_shading(t, plan) and carrier != null:
		var outlet = _lateral_outlet(t, carrier)
		if outlet != null:
			var spot: Vector2 = e.ball.pos.lerp(outlet.pos, SHADE_BLEND)
			if spot.distance_to(carrier.pos) < MatchAIDefence.COVER_MIN_CLEARANCE:
				var dir: Vector2 = spot - carrier.pos
				if dir.length() < 0.1:
					dir = e.own_goal_pos(carrier.team) - carrier.pos
				spot = carrier.pos + dir.normalized() * MatchAIDefence.COVER_MIN_CLEARANCE
			second.target = spot
			second.speed_scale = 0.95
			second.state = "cover"
			row["shading"] = true
			e.shape_pass["teams"][t] = row
			return spot
	row["shading"] = false
	e.shape_pass["teams"][t] = row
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


func _cover_shading(t: int, plan: Dictionary) -> bool:
	var style: Dictionary = e.style_of(t)
	var press := float(style.get("press", 0.5))
	var trig := str(style.get("press_trigger", "standard"))
	var depth: float = float(plan.get("ball_depth", 0.0))
	return (press > 0.65 or trig == "high") and depth > SHADE_DEPTH


func _lateral_outlet(t: int, carrier: Variant) -> Variant:
	var best = null
	var best_score := 0.0
	for q in e.outfield_of(carrier.team):
		if q.id == carrier.id:
			continue
		var lateral: float = absf(q.pos.y - carrier.pos.y)
		if lateral < SHADE_LATERAL_MIN:
			continue
		var ahead: float = e.attacking_x(carrier.team, q.pos) \
			- e.attacking_x(carrier.team, carrier.pos)
		if ahead < -4.0:
			continue
		var score: float = lateral + ahead * 0.5
		if score > best_score:
			best_score = score
			best = q
	return best


func _cover_point(t: int) -> Vector2:
	var axis: Vector2 = e.own_goal_pos(t) - e.ball.pos
	if axis.length() < 0.1:
		axis = Vector2(float(e.attacking_dir(t)), 0.0)
	return e.ball.pos + axis.normalized() * MatchAIDefence.COVER_BEHIND
