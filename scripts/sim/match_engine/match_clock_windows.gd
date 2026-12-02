class_name MatchClockWindows
extends RefCounted


const FIRST_END := 2700.0
const SECOND_END := 5400.0


static func regulation_end(half: int) -> float:
	if half == 1:
		return FIRST_END
	if half == 2:
		return SECOND_END
	return 0.0


static func board_due(half: int, clock: float, added: float) -> bool:
	var end := regulation_end(half)
	if end <= 0.0 or added >= 0.0:
		return false
	return clock >= end


static func end_due(half: int, clock: float, added: float) -> bool:
	var end := regulation_end(half)
	if end <= 0.0:
		return false
	return clock >= end + maxf(added, 0.0)
