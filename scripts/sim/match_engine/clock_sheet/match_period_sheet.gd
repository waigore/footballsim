class_name MatchPeriodSheet
extends RefCounted


static func close(engine: MatchEngine) -> void:
	if engine.half == 1:
		engine._end_first_half()
	elif engine.half == 2:
		engine._second_half_over()
	else:
		engine._tick_extra_time_period()
