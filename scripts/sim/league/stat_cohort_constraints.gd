class_name StatCohortConstraints
extends ConstraintDomain

const DEFERRED := []
const SCOPES := ["reads", "percentiles", "values", "cohorts", "cache", "profile", "average",
	"clean_sheets", "curated"]
const DOMAIN := "stat-cohorts"

const ID_READS := StatCohortReadScopes.ID_READS
const ID_PERCENTILES := StatCohortReadScopes.ID_PERCENTILES
const ID_VALUES := StatCohortValueScopes.ID_VALUES
const ID_COHORTS := StatCohortMembershipScopes.ID_COHORTS
const ID_CACHE := StatCohortReadScopes.ID_CACHE
const ID_PROFILE := StatRadarScopes.ID_PROFILE
const ID_AVERAGE := StatRadarScopes.ID_AVERAGE
const ID_CLEAN := StatCleanSheetScopes.ID_CLEAN
const ID_CURATED := StatCuratedScopes.ID_CURATED

static var assert_on_breach := false


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if PLDatabase.get_db() == null:
		return _finish(scope, [])
	var found: Array = []
	match scope:
		"reads":
			found.append_array(StatCohortReadScopes.reads(ctx))
		"percentiles":
			found.append_array(StatCohortReadScopes.percentiles(ctx))
		"values":
			found.append_array(StatCohortValueScopes.values(ctx))
		"cohorts":
			found.append_array(StatCohortMembershipScopes.cohorts(ctx))
		"cache":
			found.append_array(StatCohortReadScopes.cache(ctx))
		"profile":
			found.append_array(StatRadarScopes.profile(ctx))
		"average":
			found.append_array(StatRadarScopes.average(ctx))
		"clean_sheets":
			found.append_array(StatCleanSheetScopes.clean_sheets(ctx))
		"curated":
			found.append_array(StatCuratedScopes.curated(ctx))
	return _finish(scope, found)


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("stat_cohorts")


static func checked_ids() -> Array:
	return [ID_READS, ID_PERCENTILES, ID_VALUES, ID_COHORTS, ID_CACHE, ID_PROFILE,
		ID_AVERAGE, ID_CLEAN, ID_CURATED]


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
