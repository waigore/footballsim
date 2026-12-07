class_name MatchExtraTimeSheet
extends RefCounted


const BREAK_TIMER := 3.0
const FIRST_BOARD_MIN := 20.0
const FIRST_BOARD_SPAN := 40.0
const SECOND_BOARD_MIN := 15.0
const SECOND_BOARD_SPAN := 35.0
const RETURN_STAMINA := 0.03


static func enter_break(engine: MatchEngine) -> void:
	engine.phase = "et_break"
	engine.half_break_timer = BREAK_TIMER
	engine._emit("extra_time", engine._narrate("extra_time", {"a_short": engine._short(0), "b_short": engine._short(1)}), -1, null)
	if engine.manager != null:
		engine.manager.on_extra_time_break()
	engine.blackout()
	MatchPhaseConstraints.audit("et_break", engine)


static func enter_first_period(engine: MatchEngine) -> void:
	engine.regulation_score = [int(engine.score[0]), int(engine.score[1])]
	engine._grant_extra_time_bench()
	engine.added[2] = FIRST_BOARD_MIN + engine.rng.randf_range(0.0, FIRST_BOARD_SPAN)
	engine.stoppage_events = 0
	engine._reset_period_tracking()
	for p in engine.players:
		p.stamina = minf(1.0, p.stamina + RETURN_STAMINA)
	engine.half = 3
	engine.phase = "restart"
	engine.setup_kickoff(1 - engine.kickoff_team, true)
	engine._emit("extra_time_start", engine._narrate("extra_time_start", {"a_short": engine._short(0), "b_short": engine._short(1)}), -1, null)


static func enter_second_period(engine: MatchEngine) -> void:
	engine.added[3] = SECOND_BOARD_MIN + engine.rng.randf_range(0.0, SECOND_BOARD_SPAN)
	engine.stoppage_events = 0
	engine.injury_timer = 30.0
	engine._reset_period_tracking()
	for p in engine.players:
		p.stamina = minf(1.0, p.stamina + RETURN_STAMINA)
	engine.half = 4
	engine.phase = "restart"
	engine.setup_kickoff(1 - engine.kickoff_team, true)
	engine._emit("extra_time_second", engine._narrate("extra_time_second", {"a_short": engine._short(0), "b_short": engine._short(1)}), -1, null)
