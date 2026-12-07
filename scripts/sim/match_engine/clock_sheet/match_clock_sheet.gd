class_name MatchClockSheet
extends RefCounted


static func board_jitter(rng: RandomNumberGenerator, half: int) -> float:
	if half == 1:
		return rng.randf_range(0.0, AddedTimeConstraints.FIRST_RAND)
	return rng.randf_range(0.0, AddedTimeConstraints.SECOND_RAND)


static func board(half: int, count: int, jitter: float) -> float:
	return AddedTimeConstraints.board_of(half, count, jitter)


static func audit(half: int, count: int, jitter: float, announced: float, enabled: bool) -> void:
	if not enabled:
		return
	AddedTimeConstraints.audit("board",
		{"half": half, "count": count, "random": jitter, "added": announced})
