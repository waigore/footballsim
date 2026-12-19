class_name MatchKeeperChecks
extends ConstraintDomain


const ID_AREA := "C-PHASE-27"
const ID_BAN := "C-PHASE-28"
const ID_REHANDLE := "C-PHASE-29"
const ID_EIGHT := "C-PHASE-30"
const ID_AVOID := "C-PHASE-31"
const ID_HOLD := "C-PHASE-32"
const ID_SHORT := "C-PHASE-33"
const ID_CONTEST := "C-PHASE-36"

const SCOPES := ["claim", "decide", "eight", "hold", "release", "contest"]
const DOMAIN := "keeper"

const EIGHT_SECONDS := 8.0
const SHORT_POSSESSION := 0.58
const SHORT_PRESSURE := 0.9

static var enabled := false
static var assert_on_breach := false


static func audit(scope: String, record: Dictionary) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	match scope:
		"claim":
			found = _claim(record)
		"decide":
			found = _decide(record)
		"eight":
			found = _eight(record)
		"hold":
			found = _hold(record)
		"release":
			found = _release(record)
		"contest":
			found = _contest(record)
	return finish_log(DOMAIN, scope, found, assert_on_breach, "match_phase")


static func _claim(record: Dictionary) -> Array:
	var found: Array = []
	if not bool(record.get("hands_used", false)):
		return found
	var in_box := bool(record.get("in_box", false))
	var saved := bool(record.get("saved", false))
	var restart := str(record.get("restart", ""))
	var indirect := bool(record.get("indirect", false))
	var last_team := int(record.get("last_team", -1))
	var keeper_team := int(record.get("keeper_team", -1))
	var last_kind := str(record.get("last_kind", ""))
	var last_id := int(record.get("last_id", -1))
	var keeper_id := int(record.get("keeper_id", -1))
	if not in_box:
		if saved or restart != "free_kick" or indirect:
			found.append(breach(ID_AREA,
				"a keeper handling outside his own area was not an ordinary handball"))
		return found
	var by_teammate_kick := last_team == keeper_team and last_kind == "kick" and last_id != keeper_id
	var by_teammate_throw := last_team == keeper_team and last_kind == "throw_in"
	if by_teammate_kick or by_teammate_throw:
		if saved or restart != "free_kick" or not indirect:
			found.append(breach(ID_BAN,
				"a keeper handling a teammate's kick or throw-in was a save, not an indirect free kick"))
	var rehandle := last_team == keeper_team and last_kind in ["kick", "parry"] and last_id == keeper_id
	if rehandle:
		if saved or restart != "free_kick" or not indirect:
			found.append(breach(ID_REHANDLE,
				"a keeper re-handling after his own release was a save, not an indirect free kick"))
	return found


static func _decide(record: Dictionary) -> Array:
	if not bool(record.get("attempted_illegal", false)):
		return []
	return [breach(ID_AVOID,
		"the keeper's own decision path elected a hand claim the law forbids")]


static func _eight(record: Dictionary) -> Array:
	if not bool(record.get("hands_used", false)):
		return []
	if float(record.get("hand_seconds", 0.0)) <= EIGHT_SECONDS:
		return []
	if str(record.get("restart", "")) == "corner" and bool(record.get("corner_side_ok", false)):
		return []
	return [breach(ID_EIGHT,
		"a keeper held the ball past eight seconds without a corner at the nearer flag")]


static func _hold(record: Dictionary) -> Array:
	if not bool(record.get("holding", false)):
		return []
	if not bool(record.get("stripped", false)):
		return []
	return [breach(ID_HOLD,
		"an opponent stripped a keeper who was holding the ball")]


static func _contest(record: Dictionary) -> Array:
	if not bool(record.get("protected", false)):
		return []
	var found: Array = []
	if bool(record.get("stripped", false)):
		found.append(breach(ID_CONTEST,
			"an opponent stripped a keeper inside the protected distribution window"))
	if bool(record.get("touch_transferred", false)):
		found.append(breach(ID_CONTEST,
			"an illegal contest transferred the last touch for goal crediting"))
	return found


static func _release(record: Dictionary) -> Array:
	if not bool(record.get("short", false)):
		return []
	if _short_allowed(record):
		return []
	return [breach(ID_SHORT,
		"a keeper kicked short without the possession, pressure, roll and outlet gates")]


static func _short_allowed(record: Dictionary) -> bool:
	return float(record.get("possession", 0.0)) > SHORT_POSSESSION \
		and float(record.get("pressure", 0.0)) < SHORT_PRESSURE \
		and bool(record.get("roll", false)) \
		and bool(record.get("mate_near", false))


static func checked_ids() -> Array:
	return [ID_AREA, ID_BAN, ID_REHANDLE, ID_EIGHT, ID_AVOID, ID_HOLD, ID_SHORT,
		ID_CONTEST]


static func breaches() -> Array:
	return log_of(DOMAIN)


static func clear() -> void:
	clear_log(DOMAIN)

