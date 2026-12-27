class_name MatchPhaseRestartChecks
extends RefCounted


const FIELD_L := 105.0
const FIELD_W := 68.0
const FIELD_CENTER := Vector2(52.5, 34.0)
const PENALTY_D := 11.0
const SIX_YARD_X := 5.5

const RESTART_KINDS := ["kickoff", "throw_in", "corner", "goal_kick", "free_kick", "penalty"]
const THROW_IN_STANDOFF := 2.0


static func audit(scope: String, engine: MatchEngine) -> Array:
	if scope != "restart":
		return []
	var restart: Dictionary = engine.restart
	var pos: Vector2 = restart.get("pos", Vector2.ZERO)
	var team := int(restart.get("team", -1))
	var kind := str(restart.get("type", ""))
	var found := positions(kind, team, pos, int(engine.ball.last_touch_team),
		opponent_distances(engine, pos, team))
	found.append_array(MatchRestartChecks.taker_checks(kind, team,
		MatchRestartChecks.taker_facts(engine, restart)))
	found.append_array(MatchRestartChecks.ring_checks(kind,
		MatchRestartChecks.ring_gaps(engine, pos, team)))
	found.append_array(MatchRestartChecks.box_checks(kind, box_facts(engine, team)))
	found.append_array(MatchRestartChecks.team_standoff_checks(kind,
		MatchRestartChecks.team_gaps(engine, restart)))
	found.append_array(MatchRestartChecks.wait_checks(kind, restart))
	found.append_array(MatchRestartChecks.hold_checks(kind,
		MatchRestartChecks.hold_facts(engine, restart)))
	found.append_array(out_checks(kind, team, pos, restart,
		out_defender_line(engine, restart)))
	found.append_array(MatchPhaseOutConstraints.placement(engine))
	return found


static func step_checks(restart: Dictionary) -> Array:
	var kind := str(restart.get("type", ""))
	var team := int(restart.get("team", -1))
	var pos: Vector2 = restart.get("pos", FIELD_CENTER)
	var found := positions(kind, team, pos, int(restart.get("last_touch", -1)),
		restart.get("opponents", []))
	found.append_array(MatchRestartChecks.taker_checks(kind, team, restart))
	found.append_array(MatchRestartChecks.ring_checks(kind, restart.get("gaps", [])))
	found.append_array(MatchRestartChecks.box_checks(kind, restart.get("box", [])))
	found.append_array(MatchRestartChecks.team_standoff_checks(kind,
		restart.get("team_gaps", [])))
	found.append_array(MatchRestartChecks.wait_checks(kind, restart))
	found.append_array(MatchRestartChecks.kick_checks(kind, restart))
	if restart.has("hold"):
		found.append_array(MatchRestartChecks.hold_checks(kind, restart["hold"]))
	found.append_array(out_checks(kind, team, pos, restart))
	return found


static func out_checks(kind: String, team: int, pos: Vector2, restart: Dictionary,
		defender_line: float = -1.0) -> Array:
	var out: Variant = restart.get("out", {})
	if not out is Dictionary or (out as Dictionary).is_empty():
		return []
	return MatchPhaseOutConstraints.restart_checks(kind, team, pos, out as Dictionary,
		defender_line)


static func out_defender_line(engine: MatchEngine, restart: Dictionary) -> float:
	var out: Variant = restart.get("out", {})
	if not out is Dictionary or (out as Dictionary).is_empty():
		return -1.0
	var facts: Dictionary = out
	if str(facts.get("line", "")) != "goal_line":
		return -1.0
	var defender := int(facts.get("defender", -1))
	if defender < 0 or defender > 1:
		return -1.0
	return engine.own_goal_pos(defender).x


static func opponent_distances(engine: MatchEngine, pos: Vector2, team: int) -> Array:
	var out: Array = []
	for q in engine.players:
		if q.team == team or q.sent_off:
			continue
		out.append(q.pos.distance_to(pos))
	return out


static func box_facts(engine: MatchEngine, team: int) -> Array:
	var own_x: float = engine.own_goal_pos(team).x
	var out: Array = []
	for q in engine.players:
		if q.team == team or q.sent_off:
			continue
		out.append({"inside": MatchRestartGeometry.box_inside(q.pos, own_x)})
	return out


static func positions(kind: String, team: int, pos: Vector2, last_touch: int,
		opponents: Array = []) -> Array:
	var found: Array = []
	if not RESTART_KINDS.has(kind):
		found.append(_breach("restart kind %s is not one of the six" % kind))
	if team != 0 and team != 1:
		found.append(_breach("restart team %d is not a side" % team))
	match kind:
		"throw_in":
			_throw_in(found, team, pos, last_touch, opponents)
		"corner":
			_corner(found, team, pos, last_touch)
		"goal_kick":
			_goal_kick(found, team, pos, last_touch)
		"penalty":
			_penalty(found, pos)
		"kickoff":
			if pos.distance_to(FIELD_CENTER) > 0.01:
				found.append(_breach("a kickoff was not at the centre"))
	return found


static func _throw_in(found: Array, team: int, pos: Vector2, last_touch: int,
		opponents: Array) -> void:
	if absf(pos.y) > 0.01 and absf(pos.y - FIELD_W) > 0.01:
		found.append(_breach("a throw-in was not on a touchline"))
	if last_touch >= 0 and team != 1 - last_touch:
		found.append(_breach("a throw-in went to side %d, last touch side %d"
			% [team, last_touch]))
	for raw in opponents:
		var gap := float(raw)
		if gap < THROW_IN_STANDOFF - 0.001:
			found.append(MatchPhaseConstraints.breach(MatchPhaseConstraints.ID_STANDOFF,
				"an opponent stood %.2f m from the throw-in spot" % gap))
			break


static func _corner(found: Array, team: int, pos: Vector2, last_touch: int) -> void:
	if absf(pos.x) > 0.01 and absf(pos.x - FIELD_L) > 0.01:
		found.append(_breach("a corner was not on a goal line"))
	if absf(pos.y) > 0.01 and absf(pos.y - FIELD_W) > 0.01:
		found.append(_breach("a corner was not at a corner flag"))
	if last_touch >= 0 and team != 1 - last_touch:
		found.append(_breach("a corner went to side %d, last touch side %d"
			% [team, last_touch]))


static func _goal_kick(found: Array, team: int, pos: Vector2, last_touch: int) -> void:
	if absf(pos.x - SIX_YARD_X) > 0.01 and absf(pos.x - (FIELD_L - SIX_YARD_X)) > 0.01:
		found.append(_breach("a goal kick was not in the six-yard box"))
	if absf(pos.y - FIELD_W * 0.5) > 0.01:
		found.append(_breach("a goal kick was not central"))
	if last_touch >= 0 and team != 1 - last_touch:
		found.append(_breach("a goal kick went to side %d, last touch side %d"
			% [team, last_touch]))


static func _penalty(found: Array, pos: Vector2) -> void:
	if absf(pos.x - PENALTY_D) > 0.01 and absf(pos.x - (FIELD_L - PENALTY_D)) > 0.01:
		found.append(_breach("a penalty was not on the spot"))
	if absf(pos.y - FIELD_W * 0.5) > 0.01:
		found.append(_breach("a penalty was not central"))


static func _breach(detail: String) -> Dictionary:
	return MatchPhaseConstraints.breach(MatchPhaseConstraints.ID_RESTART, detail)
