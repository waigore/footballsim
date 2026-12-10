class_name QueryMeter
extends RefCounted


static var trace_enabled := false

static var _starts := {}
static var _measured := {}


static func begin(surface_id: String) -> void:
	if surface_id == "":
		return
	_starts[surface_id] = PLDatabase.query_count
	if trace_enabled:
		PLDatabase.trace_enabled = true
		PLDatabase.trace_log.clear()

static func end(surface_id: String) -> int:
	if not _starts.has(surface_id):
		return measured(surface_id)
	var delta := PLDatabase.query_count - int(_starts[surface_id])
	_starts.erase(surface_id)
	_measured[surface_id] = delta
	if trace_enabled:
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
