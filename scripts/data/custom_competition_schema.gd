class_name CustomCompetitionSchema
extends RefCounted


const FORMAT := "footballsim.custom_competition"
const VERSION := 1
const KINDS := ["league", "cup", "supercup"]
const CODE_PATTERN := "^[A-Z0-9]{2,5}$"
const ACCENT_PATTERN := "^#[0-9a-fA-F]{6}$"
const CUSTOM_PREFIX := "custom:"


static func validate(doc: Variant, expected_id: String = "", ctx: Dictionary = {}) -> Dictionary:
	if not doc is Dictionary:
		return result(["file: the file is not a JSON object"], [], {})
	var comp: Dictionary = (doc as Dictionary).duplicate(true)
	var head := _header(comp, expected_id)
	if not head.is_empty():
		return result(head, [], comp)
	var full := context(ctx)
	var errors: Array = []
	var warnings: Array = []
	var kind := str(comp.get("kind", ""))
	errors.append_array(_identity(comp.get("identity")))
	if not KINDS.has(kind):
		errors.append("kind: must be one of %s" % ", ".join(KINDS))
		return result(errors, warnings, comp)
	if not comp.get("rules") is Dictionary:
		errors.append("rules: missing")
		return result(errors, warnings, comp)
	var linked := CustomCompetitionLinks.validate(comp, full)
	errors.append_array(linked["errors"])
	warnings.append_array(linked["warnings"])
	if kind == "league":
		errors.append_array(CustomCompetitionLeagueRules.validate(comp["rules"], full))
	else:
		errors.append_array(CustomCompetitionCupRules.validate(comp["rules"], kind, full))
		errors.append_array(CustomCompetitionEntrants.validate(comp, full))
	var slots := CustomCompetitionParticipants.validate(comp, full)
	errors.append_array(slots["errors"])
	warnings.append_array(slots["warnings"])
	for raw in comp.get("participants", []):
		if raw is Dictionary and str((raw as Dictionary).get("kind", "")) == "inline_club":
			var inline: Variant = (raw as Dictionary).get("club")
			if inline is Dictionary and int((inline as Dictionary).get("version", 0)) == 1:
				(inline as Dictionary).erase("finance_overrides")
	return result(errors, warnings, comp)


static func result(errors: Array, warnings: Array, comp: Dictionary) -> Dictionary:
	return {"ok": errors.is_empty(), "errors": errors, "warnings": warnings, "competition": comp}


static func context(ctx: Dictionary) -> Dictionary:
	var out := ctx.duplicate()
	if not out.get("catalogue") is Dictionary:
		out["catalogue"] = CustomCompetitionCatalogue.shipped()
	if not out.get("library") is Dictionary:
		out["library"] = {}
	if not out.get("custom_clubs") is Dictionary:
		out["custom_clubs"] = CustomCompetitionCatalogue.saved_clubs()
	return out


static func _header(comp: Dictionary, expected_id: String) -> Array:
	if str(comp.get("format", "")) != FORMAT:
		return ["format: this is not a Footballsim custom competition file (expected %s)" % FORMAT]
	if not CustomClubSchema.whole(comp.get("version")):
		return ["version: must be a whole number"]
	var version := int(comp["version"])
	if version > VERSION:
		return ["version: %d is newer than this game supports (%d)" % [version, VERSION]]
	if version < 1:
		return ["version: %d is not a valid version" % version]
	var id := str(comp.get("id", ""))
	if not CustomClubSchema.is_uuid(id):
		return ["id: must be a lowercase UUID v4"]
	if expected_id != "" and id != expected_id:
		return ["id: %s does not match the file name %s" % [id, expected_id]]
	return []


static func _identity(raw: Variant) -> Array:
	if not raw is Dictionary:
		return ["identity: missing"]
	var block: Dictionary = raw
	var errors: Array = []
	for key in ["name", "short", "country"]:
		if str(block.get(key, "")).strip_edges() == "":
			errors.append("identity.%s: must not be empty" % key)
	if not CustomClubSchema.matches(str(block.get("code", "")), CODE_PATTERN):
		errors.append("identity.code: must be 2 to 5 capital letters or digits")
	if not CustomClubSchema.matches(str(block.get("accent", "")), ACCENT_PATTERN):
		errors.append("identity.accent: must be a hex colour like #1f7a4c")
	var region := str(block.get("region", ""))
	var known := LeagueRegions.regions().map(func(r): return str((r as Dictionary).get("id", "")))
	if not known.has(region):
		errors.append("identity.region: must be one of %s" % ", ".join(known))
	else:
		var home := LeagueRegions.region_id(str(block.get("country", "")))
		if home != "" and home != region:
			errors.append("identity.region: %s sits in %s, not %s" % [
				str(block.get("country", "")), home, region])
	return errors


static func custom_id(ref: String) -> String:
	return ref.trim_prefix(CUSTOM_PREFIX) if ref.begins_with(CUSTOM_PREFIX) else ""


static func ref_for(id: String) -> String:
	return CUSTOM_PREFIX + id


static func rules_of(ref: String, ctx: Dictionary) -> Dictionary:
	var own := custom_id(ref)
	if own != "":
		var doc: Variant = (ctx.get("library", {}) as Dictionary).get(own)
		return (doc as Dictionary).get("rules", {}) if doc is Dictionary else {}
	var row: Variant = ((ctx.get("catalogue", {}) as Dictionary).get("competitions", {}) \
		as Dictionary).get(ref)
	return (row as Dictionary).get("rules", {}) if row is Dictionary else {}


static func kind_of(ref: String, ctx: Dictionary) -> String:
	var own := custom_id(ref)
	if own != "":
		var doc: Variant = (ctx.get("library", {}) as Dictionary).get(own)
		return str((doc as Dictionary).get("kind", "")) if doc is Dictionary else ""
	var row: Variant = ((ctx.get("catalogue", {}) as Dictionary).get("competitions", {}) \
		as Dictionary).get(ref)
	return str((row as Dictionary).get("kind", "")) if row is Dictionary else ""


static func club_count(ref: String, ctx: Dictionary) -> int:
	var own := custom_id(ref)
	if own != "":
		var doc: Variant = (ctx.get("library", {}) as Dictionary).get(own)
		if not doc is Dictionary:
			return 0
		var slots: Variant = (doc as Dictionary).get("participants", [])
		return (slots as Array).size() if slots is Array else 0
	var row: Variant = ((ctx.get("catalogue", {}) as Dictionary).get("competitions", {}) \
		as Dictionary).get(ref)
	return ((row as Dictionary).get("clubs", []) as Array).size() if row is Dictionary else 0


static func canonical_text(comp: Dictionary) -> String:
	return CustomClubSchema.canonical_text(comp)


static func fingerprint(comp: Dictionary) -> String:
	return CustomClubSchema.fingerprint(comp)
