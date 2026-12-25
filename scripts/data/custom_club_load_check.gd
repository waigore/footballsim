class_name CustomClubLoadCheck
extends RefCounted


const META_KEY := "custom_clubs"
const CLEAN := "clean"
const BLOCKED := "blocked"
const DRIFT := "drift"
const SPEC := {"meta": META_KEY, "id": "custom_club_id", "doc": "club",
	"name": "club_name", "noun": "club"}

static var _drift := {}


static func run(save: LeagueSave) -> Dictionary:
	var spec := SPEC.duplicate()
	spec["read"] = func(id): return CustomClubStore.read(str(id))
	var out := run_kind(save, spec)
	var comp := CustomCompetitionLoadCheck.run(save)
	if not (comp["blocked"] as Array).is_empty():
		(out["blocked"] as Array).append_array(comp["blocked"])
	CustomCompetitionLoadCheck.remember(save, comp["drift"])
	return out


static func run_kind(save: LeagueSave, spec: Dictionary) -> Dictionary:
	var blocked: Array = []
	var drift: Array = []
	for raw in entries_kind(save, str(spec["meta"])):
		var entry: Dictionary = raw if raw is Dictionary else {}
		var read: Dictionary = (spec["read"] as Callable).call(
			str(entry.get(str(spec["id"]), "")))
		var verdict := judge_kind(entry, read, str(spec["id"]), str(spec["doc"]))
		if verdict == BLOCKED:
			var item := {str(spec["name"]): str(entry.get(str(spec["name"]), "")),
				"path": str(read.get("path", "")), "reason": reason(read)}
			if str(spec.get("noun", "")) == "competition":
				item["kind"] = "competition"
			blocked.append(item)
		elif verdict == DRIFT:
			drift.append(str(entry.get(str(spec["name"]), "")))
	return {"blocked": blocked, "drift": drift}


static func remember(save: LeagueSave, names: Array) -> void:
	remember_kind("club", save, names)


static func remember_kind(kind: String, save: LeagueSave, names: Array) -> void:
	if save != null:
		_drift[kind + "|" + save.path] = names.duplicate()


static func drift_for(save: LeagueSave) -> Array:
	return drift_for_kind("club", save)


static func drift_for_kind(kind: String, save: LeagueSave) -> Array:
	if save == null:
		return []
	return (_drift.get(kind + "|" + save.path, []) as Array).duplicate()


static func dismiss(save: LeagueSave) -> void:
	dismiss_kind("club", save)


static func dismiss_kind(kind: String, save: LeagueSave) -> void:
	if save != null:
		_drift.erase(kind + "|" + save.path)


static func entries(save: LeagueSave) -> Array:
	return entries_kind(save, META_KEY)


static func entries_kind(save: LeagueSave, meta_key: String) -> Array:
	if save == null:
		return []
	var json := JSON.new()
	if json.parse(str(save.meta.get(meta_key, "[]"))) != OK or not json.data is Array:
		return []
	return json.data


static func judge(entry: Dictionary, read: Dictionary) -> String:
	return judge_kind(entry, read, "custom_club_id", "club")


static func judge_kind(entry: Dictionary, read: Dictionary, id_key: String,
		doc_key: String) -> String:
	if not bool(read.get("ok", false)):
		return BLOCKED
	var doc: Dictionary = read.get(doc_key, {})
	if str(doc.get("id", "")) != str(entry.get(id_key, "")):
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
	return message_kind(blocked, "club_name", "club")


static func message_kind(blocked: Array, name_key: String, noun: String) -> String:
	var parts := PackedStringArray()
	for raw in blocked:
		var item: Dictionary = raw
		var key := name_key
		var word := noun
		if str(item.get("kind", "")) == "competition":
			key = "competition_name"
			word = "competition"
		var why := str(item["reason"])
		if why != "is missing":
			why = "is invalid: " + why
		parts.append("custom %s \"%s\" %s (%s)" % [word, str(item.get(key, "")), why,
			str(item["path"])])
	return "; ".join(parts)


static func drift_notice(names: Array) -> String:
	return drift_notice_kind(names, "club")


static func all_drift_notice(save: LeagueSave) -> String:
	if save == null:
		return ""
	var clubs := drift_for_kind("club", save)
	var competitions := drift_for_kind("competition", save)
	if clubs.is_empty() and competitions.is_empty():
		return ""
	if clubs.is_empty():
		return drift_notice_kind(competitions, "competition")
	if competitions.is_empty():
		return drift_notice_kind(clubs, "club")
	var club_names := PackedStringArray()
	for name in clubs:
		club_names.append("\"%s\"" % str(name))
	var comp_names := PackedStringArray()
	for name2 in competitions:
		comp_names.append("\"%s\"" % str(name2))
	return "Custom clubs %s and custom competitions %s were edited since this save started. This save keeps its copy." % [
		", ".join(club_names), ", ".join(comp_names)]


static func drift_notice_kind(names: Array, noun: String) -> String:
	if names.is_empty():
		return ""
	var quoted := PackedStringArray()
	for n in names:
		quoted.append("\"%s\"" % str(n))
	var verb: String = "was" if names.size() == 1 else "were"
	return "Custom %s %s %s edited since this save started. This save keeps its copy." % [
		noun, ", ".join(quoted), verb]
