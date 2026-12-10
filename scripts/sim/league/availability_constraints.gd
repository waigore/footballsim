class_name AvailabilityConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["ban", "injury", "out", "settle", "boundary", "heal", "yellow", "rehome"]
const WORLD_SCOPES := ["settle", "boundary", "heal", "yellow", "rehome"]
const DOMAIN := "availability"

const KIND_INJURY := "injury"
const KIND_SUSPENSION := "suspension"

const ID_SCOPED_BAN := "C-AVAIL-01"
const ID_BODY_INJURY := "C-AVAIL-02"
const ID_OUT_LIST := "C-AVAIL-03"
const ID_SETTLE := "C-AVAIL-04"
const ID_BOUNDARY := "C-AVAIL-05"
const ID_LEAGUE_ONLY := "C-AVAIL-06"
const ID_LEAGUE_LENGTH := "C-AVAIL-07"
const ID_NO_STRANDED := "C-AVAIL-08"
const ID_SERVED_ONCE := "C-AVAIL-09"
const ID_PRINT_PITCH := "C-AVAIL-10"
const ID_ASSOCIATION := "C-AVAIL-11"
const ID_HEAL := "C-AVAIL-12"
const ID_RETURN_DATE := "C-AVAIL-13"

static var assert_on_breach := true
static var audit_enabled := false


static func scan(scope: String, club_id: String = "") -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if WORLD_SCOPES.has(scope):
		return _finish(scope, _collect(scope, ""))
	if club_id != "":
		if TeamData.get_team(club_id).is_empty():
			return {"ok": false, "reason": "no_club", "scope": scope, "breaches": [], "count": 0}
		return _finish(scope, _collect(scope, club_id))
	var found: Array = []
	for id in TeamData.team_ids():
		found.append_array(_collect(scope, str(id)))
	return _finish(scope, found)


static func after_settle() -> Dictionary:
	if not audit_enabled:
		return _skipped("settle")
	return _finish("settle", _collect("settle", ""))


static func after_boundary() -> Dictionary:
	if not audit_enabled:
		return _skipped("boundary")
	return _finish("boundary", _collect("boundary", ""))


static func after_move() -> Dictionary:
	if not audit_enabled:
		return _skipped("heal")
	return _finish("heal", _collect("heal", ""))


static func after_yellow() -> Dictionary:
	if not audit_enabled:
		return _skipped("yellow")
	return _finish("yellow", _collect("yellow", ""))


static func _skipped(scope: String) -> Dictionary:
	return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
		"deferred": 0, "total": 0, "scope": scope}


static func _collect(scope: String, club_id: String) -> Array:
	return AvailabilityConstraintScopes.collect(scope, club_id)


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("availability")


static func checked_ids() -> Array:
	return [ID_SCOPED_BAN, ID_BODY_INJURY, ID_OUT_LIST, ID_SETTLE, ID_BOUNDARY,
		ID_LEAGUE_ONLY, ID_LEAGUE_LENGTH, ID_NO_STRANDED, ID_SERVED_ONCE, ID_PRINT_PITCH,
		ID_ASSOCIATION, ID_HEAL, ID_RETURN_DATE]


static func breaches() -> Array:
	return ConstraintBreaches.breaches_for(DOMAIN)


static func clear() -> void:
	ConstraintBreaches.clear_domain(DOMAIN)


static func _record(found: Array) -> void:
	ConstraintBreaches.record(DOMAIN, found)


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
