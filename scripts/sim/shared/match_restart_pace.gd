class_name MatchRestartPace
extends RefCounted


const HOLD_MAX := 4.5
const LATE_CLOCK := 4200.0
const WASTE_ANNOUNCE := 0.25
const SIGNIFICANT_WAIT := 2.4
const SIGNIFICANT_KINDS := ["throw_in", "goal_kick", "corner", "free_kick"]
const WAITS := {
	"kickoff": 1.6, "throw_in": 1.5, "goal_kick": 2.4,
	"corner": 3.2, "free_kick": 2.8, "penalty": 3.6,
}
const HOLD_KIND := {
	"kickoff": 0.0, "throw_in": 0.35, "goal_kick": 0.7,
	"corner": 1.2, "free_kick": 1.0, "penalty": 0.0,
}


static func wait_for(kind: String) -> float:
	return float(WAITS.get(kind, 2.2))


static func hold_kind(kind: String) -> float:
	return float(HOLD_KIND.get(kind, 1.0))


static func hold_scale(margin: int, wasting: float) -> float:
	if margin < 0:
		return 0.5
	if margin > 0:
		return 1.6 + clampf(wasting, 0.0, 1.0) * 0.9
	return 1.0


static func hold_value(read_value: float, kind: String, clock: float, margin: int,
		wasting: float, limit: float) -> float:
	var want: float = (0.8 + read_value * 2.8) * hold_kind(kind)
	if clock > LATE_CLOCK:
		want *= hold_scale(margin, wasting)
	return clampf(minf(want, limit - clock - 1.5), 0.0, HOLD_MAX)


static func _board(value: Variant, clock: float, end: float) -> float:
	var amount := float(value)
	if amount >= 0.0:
		return amount
	return 99999.0 if clock < end else 0.0


static func period_limit(half: int, added: Array, clock: float) -> float:
	match half:
		1:
			return 2700.0 + _board(added[0], clock, 2700.0)
		2:
			return 5400.0 + _board(added[1], clock, 5400.0)
		3:
			return 6300.0 + float(added[2])
	return 7200.0 + float(added[3])


static func deliberate_hold(eng: Variant, restart: Dictionary, taker: Variant) -> bool:
	var kind: String = str(restart.get("type", ""))
	if kind == "kickoff" or kind == "penalty":
		return false
	if taker == null or taker.sent_off:
		return false
	var team := int(restart.get("team", -1))
	if team != 0 and team != 1:
		return false
	if float(eng.clock) <= LATE_CLOCK:
		return false
	var margin: int = int(eng.score[team]) - int(eng.score[1 - team])
	if margin <= 0:
		return false
	return float(eng.style_of(team)["time_wasting"]) > WASTE_ANNOUNCE


static func deliberate_floor(clock: float, margin: int, wasting: float, patience: float,
		limit: float, kind: String) -> float:
	if kind == "kickoff" or kind == "penalty":
		return 0.0
	if clock <= LATE_CLOCK or margin <= 0 or wasting <= WASTE_ANNOUNCE:
		return 0.0
	if patience <= 0.0:
		return 0.0
	return clampf(patience * wasting, 0.0, minf(HOLD_MAX, maxf(0.0, limit - clock - 1.5)))


static func earns_significant_restart(half: int, added: Array, kind: String, wait: float,
		already_credited: bool) -> bool:
	if already_credited:
		return false
	if not SIGNIFICANT_KINDS.has(kind):
		return false
	if half != 1 and half != 2:
		return false
	if float(added[half - 1]) >= 0.0:
		return false
	return wait >= SIGNIFICANT_WAIT - 0.0001
