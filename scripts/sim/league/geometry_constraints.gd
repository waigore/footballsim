class_name SeasonGeometryConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["league", "europe", "pyramid", "cup"]
const DOMAIN := "season-geometry"

const ID_MEMBERSHIP := "C-GEOM-01"
const ID_EUROPE := "C-GEOM-02"
const ID_DEEPEST := "C-GEOM-03"
const ID_BALANCE := "C-GEOM-04"
const ID_CUP := "C-GEOM-05"
const ID_HOST := "C-GEOM-06"
const ID_PERIODS := "C-GEOM-07"
const ID_ACCESS := "C-GEOM-08"
const ID_SPAIN := "C-GEOM-09"
const ID_FILIAL := "C-GEOM-10"

const FAC_EARLY := ["R1", "R2", "R3", "R4", "R5"]

static var assert_on_breach := true
static var audit_enabled := false


static func scan(scope: String) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	return _finish(scope, _collect(scope))


static func after_geometry() -> Dictionary:
	if not audit_enabled:
		return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
			"deferred": 0, "total": 0, "scope": "world"}
	var found: Array = []
	for scope in SCOPES:
		found.append_array(_collect(str(scope)))
	return _finish("world", found)


static func _collect(scope: String) -> Array:
	return SeasonGeometryConstraintScopes.collect(scope)


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("season_geometry")


static func checked_ids() -> Array:
	return [ID_MEMBERSHIP, ID_EUROPE, ID_DEEPEST, ID_BALANCE, ID_CUP, ID_HOST, ID_PERIODS,
		ID_ACCESS, ID_SPAIN, ID_FILIAL]


static func breaches() -> Array:
	return ConstraintBreaches.breaches_for(DOMAIN)


static func clear() -> void:
	ConstraintBreaches.clear_domain(DOMAIN)


static func _record(found: Array) -> void:
	ConstraintBreaches.record(DOMAIN, found)


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
