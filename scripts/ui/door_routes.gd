class_name DoorRoutes
extends RefCounted


static func press(routes: Dictionary, target: Object, id: String) -> bool:
	if routes.has(id):
		return _claimed((routes[id] as Callable).call(target, ""))
	for token in routes:
		var key := str(token)
		if key.ends_with(":") and id.begins_with(key):
			return _claimed((routes[token] as Callable).call(target, id.substr(key.length())))
	return false


static func _claimed(result: Variant) -> bool:
	return true if result == null else bool(result)
