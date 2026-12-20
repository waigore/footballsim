class_name MatchPressurePlanning
extends MatchAIPlanning


const PASS_RELIEF_PRESSURE := 0.80
const RECEIPT_PRESSURE := 0.70
const RECEIPT_HOLD_CAP := 0.35

var receipt_at = {}


func reset_state() -> void:
	passes.reset()
	shots.reset()
	decide_cd.clear()
	receipt_at.clear()


func decide(p: MatchPlayer) -> void:
	if not _due(p):
		return
	if intent != null and intent.decide(p):
		return
	var pressure: float = e.pressure_on(p)
	var goal: Vector2 = e.target_goal_pos(p.team)
	var dist: float = p.pos.distance_to(goal)
	var angle: float = e.opponent_goal_angle(p)
	var style: Dictionary = e.style_of(p.team)
	var own_third: bool = e.attacking_x(p.team, p.pos) < e.L * 0.34
	var final_third: bool = e.attacking_x(p.team, p.pos) > e.L * 0.66

	if shots.try_shot(p, dist, angle, pressure, final_third):
		return
	if shots.try_long_shot(p, dist, pressure, angle):
		return
	var break_pt: Variant = passes.recycle_break(p, pressure, style)
	if break_pt != null:
		var target: Vector2 = break_pt
		if e.verbose:
			e._vlog("  decide-break %s away from pressure %.2f" % [p.name, pressure])
		passes.remember(p)
		e.pass_ball(p, target, false, null, "pass")
		return
	var best = passes.best_pass(p, style)
	var drib_score: float = _dribble_score(p, dist, pressure, style, own_third)
	var clear_score: float = _clear_score(p, pressure, own_third)
	var pass_margin: float = pass_margin_for(pressure, final_third, str(best["kind"]))

	if clear_score > drib_score and clear_score > best["score"]:
		var aim: Vector2 = Vector2(e.L * 0.5 + e.attacking_dir(p.team) * 14.0, clampf(34.0 + e.rng.randf_range(-18.0, 18.0), 8.0, e.W - 8.0))
		e.clear_ball(p, aim)
		return
	if best["mate"] != null and best["score"] > drib_score + pass_margin \
			and best["score"] > PASS_MIN_SCORE:
		if e.verbose:
			e._vlog("  decide-pass %s score=%.2f vs dribble %.2f (%s %.0fm)" % [best["mate"].name, best["score"], drib_score, best["kind"], p.pos.distance_to(best["mate"].pos)])
		passes.remember(p)
		e.pass_ball(p, best["point"], best["loft"], best["mate"], best["kind"])
		return
	_dribble(p, goal, pressure)


func _due(p: MatchPlayer) -> bool:
	if p.action_t > 0.0:
		return false
	var pressure: float = e.pressure_on(p)
	var cd: float = float(decide_cd.get(p.id, 0.0))
	if e.clock < cd:
		if pressure < RECEIPT_PRESSURE or not receipt_at.has(p.id) \
				or e.clock < float(receipt_at[p.id]) + RECEIPT_HOLD_CAP:
			return false
	var deep_attack: bool = e.attacking_x(p.team, p.pos) > e.L * 0.62
	var tempo: float = float(e.style_of(p.team).get("tempo", 0.5))
	decide_cd[p.id] = e.clock + decide_cadence(tempo, pressure, deep_attack) \
		+ e.rng.randf_range(0.0, CADENCE_JITTER)
	receipt_at.erase(p.id)
	return true


static func receipt_wait(cadence: float, pressure: float) -> float:
	if pressure >= RECEIPT_PRESSURE:
		return minf(cadence, RECEIPT_HOLD_CAP)
	return cadence


static func pass_margin_for(pressure: float, final_third: bool, kind: String) -> float:
	if final_third or pressure >= PASS_RELIEF_PRESSURE or kind in ["cross", "through"]:
		return PASS_FINAL_THIRD_MARGIN
	return PASS_DRIBBLE_MARGIN


func decision_eta(p: Variant) -> float:
	var cd: float = super.decision_eta(p)
	if receipt_at.has(p.id) and e.pressure_on(p) >= RECEIPT_PRESSURE:
		cd = minf(cd, float(receipt_at[p.id]) + RECEIPT_HOLD_CAP - e.clock)
	return cd


func hold_after_receive(p: Variant) -> void:
	var pressure: float = e.pressure_on(p)
	var tempo: float = float(e.style_of(p.team).get("tempo", 0.5))
	var deep_attack: bool = e.attacking_x(p.team, p.pos) > e.L * 0.62
	receipt_at[p.id] = e.clock
	decide_cd[p.id] = e.clock + receipt_wait(
		decide_cadence(tempo, pressure, deep_attack), pressure)
