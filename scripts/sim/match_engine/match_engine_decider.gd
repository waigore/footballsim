extends "res://scripts/sim/match_engine/match_engine_shootout.gd"


const ET_FIRST_END := 6300.0
const ET_SECOND_END := 7200.0


var extra_time_allowed: bool:
	get:
		return decider.extra_time_allowed
	set(value):
		decider.extra_time_allowed = value

var regulation_score: Array:
	get:
		return decider.regulation_score
	set(value):
		decider.regulation_score = value


func _second_half_over() -> void:
	if abandoned:
		_end_match()
		return
	var next := MatchDeciderSheet.second_half_decision(requires_winner, extra_time_allowed, score)
	if next == "extra_time":
		MatchExtraTimeSheet.enter_break(self)
	elif next == "shootout":
		_begin_shootout()
	else:
		_end_match()

func resume_after_break() -> void:
	if phase != "et_break" or abandoned:
		return
	if half == 2:
		MatchExtraTimeSheet.enter_first_period(self)
	elif half == 3:
		MatchExtraTimeSheet.enter_second_period(self)

func _begin_extra_time() -> void:
	MatchExtraTimeSheet.enter_first_period(self)

func _begin_extra_time_second() -> void:
	MatchExtraTimeSheet.enter_second_period(self)

func _tick_extra_time_period() -> void:
	if half == 3:
		if clock >= ET_FIRST_END + float(added[2]):
			if _period_holds_open():
				_arm_period_extension()
				return
			_close_first_extra_time()
		return
	if half == 4 and clock >= ET_SECOND_END + float(added[3]):
		if _period_holds_open():
			_arm_period_extension()
			return
		_close_second_extra_time()


func _close_first_extra_time() -> void:
	phase = "et_break"
	half_break_timer = 3.0
	_emit("extra_time_break", _narrate("extra_time_break", {}, 0), -1, null)
	if manager != null:
		manager.on_extra_time_break()
	blackout()
	MatchPhaseConstraints.audit("et_break", self)


func _close_second_extra_time() -> void:
	if MatchDeciderSheet.extra_time_decision(score) == "shootout":
		_begin_shootout()
	else:
		_end_match()


func _full_time_text() -> String:
	if not shootout.is_empty():
		return _narrate("full_time_pens", {"a_short": _short(0), "a_score": int(score[0]),
			"b_short": _short(1), "b_score": int(score[1]),
			"pens_a": int(shootout_score[0]), "pens_b": int(shootout_score[1])}, 0)
	return super()


func extra_time_played() -> bool:
	return decider.extra_time_played(half)


func extra_time_goals() -> Array:
	return decider.extra_time_goals(score)


func winner_club() -> String:
	if winner < 0 or winner > 1:
		return ""
	return str(teams[winner]["id"])


func decider_result() -> MatchDeciderSheet:
	var result := MatchDeciderSheet.new()
	result.requires_winner = requires_winner
	result.extra_time_allowed = extra_time_allowed
	result.regulation_score = regulation_score.duplicate()
	result.et_grant_done = et_grant_done
	result.half = half
	result.score = [int(score[0]), int(score[1])]
	result.winner = winner
	result.team_ids = [str(teams[0]["id"]), str(teams[1]["id"])]
	result.abandoned = bool(abandoned)
	result.abandon_reason = str(abandon_reason)
	result.players = players
	result.shootout = shootout.duplicate(true)
	result.shootout_score = shootout_score.duplicate()
	result.shootout_timer = shootout_timer
	result.shootout_ids = shootout_ids.duplicate(true)
	result.shootout_limit = shootout_limit
	result.shootout_done = shootout_done
	return result


func to_dict() -> Dictionary:
	var d: Dictionary = super()
	d.merge(decider.snapshot(), true)
	return d

func from_dict(d: Dictionary) -> void:
	super(d)
	decider.restore(d)
