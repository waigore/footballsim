class_name CustomCompetitionLoadCheck
extends RefCounted


const META_KEY := "custom_competitions"
const CLEAN := "clean"
const BLOCKED := "blocked"
const DRIFT := "drift"

static var _drift := {}


static func run(save: LeagueSave) -> Dictionary:
	var blocked: Array = []
	var drift: Array = []
	for raw in entries(save):
		var entry: Dictionary = raw if raw is Dictionary else {}
		var read := CustomCompetitionStore.read(str(entry.get("custom_competition_id", "")))
		var verdict := judge(entry, read)
		if verdict == BLOCKED:
			blocked.append({"competition_name": str(entry.get("competition_name", "")),
				"path": str(read.get("path", "")), "reason": reason(read)})
		elif verdict == DRIFT:
			drift.append(str(entry.get("competition_name", "")))
	return {"blocked": blocked, "drift": drift}


static func remember(save: LeagueSave, names: Array) -> void:
	if save != null:
		_drift[save.path] = names.duplicate()


static func drift_for(save: LeagueSave) -> Array:
	if save == null:
		return []
	return (_drift.get(save.path, []) as Array).duplicate()


static func dismiss(save: LeagueSave) -> void:
	if save != null:
		_drift.erase(save.path)


static func entries(save: LeagueSave) -> Array:
	if save == null:
		return []
	var json := JSON.new()
	if json.parse(str(save.meta.get(META_KEY, "[]"))) != OK or not json.data is Array:
		return []
	return json.data


static func judge(entry: Dictionary, read: Dictionary) -> String:
	if not bool(read.get("ok", false)):
		return BLOCKED
	var comp: Dictionary = read.get("competition", {})
	if str(comp.get("id", "")) != str(entry.get("custom_competition_id", "")):
		return BLOCKED
	if str(read.get("fingerprint", "")) != str(entry.get("fingerprint", "")):
		return DRIFT
	return CLEAN


static func reason(read: Dictionary) -> String:
	var errors: Array = read.get("errors", [])
	if errors.is_empty():
		return "its id does not match this save"
	var first := str(errors[0])
	if first.ends_with("is missing"):
		return "is missing"
	return first


static func message(blocked: Array) -> String:
	var parts := PackedStringArray()
	for item in blocked:
		var why := str(item["reason"])
		if why != "is missing":
			why = "is invalid: " + why
		parts.append("custom competition \"%s\" %s (%s)" % [str(item["competition_name"]), why,
			str(item["path"])])
	return "; ".join(parts)


static func drift_notice(names: Array) -> String:
	if names.is_empty():
		return ""
	var quoted := PackedStringArray()
	for n in names:
		quoted.append("\"%s\"" % str(n))
	var verb: String = "was" if names.size() == 1 else "were"
	return "Custom competition %s %s edited since this save started. This save keeps its copy." % [
		", ".join(quoted), verb]
