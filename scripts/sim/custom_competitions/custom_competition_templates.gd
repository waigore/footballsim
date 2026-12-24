class_name CustomCompetitionTemplates
extends RefCounted


const STANDALONE := {"mode": "standalone"}


static func from_competition(competition_id: String, link: Dictionary = STANDALONE,
		seed: int = 0, ctx: Dictionary = {}) -> Dictionary:
	var full := CustomCompetitionSchema.context(ctx)
	var row: Variant = (full["catalogue"]["competitions"] as Dictionary).get(competition_id)
	if not row is Dictionary or not CustomCompetitionCatalogue.PLAYABLE.has(
			str((row as Dictionary).get("kind", ""))):
		return {}
	var source: Dictionary = row
	var kind := str(source["kind"])
	var comp := CustomCompetitionDefaults.shell(kind, str(source["name"]), str(source["country"]))
	comp["identity"]["short"] = str(source.get("short", source["name"]))
	comp["identity"]["code"] = CustomCompetitionDefaults.code_of(competition_id)
	comp["link"] = link.duplicate(true)
	comp["rules"] = (source["rules"] as Dictionary).duplicate(true)
	if kind == "league":
		_league(comp, source, full)
	else:
		_cup(comp["rules"])
		comp["entrant_sources"] = CustomCompetitionSources.build(comp, full, seed)
	return comp


static func templates(ctx: Dictionary = {}) -> Array:
	var full := CustomCompetitionSchema.context(ctx)
	var out: Array = []
	for cid in CustomCompetitionCatalogue.playable(full["catalogue"]):
		var row: Dictionary = full["catalogue"]["competitions"][cid]
		out.append({"id": str(cid), "name": str(row.get("name", "")),
			"country": str(row.get("country", "")), "kind": str(row.get("kind", ""))})
	return out


static func _league(comp: Dictionary, source: Dictionary, ctx: Dictionary) -> void:
	var rules: Dictionary = comp["rules"]
	rules["clubs"] = (source["clubs"] as Array).size() / maxi(int(rules.get("groups", 1)), 1)
	for club in source["clubs"]:
		(comp["participants"] as Array).append({"kind": "existing_club", "club_id": str(club)})
	var zero: Array = []
	if not CustomCompetitionLinks.has_parent(comp, ctx):
		zero.append_array(CustomCompetitionLinks.TOP_KEYS)
	if not CustomCompetitionLinks.has_child(comp, ctx):
		zero.append_array(CustomCompetitionLinks.BOTTOM_KEYS)
	if str((comp["link"] as Dictionary).get("mode", "")) != "replace_tier":
		zero.append_array(CustomCompetitionLinks.CONTINENTAL_KEYS)
	for key in zero:
		if rules.has(key):
			rules[key] = 0


static func _cup(rules: Dictionary) -> void:
	rules["europe"] = {}
	for key in CustomCompetitionCupRules.CONTINENTAL_KEYS:
		rules.erase(key)
	var entrants: Dictionary = rules.get("entrants", {})
	var alive := 0
	for raw in rules.get("rounds", []):
		var row: Dictionary = raw
		var field := alive + int(entrants.get(str(row.get("id", "")), 0))
		if str(row.get("id", "")) == CustomCompetitionCupRules.GROUP_ROUND \
				and rules.get("group_stage") is Dictionary:
			var block: Dictionary = rules["group_stage"]
			alive = int(block.get("groups", 0)) * int(block.get("advance", 0))
			continue
		if not row.has("ties"):
			row["ties"] = field / 2
		alive = int(row["ties"])
