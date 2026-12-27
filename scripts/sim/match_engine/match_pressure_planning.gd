class_name MatchPressurePlanning
extends MatchAIPlanning


const PRESSURE_RELEASE := MatchCadenceSheet.PRESSURE_RELEASE
const HARD_PRESSURE_RELEASE := MatchCadenceSheet.HARD_PRESSURE_RELEASE
const RECEIPT_HOLD_CAP := MatchCadenceSheet.RECEIPT_HOLD_CAP
const SINGLE_HOLD_CAP := MatchCadenceSheet.SINGLE_HOLD_CAP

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
	if e.trace_enabled:
		trace_dribble(p, pressure, drib_score, best["score"], clear_score)


func _due(p: Variant) -> bool:
	var pressure: float = e.pressure_on(p)
	var cadence: float = _cadence(p, pressure)
	return MatchCadenceSheet.due_check(decide_cd, receipt_at, e.clock, int(p.id),
		float(p.action_t), pressure, cadence, e.rng)


static func receipt_wait(cadence: float, pressure: float) -> float:
	return MatchCadenceSheet.receipt_wait(cadence, pressure)


static func pass_margin_for(pressure: float, final_third: bool, kind: String) -> float:
	return MatchCadenceSheet.pass_margin_for(pressure, final_third, kind)


func decision_eta(p: Variant) -> float:
	var cd: float = super.decision_eta(p)
	var pressure: float = e.pressure_on(p)
	if receipt_at.has(p.id) and pressure >= PRESSURE_RELEASE:
		var cap: float = RECEIPT_HOLD_CAP if pressure >= HARD_PRESSURE_RELEASE else SINGLE_HOLD_CAP
		cd = minf(cd, float(receipt_at[p.id]) + cap - e.clock)
	return cd


func hold_after_receive(p: Variant) -> void:
	var pressure: float = e.pressure_on(p)
	var cadence: float = _cadence(p, pressure)
	MatchCadenceSheet.hold_into(decide_cd, receipt_at, e.clock, int(p.id), cadence,
		pressure)
