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


func _pass_margin(pressure: float, final_third: bool, kind: String) -> float:
	return pass_margin_for(pressure, final_third, kind)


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
