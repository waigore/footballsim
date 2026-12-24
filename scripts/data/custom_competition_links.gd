class_name CustomCompetitionLinks
extends RefCounted


const MODES := ["standalone", "attach_below", "replace_tier"]
const TOP_KEYS := ["promotion_places", "promotion_playoff_places"]
const BOTTOM_KEYS := ["relegation_places", "relegation_playoff_places", "playout_places"]
const CONTINENTAL_KEYS := ["ucl_places", "uel_places", "uecl_places", "europe_playoff_places"]


static func validate(comp: Dictionary, ctx: Dictionary) -> Dictionary:
	var out := {"errors": [], "warnings": []}
	if not comp.get("link") is Dictionary:
		out["errors"].append("link: missing")
		return out
	var link: Dictionary = comp["link"]
	var mode := str(link.get("mode", ""))
	if not MODES.has(mode):
		out["errors"].append("link.mode: must be one of %s" % ", ".join(MODES))
		return out
	if str(comp.get("kind", "")) != "league" and mode != "standalone":
		out["errors"].append("link.mode: only a league can join a pyramid; cups and supercups "
			+ "stand alone")
		return out
	out["errors"].append_array(_mode(comp, link, mode, ctx))
	if not out["errors"].is_empty() or str(comp.get("kind", "")) != "league":
		return out
	out["errors"].append_array(_boundary(comp, mode, ctx))
	out["warnings"].append_array(_mismatch(comp, ctx))
	return out


static func _mode(comp: Dictionary, link: Dictionary, mode: String, ctx: Dictionary) -> Array:
	var parent := str(link.get("parent", ""))
	var replaces := str(link.get("replaces", ""))
	var cat: Dictionary = ctx["catalogue"]
	if mode != "attach_below" and parent != "":
		return ["link.parent: only an attach_below league names a parent"]
	if mode != "replace_tier" and replaces != "":
		return ["link.replaces: only a replace_tier league names the tier it replaces"]
	var country := str((comp.get("identity", {}) as Dictionary).get("country", "")) \
		if comp.get("identity") is Dictionary else ""
	if mode == "replace_tier":
		if CustomCompetitionCatalogue.tier_index(cat, replaces) < 0:
			return ["link.replaces: %s is not a shipped league tier" % replaces]
		return _country(cat, replaces, country)
	if mode != "attach_below":
		return []
	var own := CustomCompetitionSchema.custom_id(parent)
	if own == "":
		if not CustomCompetitionCatalogue.is_bottom(cat, parent):
			return ["link.parent: %s is not the bottom tier of a shipped pyramid" % parent]
		return _country(cat, parent, country)
	if own == str(comp.get("id", "")):
		return ["link.parent: a league cannot sit below itself"]
	var doc: Variant = (ctx["library"] as Dictionary).get(own)
	if not doc is Dictionary or str((doc as Dictionary).get("kind", "")) != "league":
		return ["link.parent: %s is not a saved custom league" % parent]
	return _cycle(comp, ctx)


static func _country(cat: Dictionary, tier: String, country: String) -> Array:
	var home := CustomCompetitionCatalogue.country_of_tier(cat, tier)
	if home != country:
		return ["identity.country: %s belongs to %s, so the league must too" % [tier, home]]
	return []


static func _cycle(comp: Dictionary, ctx: Dictionary) -> Array:
	var start := str(comp.get("id", ""))
	var seen := {start: true}
	var cursor: Variant = comp
	while cursor is Dictionary:
		var link: Variant = (cursor as Dictionary).get("link", {})
		var parent := str((link as Dictionary).get("parent", "")) if link is Dictionary else ""
		var next := CustomCompetitionSchema.custom_id(parent)
		if next == "":
			return []
		if seen.has(next):
			return ["link.parent: the custom pyramid loops back through %s" % next]
		seen[next] = true
		cursor = (ctx["library"] as Dictionary).get(next)
	return []


static func anchor(comp: Dictionary, ctx: Dictionary) -> String:
	var cursor: Variant = comp
	for _step in range((ctx.get("library", {}) as Dictionary).size() + 1):
		var link: Variant = (cursor as Dictionary).get("link", {}) if cursor is Dictionary else {}
		if not link is Dictionary:
			return ""
		if str((link as Dictionary).get("mode", "")) == "replace_tier":
			return str((link as Dictionary).get("replaces", ""))
		var parent := str((link as Dictionary).get("parent", ""))
		var next := CustomCompetitionSchema.custom_id(parent)
		if next == "":
			return parent
		cursor = (ctx["library"] as Dictionary).get(next)
	return ""


static func has_parent(comp: Dictionary, ctx: Dictionary) -> bool:
	var link: Dictionary = comp.get("link", {})
	match str(link.get("mode", "")):
		"attach_below":
			return true
		"replace_tier":
			return CustomCompetitionCatalogue.tier_index(ctx["catalogue"],
				str(link.get("replaces", ""))) > 0
	return false


static func has_child(comp: Dictionary, ctx: Dictionary) -> bool:
	var link: Dictionary = comp.get("link", {})
	if str(link.get("mode", "")) == "replace_tier" and not CustomCompetitionCatalogue.is_bottom(
			ctx["catalogue"], str(link.get("replaces", ""))):
		return true
	return not children(comp, ctx).is_empty()


static func children(comp: Dictionary, ctx: Dictionary) -> Array:
	var own := CustomCompetitionSchema.ref_for(str(comp.get("id", "")))
	var out: Array = []
	var library: Dictionary = ctx.get("library", {})
	for id in library:
		var doc: Variant = library[id]
		if str(id) == str(comp.get("id", "")) or not doc is Dictionary:
			continue
		var link: Variant = (doc as Dictionary).get("link", {})
		if link is Dictionary and str((link as Dictionary).get("parent", "")) == own:
			out.append(doc)
	return out


static func _boundary(comp: Dictionary, mode: String, ctx: Dictionary) -> Array:
	var rules: Dictionary = comp["rules"]
	var errors: Array = []
	if not has_parent(comp, ctx):
		for key in TOP_KEYS:
			if int(rules.get(key, 0)) != 0:
				errors.append("rules.%s: must be 0 because no league sits above this one" % key)
	if not has_child(comp, ctx):
		for key in BOTTOM_KEYS:
			if int(rules.get(key, 0)) != 0:
				errors.append("rules.%s: must be 0 because no league sits below this one" % key)
	if mode != "replace_tier":
		for key in CONTINENTAL_KEYS:
			if int(rules.get(key, 0)) != 0:
				errors.append("rules.%s: must be 0; only a league that replaces a shipped tier "
					% key + "keeps continental places")
	return errors


static func parent_rules(comp: Dictionary, ctx: Dictionary) -> Dictionary:
	var link: Dictionary = comp.get("link", {})
	var cat: Dictionary = ctx["catalogue"]
	if str(link.get("mode", "")) == "attach_below":
		return CustomCompetitionSchema.rules_of(str(link.get("parent", "")), ctx)
	var replaces := str(link.get("replaces", ""))
	var index := CustomCompetitionCatalogue.tier_index(cat, replaces)
	if str(link.get("mode", "")) != "replace_tier" or index <= 0:
		return {}
	var chain: Array = (cat["chains"] as Dictionary)[
		CustomCompetitionCatalogue.country_of_tier(cat, replaces)]
	return CustomCompetitionSchema.rules_of(str(chain[index - 1]), ctx)


static func _mismatch(comp: Dictionary, ctx: Dictionary) -> Array:
	if not has_parent(comp, ctx):
		return []
	var up := int((comp["rules"] as Dictionary).get("promotion_places", 0))
	var down := int(parent_rules(comp, ctx).get("relegation_places", 0))
	if up == down:
		return []
	return ["rules.promotion_places: %d go up but the league above sends %d down; each season "
		% [up, down] + "uses the smaller count (%d)" % mini(up, down)]
