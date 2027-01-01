class_name FriendliesConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["friendlies"]
const DOMAIN := "friendlies"

const ID_DATE := "C-FRIEND-01"
const ID_BAND := "C-FRIEND-02"
const ID_EFFECTS := "C-FRIEND-03"
const ID_CARDS := "C-FRIEND-04"
const ID_FORMATS := "C-FRIEND-05"
const ID_PAIRING := "C-FRIEND-06"
const ID_CLASH := "C-FRIEND-07"
const ID_COVER := "C-FRIEND-08"
const ID_MIDSEASON := "C-FRIEND-09"
const ID_SCOPED := "C-FRIEND-10"
const ID_CLOCK := "C-FRIEND-11"
const ID_BALANCE := "C-FRIEND-12"
const ID_QUALITY := "C-FRIEND-13"

static var assert_on_breach := false


static func scan(scope: String, _ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if PLDatabase.get_db() == null:
		return _finish(scope, [])
	var found: Array = FriendliesConstraintScopes.collect()
	return _finish(scope, found)


static func checked_ids() -> Array:
	return ["C-FRIEND-01", "C-FRIEND-02", "C-FRIEND-03", "C-FRIEND-04",
		"C-FRIEND-05", "C-FRIEND-06", "C-FRIEND-07", "C-FRIEND-08",
		"C-FRIEND-09", "C-FRIEND-10", "C-FRIEND-11", "C-FRIEND-12", "C-FRIEND-13"]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("friendlies")


static func breaches() -> Array:
	return log_of(DOMAIN)


static func clear() -> void:
	clear_log(DOMAIN)


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
