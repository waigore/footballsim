class_name MatchRestartChecks
extends RefCounted


const ID_TAKER := "C-PHASE-22"
const ID_RING := "C-PHASE-23"
const ID_KICK := "C-PHASE-24"
const ID_WAIT := "C-PHASE-25"
const ID_HOLD := "C-PHASE-26"
const ID_BOX := "C-PHASE-34"
const ID_TEAM_STANDOFF := "C-PHASE-35"
const RING := 9.15
const FIELD_W := 68.0
const TEAM_STANDOFF := 3.0
const TEAM_KINDS := ["throw_in", "goal_kick", "corner", "free_kick"]
const TAKER_KINDS := ["throw_in", "corner", "free_kick"]
const WAITS := {
	"kickoff": 1.6, "throw_in": 1.5, "goal_kick": 2.4,
	"corner": 3.2, "free_kick": 2.8, "penalty": 3.6,
}


static func taker_facts(eng: MatchEngine, restart: Dictionary) -> Dictionary:
	var pos: Vector2 = restart.get("pos", Vector2.ZERO)
	var team := int(restart.get("team", -1))
	var taker = eng.by_id.get(int(restart.get("taker", -1)), null)
	var row := {}
	if taker != null:
		row = {"id": taker.id, "team": taker.team, "gk": taker.is_gk,
			"sent_off": taker.sent_off, "number": taker.number, "dist": taker.pos.distance_to(pos)}
	var outfield: Array = []
	for q in eng.players:
		if q.team != team or q.sent_off or q.is_gk:
			continue
		outfield.append({"id": q.id, "number": q.number, "dist": q.pos.distance_to(pos)})
	return {"taker": row, "outfield": outfield, "fresh": bool(restart.get("fresh", false))}


static func ring_gaps(eng: MatchEngine, pos: Vector2, team: int) -> Array:
	var out: Array = []
	for q in eng.players:
		if q.team == team or q.sent_off:
			continue
		out.append({"gap": q.pos.distance_to(pos), "x": q.pos.x, "y": q.pos.y,
			"own_x": eng.own_goal_pos(q.team).x})
	return out


static func hold_facts(eng: MatchEngine, restart: Dictionary) -> Dictionary:
	var team := int(restart.get("team", -1))
	var taker = eng.by_id.get(int(restart.get("taker", -1)), null)
	var clock := float(eng.clock)
	var margin: int = int(eng.score[team]) - int(eng.score[1 - team])
	var wasting := float(eng.style_of(team)["time_wasting"])
	var limit: float = MatchRestarts.period_limit(eng.half, eng.added, clock)
	var value := float(restart.get("patience", 0.0))
	return {"clock": clock, "margin": margin, "wasting": wasting,
		"read": MatchRestarts.read(eng, taker) if taker != null else 0.0,
		"limit": limit, "taker": taker != null, "value": value,
		"floor": MatchRestarts.deliberate_floor(clock, margin, wasting, value, limit,
			str(restart.get("type", "")))}


static func taker_checks(kind: String, team: int, facts: Dictionary) -> Array:
	if not TAKER_KINDS.has(kind) and kind != "goal_kick" and kind != "penalty":
		return []
	if not facts.has("taker"):
		return []
	var taker: Dictionary = facts.get("taker", {})
	if taker.is_empty():
		return [_breach(ID_TAKER, "the %s has no taker on the pitch" % kind)]
	if bool(taker.get("sent_off", false)):
		return [_breach(ID_TAKER, "the %s taker had been sent off" % kind)]
	if int(taker.get("team", -1)) != team:
		return [_breach(ID_TAKER, "the %s taker plays for the other side" % kind)]
	if kind == "goal_kick":
		if not bool(taker.get("gk", false)):
			return [_breach(ID_TAKER, "an outfield player took a goal kick")]
		return []
	if kind == "penalty" or not bool(facts.get("fresh", false)):
		return []
	if bool(taker.get("gk", false)):
		return [_breach(ID_TAKER, "the keeper took a %s" % kind)]
	var best := _closest(facts.get("outfield", []))
	if best.is_empty() or int(best.get("id", -1)) != int(taker.get("id", -2)):
		return [_breach(ID_TAKER, "the %s did not go to the nearest outfield teammate" % kind)]
	return []


static func _closest(rows: Array) -> Dictionary:
	var best := {}
	var bd := 1e9
	for raw in rows:
		var row: Dictionary = raw
		var d := float(row.get("dist", 1e9))
		if d < bd - 0.0001 or (absf(d - bd) <= 0.0001 and not best.is_empty()
				and int(row.get("number", 0)) < int(best.get("number", 0))):
			best = row
			bd = d
	return best


static func ring_checks(kind: String, gaps: Array) -> Array:
	if kind != "corner" and kind != "free_kick":
		return []
	for raw in gaps:
		var row: Dictionary = raw
		var gap := float(row.get("gap", 0.0))
		if gap >= RING - 0.001:
			continue
		if kind == "free_kick" and goal_line_stand(row):
			continue
		return [_breach(ID_RING, "an opponent stood %.2f m from the %s spot" % [gap, kind])]
	return []


static func goal_line_stand(row: Dictionary) -> bool:
	var own_x := float(row.get("own_x", -1.0))
	if absf(float(row.get("x", 0.0)) - own_x) > 0.05:
		return false
	return absf(float(row.get("y", 0.0)) - FIELD_W * 0.5) <= 3.66 + 0.05


static func box_checks(kind: String, rows: Array) -> Array:
	if kind != "goal_kick":
		return []
	for raw in rows:
		var row: Dictionary = raw
		if bool(row.get("inside", false)):
			return [_breach(ID_BOX, "an opponent stood inside the penalty area at the goal kick")]
	return []


static func team_gaps(eng: MatchEngine, restart: Dictionary) -> Array:
	var pos: Vector2 = restart.get("pos", Vector2.ZERO)
	var team := int(restart.get("team", -1))
	var taker_id := int(restart.get("taker", -1))
	var exempt: Array = restart.get("corner_runners", [])
	var out: Array = []
	for q in eng.players:
		if q.team != team or q.sent_off:
			continue
		if q.id == taker_id or exempt.has(q.id):
			continue
		out.append({"gap": q.pos.distance_to(pos), "id": q.id})
	return out


static func team_standoff_checks(kind: String, gaps: Array) -> Array:
	if not TEAM_KINDS.has(kind):
		return []
	for raw in gaps:
		var row: Dictionary = raw
		var gap := float(row.get("gap", 0.0))
		if gap < TEAM_STANDOFF - 0.001:
			return [_breach(ID_TEAM_STANDOFF,
				"a teammate stood %.2f m from the %s spot" % [gap, kind])]
	return []


static func wait_checks(kind: String, restart: Dictionary) -> Array:
	if not WAITS.has(kind) or not restart.has("base_delay"):
		return []
	var want: float = float(WAITS[kind])
	var base := float(restart.get("base_delay", -1.0))
	var found: Array = []
	if absf(base - want) > 0.001:
		found.append(_breach(ID_WAIT, "a %s waited %.2f s, not %.1f s" % [kind, base, want]))
	if float(restart.get("timer", 0.0)) > base + 0.001:
		found.append(_breach(ID_WAIT, "a %s waited past its %.1f s base" % [kind, base]))
	return found


static func hold_checks(kind: String, facts: Dictionary) -> Array:
	var clock := float(facts.get("clock", 0.0))
	var margin := int(facts.get("margin", 0))
	var wasting := float(facts.get("wasting", 0.0))
	var value := float(facts.get("value", 0.0))
	if not bool(facts.get("taker", true)):
		if absf(value) > 0.001:
			return [_breach(ID_HOLD, "a %s with no taker was held for %.2f s" % [kind, value])]
		return []
	var scale := 1.0
	if kind != "kickoff" and kind != "penalty" and clock > 4200.0:
		if margin < 0:
			scale = 0.5
		elif margin > 0:
			scale = 1.6 + clampf(wasting, 0.0, 1.0) * 0.9
	if kind == "kickoff" or kind == "penalty":
		scale = 0.0
	var base: float = 0.8 + float(facts.get("read", 0.0)) * 2.8
	var kind_scale := 1.0
	match kind:
		"throw_in":
			kind_scale = 0.35
		"goal_kick":
			kind_scale = 0.7
		"corner":
			kind_scale = 1.2
	var want: float = clampf(minf(base * kind_scale * scale,
		float(facts.get("limit", 99999.0)) - clock - 1.5), 0.0, 4.5)
	if absf(value - want) > 0.001:
		return [_breach(ID_HOLD, "the %s hold reads %.2f s, not %.2f s" % [kind, value, want])]
	var limit := float(facts.get("limit", 99999.0))
	var floor_value := float(facts.get("floor", 0.0))
	var want_floor := MatchRestarts.deliberate_floor(clock, margin, wasting, value, limit, kind)
	var found: Array = []
	if absf(floor_value - want_floor) > 0.001:
		found.append(_breach(ID_HOLD,
			"the %s deliberate floor reads %.2f s, not %.2f s" % [kind, floor_value, want_floor]))
	if floor_value > value + 0.001 or floor_value > MatchRestarts.HOLD_MAX + 0.001 \
			or floor_value > maxf(0.0, limit - clock - 1.5) + 0.001:
		found.append(_breach(ID_HOLD,
			"the %s deliberate floor %.2f s passed its bounds" % [kind, floor_value]))
	return found


static func kick_checks(kind: String, restart: Dictionary) -> Array:
	var raw: Variant = restart.get("kick", {})
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		return []
	var kick: Dictionary = raw
	if kind == "penalty":
		if str(kick.get("kind", "")) != "penalty":
			return [_breach(ID_KICK, "a penalty was not taken from the mark")]
		return []
	if kind == "corner":
		var routine := str(kick.get("routine", "far_post"))
		if routine != "near_post" and routine != "far_post":
			return []
		var corner: Vector2 = restart.get("pos", Vector2.ZERO)
		var toward: float = -1.0 if corner.y <= FIELD_W * 0.5 else 1.0
		var want_sign: float = toward if routine == "near_post" else -toward
		var aim: Vector2 = kick.get("aim", Vector2.ZERO)
		if signf(aim.y - FIELD_W * 0.5) != want_sign:
			return [_breach(ID_KICK, "a %s corner was aimed toward the other post" % routine)]
		return []
	if kind == "free_kick" and bool(kick.get("indirect", false)):
		if str(kick.get("kind", "")) == "shoot":
			return [_breach(ID_KICK, "an indirect free kick was shot by the taker")]
	return []


static func _breach(id: String, detail: String) -> Dictionary:
	return ConstraintDomain.breach(id, detail)
