class_name ConstraintDomain
extends RefCounted


const CAP := ConstraintBreaches.CAP

static var _logs: Dictionary = {}


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func deferred() -> Array:
	return []


static func finish(domain: String, scope: String, found: Array,
		assert_on_breach: bool) -> Dictionary:
	var unique := ConstraintBreaches.unique(found)
	if not unique.is_empty():
		ConstraintBreaches.record(domain, unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "%s constraint breach: %s"
				% [domain.replace("-", " "), JSON.stringify(unique[0])])
	return ConstraintRegistry.report(scope, unique,
		ConstraintRegistry.counts(domain.replace("-", "_")))


static func log_of(domain: String) -> Array:
	var found: Variant = _logs.get(domain, [])
	return (found as Array).duplicate(true)


static func log_record(domain: String, found: Array) -> void:
	if found.is_empty():
		return
	_logs[domain] = ConstraintRegistry.merge(log_of(domain), found)


static func clear_log(domain: String) -> void:
	_logs.erase(domain)


static func finish_log(domain: String, scope: String, found: Array,
		assert_on_breach: bool, slug: String = "") -> Dictionary:
	var unique := ConstraintBreaches.unique(found)
	if not unique.is_empty():
		log_record(domain, unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "%s constraint breach: %s"
				% [domain.replace("-", " ").replace("_", " "), JSON.stringify(unique[0])])
	return ConstraintRegistry.report(scope, unique,
		ConstraintRegistry.counts(slug if slug != "" else domain.replace("-", "_")))
