class_name ConstraintDomain
extends RefCounted


const CAP := ConstraintBreaches.CAP
const DEFERRED := []


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func deferred() -> Array:
	return DEFERRED.duplicate()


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
