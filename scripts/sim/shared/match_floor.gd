class_name MatchFloor
extends RefCounted


const MIN_PLAYERS := 7
const AWARD_GOALS := 3

const REASON_SIDE := "forfeit"
const REASON_BOTH := "void"


static func is_short(count: int) -> bool:
	return count < MIN_PLAYERS


static func any_short(home: int, away: int) -> bool:
	return is_short(home) or is_short(away)


static func both_short(home: int, away: int) -> bool:
	return is_short(home) and is_short(away)


static func offender(on_pitch: Array) -> int:
	var home := int(on_pitch[0])
	var away := int(on_pitch[1])
	if is_short(home) and not is_short(away):
		return 0
	if is_short(away) and not is_short(home):
		return 1
	return -1


static func reason(on_pitch: Array) -> String:
	if offender(on_pitch) >= 0:
		return REASON_SIDE
	if both_short(int(on_pitch[0]), int(on_pitch[1])):
		return REASON_BOTH
	return ""


static func award(live: Array, offender_side: int) -> Array:
	var other := 1 - offender_side
	var from := int(live[other])
	var against := int(live[offender_side])
	if from - against > AWARD_GOALS:
		return [int(live[0]), int(live[1])]
	var out: Array = [0, 0]
	out[other] = AWARD_GOALS
	return out


static func void_score() -> Array:
	return [0, 0]


static func label(reason_kind: String) -> String:
	if reason_kind == REASON_SIDE:
		return "FORFEIT · TOO FEW PLAYERS"
	if reason_kind == REASON_BOTH:
		return "VOID · BOTH SIDES SHORT"
	return ""
