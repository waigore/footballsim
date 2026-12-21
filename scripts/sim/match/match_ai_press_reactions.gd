class_name MatchAIPressReactions
extends RefCounted


const STICKY_EDGE := MatchMovementParams.PRESS_HYSTERESIS_EDGE
const STICKY_HOLD := MatchMovementParams.PRESS_HYSTERESIS_HOLD
const STICKY_MIN := MatchMovementParams.PRESS_SWITCH_MIN


var e = null
var pq = null
var positions: MatchAIPressPositions = null


func _init(owner: MatchAIPressing) -> void:
	e = owner.e
	pq = owner.pq
	positions = owner.positions


func rank(t: int, plan: Dictionary, path: Dictionary, owner: Variant) -> Array:
	var travel: float = float(plan.get("travel", 0.0)) + MatchAIBlock.PRESS_TRAVEL_SLACK
	var ball_depth: float = float(plan.get("ball_depth", 0.0))
	var in_box: bool = bool(plan.get("in_box", false))
	var out: Array = []
	for p in e.outfield_of(t):
		if not _in_reach(p, travel):
			continue
		var rt: float = _reach(p, owner, path)
		if rt >= MatchAIBlock.PRESS_REACH_TIME:
			continue
		if p.stamina < MatchAIPressing.STAMINA_FATIGUE:
			rt += (MatchAIPressing.STAMINA_FATIGUE - p.stamina) * MatchAIPressing.FATIGUE_PENALTY
		if MatchAIDefence.is_centre_back(p) and not in_box \
				and ball_depth > MatchAIBlock.PRESS_THIRD:
			continue
		out.append({"p": p, "t": rt})
	out.sort_custom(func(a, b): return a["t"] < b["t"])
	return out


func nearest_outfield(t: int) -> Variant:
	var best = null
	var bd := 1e9
	for p in e.outfield_of(t):
		var d: float = p.pos.distance_to(e.ball.pos)
		if d < bd:
			bd = d
			best = p
	return best


func committed(t: int, ranked: Array, owner: Variant) -> Variant:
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
	if eligible and e.clock - float(state.get("since", -1.0)) < STICKY_MIN:
		return held
	var current = _sticky(held, ranked)
	if current == null:
		return _resticky(t, best, owner)
	return current


func outlet_cutter(ranked: Array, owner: Variant, taken: Array, outlet: Variant) -> Variant:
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


func cover_candidate(t: int, taken: Array, target: Vector2) -> Variant:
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


func loose(t: int, ranked: Array, path: Dictionary, in_box: bool) -> void:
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
	var row: Dictionary = positions.row(t)
	row["pressers"].append(int(p.id))
	e.shape_pass["teams"][t] = row


func _sticky(held: Variant, ranked: Array) -> Variant:
	if held == null or held.sent_off or held.is_gk:
		return null
	for item in ranked:
		if item["p"] != held:
			continue
		var best_rt: float = float(ranked[0]["t"])
		var held_rt: float = float(item["t"])
		var best_d: float = ranked[0]["p"].pos.distance_to(e.ball.pos)
		var held_d: float = held.pos.distance_to(e.ball.pos)
		if held_rt <= best_rt + STICKY_EDGE or best_d >= held_d - STICKY_HOLD:
			return held
		return null
	return null


func _resticky(t: int, best: Variant, owner: Variant) -> Variant:
	var carrier: int = -1 if owner == null else int(owner.id)
	if e.trace_enabled and int(e.pressing[t].get("id", -1)) != int(best.id):
		e._trace("press_switch", {"team": t, "player": int(best.id),
			"previous": int(e.pressing[t].get("id", -1)), "carrier": carrier, "pos": best.pos})
	e.pressing[t] = {"id": int(best.id), "since": e.clock, "carrier": carrier}
	return best


func _in_reach(p: Variant, travel: float) -> bool:
	return p.pos.distance_to(e.ball.pos) <= travel


func _reach(p: Variant, owner: Variant, path: Dictionary) -> float:
	if owner != null and owner.team != p.team:
		var spd: float = maxf(0.1, p.spd_max * (0.72 + 0.28 * p.stamina))
		return p.pos.distance_to(owner.pos) / spd
	return pq.reach_time_on(p, path)
