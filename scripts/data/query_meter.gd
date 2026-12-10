class_name QueryMeter
extends RefCounted


static var trace_enabled := false

static var _starts := {}
static var _measured := {}


static func begin(surface_id: String) -> void:
	if surface_id == "":
		return
	var outermost := _starts.is_empty()
	var held: Variant = _starts.get(surface_id)
	if held is Dictionary:
		held["depth"] = int(held["depth"]) + 1
		return
	_starts[surface_id] = {"at": PLDatabase.query_count, "depth": 1}
	if trace_enabled and outermost:
		PLDatabase.trace_enabled = true
		PLDatabase.trace_log.clear()

static func end(surface_id: String) -> int:
	if not _starts.has(surface_id):
		return measured(surface_id)
	var held: Dictionary = _starts[surface_id]
	held["depth"] = int(held["depth"]) - 1
	if int(held["depth"]) > 0:
		return measured(surface_id)
	var delta := PLDatabase.query_count - int(held["at"])
	_starts.erase(surface_id)
	_measured[surface_id] = delta
	if trace_enabled and _starts.is_empty():
		PLDatabase.trace_enabled = false
	return delta

static func measured(surface_id: String) -> int:
	return int(_measured.get(surface_id, 0))

static func surfaces() -> Dictionary:
	return _measured.duplicate()

static func trace() -> Array:
	return PLDatabase.trace_log.duplicate()

static func reset() -> void:
	_starts.clear()
	_measured.clear()
	PLDatabase.trace_log.clear()
	PLDatabase.trace_enabled = false
