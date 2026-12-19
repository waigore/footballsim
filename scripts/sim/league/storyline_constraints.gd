class_name StorylineConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["pre", "post", "headline", "story"]
const DOMAIN := "storyline"

const ID_PRE := "C-STORY-01"
const ID_POST := "C-STORY-02"
const ID_DERBY := "C-STORY-03"
const ID_LATE := "C-STORY-04"
const ID_TEN_MAN := "C-STORY-05"
const ID_HAT_TRICK := "C-STORY-06"
const ID_COMEBACK := "C-STORY-07"
const ID_UPSET := "C-STORY-08"
const ID_HEADLINE := "C-STORY-09"
const ID_DETERMINISM := "C-STORY-10"
const ID_FRIENDLY := "C-STORY-11"
const ID_STORY := "C-STORY-12"

static var assert_on_breach := true
static var audit_enabled := false


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	return _finish(scope, StorylineChecks.collect(scope, ctx))


static func after_day(date: String, reports: Array = []) -> Dictionary:
	if not audit_enabled:
		return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
			"deferred": 0, "total": 0, "scope": "day"}
	var found: Array = []
	for scope in SCOPES:
		found.append_array(StorylineChecks.collect(str(scope), {"date": date,
			"reports": reports}))
	return _finish("day", found)


static func checked_ids() -> Array:
	return [ID_PRE, ID_POST, ID_DERBY, ID_LATE, ID_TEN_MAN, ID_HAT_TRICK, ID_COMEBACK,
		ID_UPSET, ID_HEADLINE, ID_DETERMINISM, ID_FRIENDLY, ID_STORY]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("storyline")


static func breaches() -> Array:
	return ConstraintBreaches.breaches_for(DOMAIN)


static func clear() -> void:
	ConstraintBreaches.clear_domain(DOMAIN)


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
