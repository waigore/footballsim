class_name MatchHalfTimeSheet
extends RefCounted


const FIRST_BREAK_TIMER := 4.0
const RETURN_STAMINA := MatchStaminaSheet.HALF_TIME_RETURN


static func enter_first_break(engine: MatchEngine) -> void:
	engine._reset_duel()
	engine.phase = "half_time"
	engine.half_break_timer = FIRST_BREAK_TIMER
	engine._emit("half_time", engine._narrate("half_time", {"a_short": engine.teams[0]["data"]["short"], "a_score": engine.score[0], "b_short": engine.teams[1]["data"]["short"], "b_score": engine.score[1]}), -1, null)
	engine.manager.on_half_time()
	engine.blackout()
	MatchPhaseConstraints.audit("half_time", engine)
	PassVolumeConstraints.audit(engine, "half_time")


static func ready_for_second_half(engine: MatchEngine) -> bool:
	return engine.phase == "half_time"


static func enter_second_half(engine: MatchEngine) -> void:
	engine.second_half_jitter = MatchClockSheet.board_jitter(engine.rng, 2)
	engine.added[1] = -1.0
	engine.stoppage_events = 0
	engine.injury_timer = 45.0
	for p in engine.players:
		p.stamina = MatchStaminaSheet.half_time_recover(p.stamina)
	engine.half = 2
	engine.phase = "restart"
	engine._reset_period_tracking()
	engine.setup_kickoff(1 - engine.kickoff_team, true)
	engine.manager.on_second_half()
