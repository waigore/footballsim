extends RefCounted

const U = preload("res://tools/custom_club/util.gd")
const Catalog = preload("res://tools/custom_club/catalog.gd")
const Drafts = preload("res://tools/custom_club/drafts.gd")
const Preview = preload("res://tools/custom_club/preview.gd")
const Verify = preload("res://tools/custom_club/verify.gd")
const VERBS := ["catalog", "list", "init", "update", "squad", "preview", "validate", "save",
	"verify"]


static func run(verb: String, options: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if verb == "":
		return {"ok": false, "verb": "", "error": "missing verb (verbs: %s)"
			% ", ".join(PackedStringArray(VERBS))}
	match verb:
		"catalog":
			out = Catalog.build()
		"list":
			out = list_clubs()
		"init":
			out = Drafts.init_draft(options)
		"update":
			out = Drafts.update_draft(options)
		"squad":
			out = Drafts.squad_op(options)
		"preview":
			out = Preview.build(options)
		"validate":
			out = Drafts.validate_draft(options)
		"save":
			out = Drafts.save_draft(options)
		"verify":
			out = Verify.run(options)
		_:
			return {"ok": false, "verb": verb, "error": "unknown verb '%s' (verbs: %s)"
				% [verb, ", ".join(PackedStringArray(VERBS))]}
	if not out.has("verb"):
		out["verb"] = verb
	if not out.has("ok"):
		out["ok"] = false
	return out


static func list_clubs() -> Dictionary:
	var listed := CustomClubStore.list()
	var clubs: Array = []
	for raw in listed.get("clubs", []):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var club: Dictionary = entry.get("club", {}) if entry.get("club") is Dictionary else {}
		var summary := U.club_summary(club)
		clubs.append({
			"id": str(summary.get("id", "")),
			"name": str(summary.get("name", "")),
			"abbr": str(summary.get("abbr", "")),
			"nation": str(summary.get("nation", "")),
			"stature": str(summary.get("stature", "")),
			"squad_size": int((summary.get("squad", {}) as Dictionary).get("count", 0)),
			"avg_ovr": int((summary.get("squad", {}) as Dictionary).get("average_ovr", 0)),
			"fingerprint": str(entry.get("fingerprint", "")),
			"path": str(entry.get("path", "")),
			"legacy_finance_overrides": bool(entry.get("legacy_finance_overrides", false)),
		})
	var invalid: Array = []
	for raw in listed.get("invalid", []):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		invalid.append({"file": str(entry.get("file", "")),
			"path": str(entry.get("path", "")),
			"errors": (entry.get("errors", []) as Array).duplicate()})
	return {"ok": true, "verb": "list", "clubs": clubs, "invalid": invalid,
		"count": clubs.size()}
