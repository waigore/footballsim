class_name LineupSeating
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["kickoff", "reseat", "sub", "stand_in"]
const DOMAIN := "lineup"
const ID := "C-LINEUP-07"

static var enabled := false
static var assert_on_breach := false


static func audit(scope: String, engine: MatchEngine, team: int = -1) -> Dictionary:
	if not enabled:
		return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
			"deferred": 0, "total": 0, "scope": scope}
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	match scope:
		"kickoff":
			found.append_array(_kickoff(engine))
		_:
			found.append_array(_live(engine, scope, team))
	return finish_log(DOMAIN, scope, found, assert_on_breach)


static func live_formation(engine: MatchEngine, t: int) -> String:
	if engine.manager != null:
		var live: String = str(engine.manager.tactics[t].formation)
		if TeamData.is_catalogue(live):
			return live
	return str(engine.teams[t]["data"].get("formation", TeamData.DEFAULT_FORMATION))


static func _side(engine: MatchEngine, t: int) -> Array:
	var out: Array = []
	for q in engine.players:
		if q.team == t and not q.sent_off:
			out.append(q)
	return out


static func _keeper_of(side: Array):
	for q in side:
		if q.is_gk:
			return q
	return null


static func _kickoff(engine: MatchEngine) -> Array:
	var found: Array = []
	for t in range(2):
		var side: Array = _side(engine, t)
		var n := side.size()
		if n < MatchFloor.MIN_PLAYERS or n > 11:
			continue
		var formation: String = str(engine.teams[t]["data"].get("formation",
			TeamData.DEFAULT_FORMATION))
		found.append_array(_seats(side, n, formation, "%s kick-off" %
			str(engine.teams[t]["data"].get("short", "")), true))
	return found


static func _live(engine: MatchEngine, scope: String, team: int) -> Array:
	var found: Array = []
	for t in range(2):
		var side: Array = _side(engine, t)
		var formation := live_formation(engine, t)
		var contiguous := scope == "reseat" and t == team
		found.append_array(_seats(side, 11, formation,
			"%s after %s" % [str(engine.teams[t]["data"].get("short", "")), scope],
			contiguous))
	return found


static func _seats(side: Array, bound: int, formation: String, where: String,
		contiguous: bool) -> Array:
	var found: Array = []
	var seen := {}
	var bases := {}
	var catalogue := TeamData.is_catalogue(formation)
	for q in side:
		var shirt := int(q.shirt)
		if shirt < 1 or shirt > bound or seen.has(shirt):
			found.append(breach(ID, "%s: shirt %d is off the 1..%d board" % [where,
				shirt, bound]))
			continue
		seen[shirt] = true
		if catalogue:
			var want: Vector2 = TeamData.slot_at(formation, shirt - 1)
			if q.base != want:
				found.append(breach(ID, "%s: shirt %d does not stand in his own slot"
					% [where, shirt]))
		if bases.has(q.base):
			found.append(breach(ID, "%s: two players share one spot" % where))
		bases[q.base] = true
	if seen.size() != side.size():
		found.append(breach(ID, "%s: %d players fill %d shirts"
			% [where, seen.size(), side.size()]))
	if contiguous:
		for shirt in range(1, side.size() + 1):
			if not seen.has(shirt):
				found.append(breach(ID, "%s: shirt %d is empty though the shape holds %d"
					% [where, shirt, side.size()]))
	var keeper = _keeper_of(side)
	if keeper != null and int(keeper.shirt) != 1:
		found.append(breach(ID, "%s: the keeper is not in shirt 1" % where))
	return found
