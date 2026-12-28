class_name SeasonGeometryConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["league", "europe", "pyramid", "cup", "projection", "split", "finals", "asia"]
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
const ID_PROJECTION := "C-GEOM-11"
const ID_SPLIT := "C-GEOM-12"
const ID_TURKEY := "C-GEOM-13"
const ID_NORWAY := "C-GEOM-14"
const ID_POLAND := "C-GEOM-15"
const ID_CLOSED := "C-GEOM-16"
const ID_AUSTRALIA_CUP := "C-GEOM-17"
const ID_FINALS := "C-GEOM-18"
const ID_JAPAN_PLAYOFF := "C-GEOM-19"
const ID_JAPAN_CUPS := "C-GEOM-20"
const ID_ASIA := "C-GEOM-21"
const ID_KOREA_PLAYOFF := "C-GEOM-22"
const ID_KOREA_CUP := "C-GEOM-23"
const ID_PYRAMID_LINKS := "C-GEOM-24"
const ID_RULES_SPLIT := "C-GEOM-25"
const ID_SOURCED_CUP := "C-GEOM-26"
const ID_DANISH_CUP := "C-GEOM-27"
const ID_SWISS := "C-GEOM-28"
const ID_SCOTTISH_LOWER := "C-GEOM-30"
const ID_SWEDEN := "C-GEOM-31"
const ID_ITALY := "C-GEOM-29"

const FAC_EARLY := ["R1", "R2", "R3", "R4", "R5"]

static var assert_on_breach := true
static var audit_enabled := false


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if scope == "projection":
		return _finish(scope, _check_projection(ctx))
	if scope == "finals":
		return _finish(scope, GeometryFinalsScopes.bracket_breaches(ctx)
			+ GeometryJapanScopes.bracket_breaches(ctx)
			+ GeometryKoreaScopes.bracket_breaches(ctx))
	if scope == "asia":
		return _finish(scope, GeometryAsiaScopes.band_breaches(ctx))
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
	var found: Array = SeasonGeometryConstraintScopes.collect(scope)
	if scope == "pyramid":
		found.append_array(GeometrySwedenScopes.ladder_breaches(
			LeagueGeometryScopes.active_leagues()))
	return found


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("season_geometry")


static func checked_ids() -> Array:
	return [ID_MEMBERSHIP, ID_EUROPE, ID_DEEPEST, ID_BALANCE, ID_CUP, ID_HOST, ID_PERIODS,
		ID_ACCESS, ID_SPAIN, ID_FILIAL, ID_PROJECTION, ID_SPLIT, ID_TURKEY, ID_NORWAY,
		ID_POLAND, ID_CLOSED, ID_AUSTRALIA_CUP, ID_FINALS, ID_JAPAN_PLAYOFF, ID_JAPAN_CUPS,
		ID_ASIA, ID_KOREA_PLAYOFF, ID_KOREA_CUP, ID_PYRAMID_LINKS,
		ID_RULES_SPLIT, ID_SOURCED_CUP, ID_DANISH_CUP, ID_SWISS, ID_SCOTTISH_LOWER,
		ID_SWEDEN, ID_ITALY]


static func _check_projection(ctx: Dictionary) -> Array:
	var expected: Variant = ctx.get("rollover", [])
	var projected: Variant = ctx.get("projected", [])
	if not (expected is Array) or not (projected is Array):
		return []
	var found: Array = []
	for entry in (expected as Array):
		if not (projected as Array).has(str(entry)):
			found.append(breach(ID_PROJECTION,
				"the pyramid moves %s, the projection does not" % str(entry)))
	for entry in (projected as Array):
		if not (expected as Array).has(str(entry)):
			found.append(breach(ID_PROJECTION,
				"the projection adds %s, the pyramid does not" % str(entry)))
		if found.size() >= 8:
			break
	return found


static func breaches() -> Array:
	return ConstraintBreaches.breaches_for(DOMAIN)


static func clear() -> void:
	ConstraintBreaches.clear_domain(DOMAIN)


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
