class_name AvailabilityConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["ban", "injury", "out", "settle", "boundary", "heal", "yellow", "rehome",
	"injury_row", "forfeit"]
const WORLD_SCOPES := ["settle", "boundary", "heal", "yellow", "rehome", "injury_row"]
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
const ID_INJURY_ROW := "C-AVAIL-14"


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


static func after_boundary(competitions: Array = []) -> Dictionary:
	if not audit_enabled:
		return _skipped("boundary")
	if competitions.is_empty():
		return _finish("boundary", _collect("boundary", ""))
	return _finish("boundary", AvailabilityMovementScopes.boundary_breaches(competitions))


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
	if scope == "injury_row":
		return AvailabilityLedgerScopes.injury_row_breaches()
	return AvailabilityConstraintScopes.collect(scope, club_id)


static func audit_forfeit(state: Dictionary) -> Dictionary:
	var found: Array = []
	var friendly := bool(state.get("friendly", false))
	var enabled := bool(state.get("enabled", true))
	for side in ["home", "away"]:
		var before := int(state.get(str(side) + "_before", 0))
		var count := int(state.get(str(side) + "_rows", 0))
		var after := int(state.get(str(side) + "_after", 0))
		var expected := before if friendly or not enabled else maxi(before - count, 0)
		if after != expected:
			found.append(breach(ID_SERVED_ONCE,
				"%s's pending bans read %d after the fixture, expected %d"
				% [str(side), after, expected]))
	return _finish("forfeit", found)


static func audit_injury_row(state: Dictionary) -> Dictionary:
	return _finish("injury_row", _injury_row(state))


static func _injury_row(state: Dictionary) -> Array:
	var found: Array = []
	if int(state.get("rows_after", 0)) > 1:
		found.append(breach(ID_INJURY_ROW,
			"one player holds %d stored injury rows after one fixture"
			% int(state.get("rows_after", 0))))
	if int(state.get("rows_after", 0)) > int(state.get("rows_before", 0)) + 1:
		found.append(breach(ID_INJURY_ROW, "one fixture added more than one injury row"))
	var days := int(state.get("days", 0))
	var low := int(state.get("span_low", 0))
	var high := int(state.get("span_high", 0))
	if high > 0 and (days < low or days > high):
		found.append(breach(ID_INJURY_ROW,
			"the drawn %s injury is %d days, outside %d-%d"
			% [str(state.get("grade", "")), days, low, high]))
	var rate := float(state.get("rate", 1.0))
	if rate < SeasonAvailability.RATE_MIN or rate > SeasonAvailability.RATE_MAX:
		found.append(breach(ID_INJURY_ROW,
			"the injury rate %.2f sits outside %.2f-%.2f"
			% [rate, SeasonAvailability.RATE_MIN, SeasonAvailability.RATE_MAX]))
	if bool(state.get("duplicate", false)):
		found.append(breach(ID_INJURY_ROW,
			"one fixture stored two injury rows for the same player"))
	if not bool(state.get("deterministic", true)):
		found.append(breach(ID_INJURY_ROW,
			"the same seed and player drew a different injury"))
	return found



static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("availability")


static func checked_ids() -> Array:
	return [ID_SCOPED_BAN, ID_BODY_INJURY, ID_OUT_LIST, ID_SETTLE, ID_BOUNDARY,
		ID_LEAGUE_ONLY, ID_LEAGUE_LENGTH, ID_NO_STRANDED, ID_SERVED_ONCE, ID_PRINT_PITCH,
		ID_ASSOCIATION, ID_HEAL, ID_RETURN_DATE, ID_INJURY_ROW]



static func breaches() -> Array:
	return ConstraintBreaches.breaches_for(DOMAIN)


static func clear() -> void:
	ConstraintBreaches.clear_domain(DOMAIN)


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
