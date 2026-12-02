class_name GoalIntent
extends RefCounted


const DELIVER_REACH := 30.0
const DELIVER_REACH_LATE := 38.0
const FINISH_REACH := 18.0
const FINISH_REACH_LATE := 22.0

var e = null
var team := 0

var assister = null
var striker = null

var start_clock := 0.0
var deadline := 0.0

var delivered := false
var strike_clock := -1.0
var states: Array = []
var escalations := 0


func _init(engine: MatchEngine, attacking_team: int, assist: Variant, score: Variant, lead: float) -> void:
	e = engine
	team = attacking_team
	assister = assist
	striker = score
	start_clock = e.clock
	deadline = e.clock + lead
	delivered = assister == null or striker == null


func late() -> bool:
	return e.clock >= deadline


func _dir() -> int:
	return int(e.teams[team]["dir"])


func _goal_dist(pos: Vector2) -> float:
	return pos.distance_to(e.target_goal_pos(team))


func _final_third(pos: Vector2) -> bool:
	return e.attacking_x(team, pos) > e.L * 0.66


func state_now() -> String:
	var carrier = e.ball_owner()
	if striker != null and carrier != null and carrier.id == striker.id:
		var reach := FINISH_REACH_LATE if late() else FINISH_REACH
		if _goal_dist(striker.pos) < reach:
			return "finish"
	if assister != null and carrier != null and carrier.id == assister.id:
		var reach := DELIVER_REACH_LATE if late() else DELIVER_REACH
		if _final_third(assister.pos) and _goal_dist(assister.pos) <= reach:
			return "deliver"
	if e.attacking_x(team, e.ball.pos) > e.L * 0.5:
		return "advance"
	return "build"


func decide(p: Variant) -> bool:
	if p == null or p.team != team:
		return false
	var carrier = e.ball_owner()
	if carrier == null or carrier.id != p.id:
		return false
	var state := state_now()
	if not states.has(state):
		states.append(state)
	if striker == null:
		return false
	if p.id == striker.id:
		return _as_striker(p)
	if assister != null and p.id == assister.id:
		return _as_assister(p)
	return _as_helper(p)


func _as_striker(p: Variant) -> bool:
	var reach := FINISH_REACH_LATE if late() else FINISH_REACH
	if delivered and (_goal_dist(p.pos) <= reach or late()):
		var z: float = 0.7 if _goal_dist(p.pos) > 12.0 else 0.45
		if assister != null and assister.id != p.id:
			e.ball.assist_id = assister.id
			e.ball.assist_time = e.clock
		e.shoot_ball(p, 0.0, z, 1.0, "shot", true)
		strike_clock = e.clock
		return true
	if not delivered and assister != null and assister.id != p.id:
		e.pass_ball(p, assister.pos, false, assister, "pass", false)
		escalations += 1
		return true
	_drive(p)
	return true


func _as_assister(p: Variant) -> bool:
	if delivered:
		_drive(p)
		return true
	var reach := DELIVER_REACH_LATE if late() else DELIVER_REACH
	if (_final_third(p.pos) and _goal_dist(p.pos) <= reach) or late():
		var lofted: bool = late() and p.pos.distance_to(striker.pos) > 22.0
		var kind: String = "through" if late() else "pass"
		e.pass_ball(p, striker.pos + striker.vel * 0.25, lofted, striker, kind, false)
		delivered = true
		return true
	_drive(p)
	return true


func _as_helper(p: Variant) -> bool:
	var target = striker if delivered else (assister if assister != null else striker)
	if target != null and target.id != p.id:
		e.pass_ball(p, target.pos + target.vel * 0.25, false, target, "pass", false)
		return true
	_drive(p)
	return true


func _drive(p: Variant) -> void:
	var goal: Vector2 = e.target_goal_pos(team)
	var dirv: Vector2 = (goal - p.pos).normalized()
	p.target = p.pos + dirv * 8.0
	p.speed_scale = 1.0
	p.state = "dribble"


func block() -> Dictionary:
	return {
		"states": states.duplicate(),
		"delivered": delivered,
		"deadline": snappedf(deadline - start_clock, 0.01),
		"late": late(),
		"escalations": escalations,
		"strike_tick": strike_clock,
	}
