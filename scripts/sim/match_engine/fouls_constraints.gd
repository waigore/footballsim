class_name FoulConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["foul"]
const DOMAIN := "fouls"

const ID_RED := "C-FOUL-01"
const ID_BOX := "C-FOUL-02"
const ID_COVER := "C-FOUL-03"
const ID_ORDINARY := "C-FOUL-04"

const DOGSO_PROGRESS := 0.62
const YELLOW_P := 0.11

static var enabled := false
static var assert_on_breach := false
static var _log: Array = []


static func audit(scope: String, record: Dictionary) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	found.append_array(_red(record))
	found.append_array(_box(record))
	found.append_array(_cover(record))
	found.append_array(_ordinary(record))
	return _finish(scope, found)


static func dogso(r: Dictionary) -> bool:
	return bool(r.get("advanced", false)) and int(r.get("cover", 0)) <= 1


static func _red(r: Dictionary) -> Array:
	var found: Array = []
	if not dogso(r) or bool(r.get("in_box", false)):
		return found
	if str(r.get("restart", "")) != "free_kick":
		found.append(breach(ID_RED, "a last-man foul outside the box awarded a %s, not a free kick"
			% str(r.get("restart", ""))))
	if str(r.get("card", "")) != "red":
		found.append(breach(ID_RED, "a last-man foul outside the box showed %s, not a straight red"
			% _shown(r)))
	return found


static func _box(r: Dictionary) -> Array:
	var found: Array = []
	if not dogso(r) or not bool(r.get("in_box", false)):
		return found
	if str(r.get("restart", "")) != "penalty":
		found.append(breach(ID_BOX, "a last-man foul inside the box awarded a %s, not a penalty"
			% str(r.get("restart", ""))))
	var card := str(r.get("card", ""))
	if bool(r.get("already_booked", false)):
		if card != "red_second":
			found.append(breach(ID_BOX,
				"an already-booked last-man foul showed %s, not a second yellow" % _shown(r)))
		elif not bool(r.get("sent_off", false)):
			found.append(breach(ID_BOX,
				"a second-yellow last-man foul did not send the offender off"))
	elif card != "yellow":
		found.append(breach(ID_BOX,
			"a last-man foul inside the box showed %s, not a yellow" % _shown(r)))
	return found


static func _cover(r: Dictionary) -> Array:
	var found: Array = []
	var expected: int = int(r.get("cover_outfield", 0))
	if bool(r.get("keeper_goal_side", false)):
		expected += 1
	if int(r.get("cover", 0)) != expected:
		found.append(breach(ID_COVER, "the cover read %d, but %d outfield plus keeper is %d"
			% [int(r.get("cover", 0)), int(r.get("cover_outfield", 0)), expected]))
	if int(r.get("cover", 0)) > 1 and str(r.get("card", "")) == "red":
		found.append(breach(ID_COVER,
			"a foul with %d opponents goal-side took the straight-red path"
			% int(r.get("cover", 0))))
	return found


static func _ordinary(r: Dictionary) -> Array:
	var found: Array = []
	if dogso(r):
		return found
	var card := str(r.get("card", ""))
	if card == "red":
		found.append(breach(ID_ORDINARY, "an ordinary foul took the straight-red path"))
	elif not card in ["", "yellow", "red_second"]:
		found.append(breach(ID_ORDINARY, "an ordinary foul showed an unknown %s" % _shown(r)))
	elif card == "red_second" and (not bool(r.get("already_booked", false))
			or not bool(r.get("sent_off", false))):
		found.append(breach(ID_ORDINARY,
			"an ordinary foul showed a second yellow without a booking and a send-off"))
	return found


static func _shown(r: Dictionary) -> String:
	var card := str(r.get("card", ""))
	return "card" if card == "" else card


static func checked_ids() -> Array:
	return [ID_RED, ID_BOX, ID_COVER, ID_ORDINARY]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("fouls")


static func breaches() -> Array:
	return _log.duplicate(true)


static func clear() -> void:
	_log.clear()


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := ConstraintBreaches.unique(found)
	if not unique.is_empty():
		_log = ConstraintRegistry.merge(_log, unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "foul constraint breach: %s" % JSON.stringify(unique[0]))
	return ConstraintRegistry.report(scope, unique, registry_counts())
