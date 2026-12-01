class_name MatchReportConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["report", "clips"]
const DOMAIN := "match-report"
const CAP := ConstraintBreaches.CAP

const ID_PENALTY := "C-MATCH-01"
const ID_ASSIST := "C-MATCH-02"
const ID_SELECTION := "C-MATCH-03"
const ID_WINDOW := "C-MATCH-04"
const ID_EXTRA := "C-MATCH-05"
const ID_REPLAY := "C-MATCH-06"
const ID_EXIT := "C-MATCH-07"
const ID_AFTER := "C-MATCH-08"
const ID_SECOND_YELLOW := "C-MATCH-09"
const ID_ONE_YELLOW := "C-MATCH-10"
const ID_CLIP_COUNT := "C-MATCH-11"
const ID_CLIP_SCORE := "C-MATCH-12"
const ID_CLIP_RUNNING := "C-MATCH-13"
const ID_GOAL_COUNT := "C-MATCH-14"
const ID_TIE_ROWS := "C-MATCH-15"
const ID_TIE_WINNER := "C-MATCH-16"
const ID_CLIP_GOAL_FRAME := "C-MATCH-17"
const ID_CLIP_BLOCK := "C-MATCH-18"
const ID_CLIP_SCORE_LINE := "C-MATCH-19"
const ID_CLIP_OFFICIAL := "C-MATCH-20"
const ID_CLIP_MINUTE := "C-MATCH-21"
const ID_CLIP_DETERMINISM := "C-MATCH-22"
const ID_CLIP_PATH := "C-MATCH-23"
const ID_CLIP_SHAPE := "C-MATCH-24"

static var assert_on_breach := true
static var audit_enabled := false


static func scan(scope: String) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if scope == "clips":
		return _finish(scope, _collect_clips())
	return _finish(scope, _collect())


static func after_report() -> Dictionary:
	if not audit_enabled:
		return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
			"deferred": 0, "total": 0, "scope": "report"}
	return _finish("report", _collect())


static func after_clips(fixture_id: String) -> Dictionary:
	if not audit_enabled:
		return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
			"deferred": 0, "total": 0, "scope": "clips"}
	if fixture_id == "":
		return {"ok": true, "skipped": true, "breaches": [], "count": 0}
	return _finish("clips", MatchReportClips.breaches(fixture_id))


static func after_draw(pack: Dictionary, request: Dictionary) -> Dictionary:
	if not audit_enabled:
		return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
			"deferred": 0, "total": 0, "scope": "clips"}
	return _finish("clips", MatchReportClips.pack_checks(pack, request))


static func _collect_clips() -> Array:
	var found: Array = []
	for fixture_id in MatchReportClips.played_ids():
		found.append_array(MatchReportClips.breaches(str(fixture_id)))
	return found


static func _collect() -> Array:
	var found: Array = []
	found.append_array(MatchReportEventChecks.collect())
	found.append_array(MatchReportTieChecks.collect())
	return found


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func deferred() -> Array:
	return DEFERRED.duplicate()


static func checked_ids() -> Array:
	return [ID_PENALTY, ID_ASSIST, ID_SELECTION, ID_WINDOW, ID_EXTRA, ID_REPLAY,
		ID_EXIT, ID_AFTER, ID_SECOND_YELLOW, ID_ONE_YELLOW, ID_CLIP_COUNT, ID_CLIP_SCORE,
		ID_CLIP_RUNNING, ID_GOAL_COUNT, ID_TIE_ROWS, ID_TIE_WINNER, ID_CLIP_GOAL_FRAME,
		ID_CLIP_BLOCK, ID_CLIP_SCORE_LINE, ID_CLIP_OFFICIAL, ID_CLIP_MINUTE,
		ID_CLIP_DETERMINISM, ID_CLIP_PATH, ID_CLIP_SHAPE]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("match_report")


static func breaches() -> Array:
	return ConstraintBreaches.breaches_for(DOMAIN)


static func clear() -> void:
	ConstraintBreaches.clear_domain(DOMAIN)


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := _unique(found)
	if not unique.is_empty():
		_record(unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "match report constraint breach: %s" % JSON.stringify(unique[0]))
	var counts := registry_counts()
	return ConstraintRegistry.report(scope, unique, counts)


static func _unique(found: Array) -> Array:
	return ConstraintBreaches.unique(found)


static func _record(found: Array) -> void:
	ConstraintBreaches.record(DOMAIN, found)
