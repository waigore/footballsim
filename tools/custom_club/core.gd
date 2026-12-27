extends RefCounted

const U = preload("res://tools/custom_club/util.gd")
const Catalog = preload("res://tools/custom_club/catalog.gd")
const Drafts = preload("res://tools/custom_club/drafts.gd")
const Preview = preload("res://tools/custom_club/preview.gd")
const Verify = preload("res://tools/custom_club/verify.gd")
const VERBS := ["catalog", "list", "init", "update", "squad", "preview", "validate", "save",
	"verify"]
const FLAG_SPECS := {
	"catalog": {},
	"list": {},
	"init": {"name": "value", "stature": "value", "nation": "value", "seed": "value",
		"id": "value", "edit": "value", "clone": "value", "draft": "value", "force": "flag"},
	"update": {"draft": "value", "json": "value", "set": "multi", "style-preset": "value",
		"manager-preset": "value", "auto-colours": "value"},
	"squad": {"draft": "value", "regenerate": "flag", "seed": "value", "add": "flag",
		"edit": "value", "remove": "value", "name": "value", "role": "value", "age": "value",
		"number": "value", "nationality": "value", "height": "value", "ovr": "value",
		"potential": "value", "subs": "value"},
	"preview": {"draft": "value", "competition": "value", "clubs": "value"},
	"validate": {"draft": "value", "competition": "value", "clubs": "value"},
	"save": {"draft": "value", "dry-run": "flag", "out": "value"},
	"verify": {"id": "value", "competition": "value", "slot": "value", "keep": "flag"},
}


static func execute(args: PackedStringArray) -> Dictionary:
	var argv: Array = []
	for arg in args:
		argv.append(str(arg))
	if argv.is_empty() or str(argv[0]).begins_with("--"):
		return U.fail("", "missing verb (verbs: %s)" % ", ".join(PackedStringArray(VERBS)), 2)
	var verb := str(argv[0])
	if not FLAG_SPECS.has(verb):
		return U.fail(verb, "unknown verb '%s' (verbs: %s)" % [verb,
			", ".join(PackedStringArray(VERBS))], 2)
	var spec: Dictionary = FLAG_SPECS[verb]
	var options: Dictionary = {}
	var i := 1
	while i < argv.size():
		var token := str(argv[i])
		if not token.begins_with("--") or token == "--":
			return U.fail(verb, "unexpected argument '%s'" % token, 2)
		var body := token.substr(2)
		var key := body
		var inline := ""
		var has_inline := false
		var eq := body.find("=")
		if eq >= 0:
			key = body.substr(0, eq)
			inline = body.substr(eq + 1)
			has_inline = true
		if not spec.has(key):
			return U.fail(verb, "unknown flag --%s" % key, 2)
		var kind := str(spec[key])
		if kind == "flag":
			if has_inline:
				return U.fail(verb, "--%s takes no value" % key, 2)
			options[key] = true
			i += 1
			continue
		var value := ""
		if has_inline:
			value = inline
			i += 1
		else:
			if i + 1 >= argv.size() or str(argv[i + 1]).begins_with("--"):
				return U.fail(verb, "--%s is missing its value" % key, 2)
			value = str(argv[i + 1])
			i += 2
		if kind == "multi":
			if not options.has(key):
				options[key] = [value]
			else:
				var held: Array = options[key]
				held.append(value)
				options[key] = held
		else:
			options[key] = value
	match verb:
		"catalog":
			return Catalog.build()
		"list":
			return list_clubs()
		"init":
			return Drafts.init_draft(options)
		"update":
			return Drafts.update_draft(options)
		"squad":
			return Drafts.squad_op(options)
		"preview":
			return Preview.run(options)
		"validate":
			return Drafts.validate_draft(options)
		"save":
			return Drafts.save_draft(options)
		"verify":
			return _legacy_verify(options)
	return U.fail(verb, "unknown verb '%s'" % verb, 2)


static func _legacy_verify(options: Dictionary) -> Dictionary:
	var raw: Dictionary = Verify.run(options)
	if raw.has("result"):
		return raw
	var result := raw.duplicate()
	if not result.has("errors"):
		result["errors"] = []
	if not result.has("warnings"):
		result["warnings"] = []
	return {"result": result, "exit": 0 if bool(result.get("ok", false)) else 1}


static func run(verb: String, options: Dictionary) -> Dictionary:
	if not FLAG_SPECS.has(verb):
		return U.fail(verb, "unknown verb '%s' (verbs: %s)" % [verb,
			", ".join(PackedStringArray(VERBS))], 2)
	var spec: Dictionary = FLAG_SPECS[verb]
	var args := PackedStringArray([verb])
	for raw_key in options:
		var key := str(raw_key)
		if not spec.has(key):
			return U.fail(verb, "unknown flag --%s" % key, 2)
		var kind := str(spec[key])
		var raw: Variant = options[raw_key]
		if kind == "flag":
			if raw is bool:
				if bool(raw):
					args.append("--" + key)
			elif str(raw).strip_edges().to_lower() in ["1", "true", "yes", "on"]:
				args.append("--" + key)
			continue
		if kind == "multi":
			if raw is Array:
				for item in (raw as Array):
					args.append("--" + key)
					args.append(str(item))
			else:
				args.append("--" + key)
				args.append(str(raw))
			continue
		args.append("--" + key)
		args.append(str(raw))
	return execute(args)


static func list_clubs() -> Dictionary:
	var listed := CustomClubStore.list()
	var clubs: Array = []
	for raw in listed.get("clubs", []):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var club: Dictionary = entry.get("club", {}) if entry.get("club") is Dictionary else {}
		var summary := U.summary(club)
		clubs.append({
			"id": str(summary.get("id", "")),
			"name": str(summary.get("name", "")),
			"abbr": str(summary.get("abbr", "")),
			"nation": str(summary.get("nation", "")),
			"stature": str(summary.get("stature", "")),
			"squad_size": int(summary.get("squad_size", 0)),
			"avg_ovr": int(summary.get("average_ovr", 0)),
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
	return U.reply("list", true, {"clubs": clubs, "invalid": invalid})
