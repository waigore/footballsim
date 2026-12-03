extends "res://scripts/sim/match_engine/match_engine_shootout.gd"


const ET_FIRST_END := 6300.0
const ET_SECOND_END := 7200.0


var extra_time_allowed := true
var regulation_score: Array = [0, 0]


func _second_half_over() -> void:
	if abandoned:
		_end_match()
		return
	if requires_winner and int(score[0]) == int(score[1]):
		if extra_time_allowed:
			phase = "et_break"
			half_break_timer = 3.0
			_emit("extra_time", _narrate("extra_time", {"a_short": _short(0), "b_short": _short(1)}), -1, null)
			if manager != null:
				manager.on_extra_time_break()
			blackout()
			MatchPhaseConstraints.audit("et_break", self)
			return
		_begin_shootout()
		return
	_end_match()

func resume_after_break() -> void:
	if phase != "et_break" or abandoned:
		return
	if half == 2:
		_begin_extra_time()
	elif half == 3:
		_begin_extra_time_second()

func _begin_extra_time() -> void:
	regulation_score = [int(score[0]), int(score[1])]
	_grant_extra_time_bench()
	added[2] = 20.0 + rng.randf_range(0.0, 40.0)
	stoppage_events = 0
	_reset_period_tracking()
	for p in players:
		p.stamina = minf(1.0, p.stamina + 0.03)
	half = 3
	phase = "restart"
	setup_kickoff(1 - kickoff_team, true)
	_emit("extra_time_start", _narrate("extra_time_start", {"a_short": _short(0), "b_short": _short(1)}), -1, null)

func _begin_extra_time_second() -> void:
	added[3] = 15.0 + rng.randf_range(0.0, 35.0)
	stoppage_events = 0
	injury_timer = 30.0
	_reset_period_tracking()
	for p in players:
		p.stamina = minf(1.0, p.stamina + 0.03)
	half = 4
	phase = "restart"
	setup_kickoff(1 - kickoff_team, true)
	_emit("extra_time_second", _narrate("extra_time_second", {"a_short": _short(0), "b_short": _short(1)}), -1, null)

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
	if int(score[0]) == int(score[1]):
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
	return bool(et_grant_done) or half >= 3


func extra_time_goals() -> Array:
	if not et_grant_done:
		return [0, 0]
	return [maxi(int(score[0]) - int(regulation_score[0]), 0),
		maxi(int(score[1]) - int(regulation_score[1]), 0)]


func winner_club() -> String:
	if winner < 0 or winner > 1:
		return ""
	return str(teams[winner]["id"])


func to_dict() -> Dictionary:
	var d: Dictionary = super()
	d["requires_winner"] = requires_winner
	d["extra_time_allowed"] = extra_time_allowed
	d["regulation_score"] = regulation_score.duplicate()
	d["winner"] = winner
	return d

func from_dict(d: Dictionary) -> void:
	super(d)
	requires_winner = bool(d.get("requires_winner", false))
	extra_time_allowed = bool(d.get("extra_time_allowed", true))
	regulation_score = d.get("regulation_score", [0, 0]).duplicate()
	winner = int(d.get("winner", -1))
