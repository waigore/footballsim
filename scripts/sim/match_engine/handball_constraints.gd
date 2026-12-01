class_name HandballConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["handball"]
const DOMAIN := "handball"

const ID_MARK := "C-HANDBALL-01"
const ID_CARD := "C-HANDBALL-02"
const ID_KEEPER := "C-HANDBALL-03"

const FIELD_L := 105.0
const FIELD_W := 68.0
const PENALTY_D := 11.0
const MARK_TOL := 0.01

static var enabled := false
static var assert_on_breach := false
static var _log: Array = []


static func audit(scope: String, record: Dictionary) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	found.append_array(_mark(record))
	found.append_array(_card(record))
	found.append_array(_keeper(record))
	return _finish(scope, found)


static func _mark(r: Dictionary) -> Array:
	var found: Array = []
	if _exempt(r) or not bool(r.get("in_box", false)):
		return found
	if not bool(r.get("awarded", true)):
		found.append(breach(ID_MARK, "a box handball awarded no penalty"))
		return found
	if str(r.get("restart", "")) != "penalty":
		found.append(breach(ID_MARK, "a box handball awarded a %s, not a penalty"
			% str(r.get("restart", ""))))
	var mark_x := mark_x(int(r.get("defending_dir", 1)))
	if absf(float(r.get("pos_x", -1.0)) - mark_x) > MARK_TOL \
			or absf(float(r.get("pos_y", -1.0)) - FIELD_W * 0.5) > MARK_TOL:
		found.append(breach(ID_MARK,
			"a penalty was placed at (%.2f, %.2f), not the mark (%.2f, %.2f)"
			% [float(r.get("pos_x", 0.0)), float(r.get("pos_y", 0.0)), mark_x,
				FIELD_W * 0.5]))
	return found


static func _card(r: Dictionary) -> Array:
	var found: Array = []
	if _exempt(r):
		return found
	if not bool(r.get("in_box", false)):
		if str(r.get("card", "")) != "":
			found.append(breach(ID_CARD, "a handball outside the box booked the offender"))
		return found
	var card := str(r.get("card", ""))
	if bool(r.get("already_booked", false)):
		if card != "red_second":
			found.append(breach(ID_CARD,
				"an already-booked offender was shown a %s, not a second yellow" % card))
		elif not bool(r.get("sent_off", false)):
			found.append(breach(ID_CARD,
				"a second-yellow handball did not send the offender off"))
	elif card != "yellow":
		found.append(breach(ID_CARD, "a box handball showed a %s, not a yellow" % card))
	return found


static func _keeper(r: Dictionary) -> Array:
	var found: Array = []
	if not bool(r.get("keeper", false)) or not bool(r.get("in_box", false)):
		return found
	if bool(r.get("awarded", true)):
		found.append(breach(ID_KEEPER, "a keeper's own-area handling was punished"))
	if str(r.get("card", "")) != "":
		found.append(breach(ID_KEEPER, "a keeper's own-area handling booked him"))
	return found


static func mark_x(defending_dir: int) -> float:
	return PENALTY_D if defending_dir == 1 else FIELD_L - PENALTY_D


static func _exempt(r: Dictionary) -> bool:
	return bool(r.get("keeper", false)) and bool(r.get("in_box", false))


static func checked_ids() -> Array:
	return [ID_MARK, ID_CARD, ID_KEEPER]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("handball")


static func breaches() -> Array:
	return _log.duplicate(true)


static func clear() -> void:
	_log.clear()


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := ConstraintBreaches.unique(found)
	if not unique.is_empty():
		_log = ConstraintRegistry.merge(_log, unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "handball constraint breach: %s" % JSON.stringify(unique[0]))
	return ConstraintRegistry.report(scope, unique, registry_counts())
