class_name LeagueSeasonCustom
extends RefCounted


static func prepare(ctx: Dictionary) -> Dictionary:
	var raw_comps: Array = (ctx["competitions"] as Array).duplicate()
	var selections: Array = (ctx.get("custom_competitions", []) as Array).duplicate()
	for entry in raw_comps.duplicate():
		if is_custom_ref(entry):
			if not selections.has(entry):
				selections.append(entry)
			raw_comps.erase(entry)
	ctx["custom_competitions"] = selections
	var prepared := CustomCompetitionSelection.prepare(selections, raw_comps)
	if not bool(prepared.get("ok", false)):
		return {"ok": false, "error": str(prepared.get("error", "")), "shipped": []}
	ctx["custom_docs"] = prepared["docs"]
	ctx["custom_leagues"] = prepared["leagues"]
	return {"ok": true, "shipped": prepared["shipped"]}


static func is_custom_ref(raw: Variant) -> bool:
	if raw is Dictionary:
		var row: Dictionary = raw
		return row.has("format") or row.has("doc") or row.has("competition") \
			or str(row.get("id", "")).begins_with("custom:")
	var text := str(raw)
	if text.begins_with("custom:"):
		return true
	if PLDatabase.row("SELECT 1 AS n FROM competition WHERE id = ?;", [text]).is_empty() \
			and FileAccess.file_exists(CustomCompetitionStore.path_for(text)):
		return true
	return false


static func rules_for(ctx: Dictionary, cid: String, mode: String) -> Dictionary:
	var own := CustomCompetitionSchema.custom_id(cid)
	if own == "":
		return LeagueRules.defaults(mode, "", cid)
	var found: Variant = _find_doc(ctx, own)
	if found is Dictionary:
		return CustomCompetitionInstall.build_league_rules(found as Dictionary, mode, cid)
	return LeagueRules.defaults(mode, "", cid)


static func fixtures(ctx: Dictionary, save: LeagueSave) -> Dictionary:
	var leagues: Array = ctx.get("custom_leagues", [])
	var base_index := (ctx["wanted"] as Array).size()
	for j in range(leagues.size()):
		var id := str(leagues[j])
		var cid := CustomCompetitionInstall.internal_id(id)
		var rules: Dictionary = save.rules_for(cid)
		if rules.is_empty():
			var found: Variant = _find_doc(ctx, id)
			var doc: Dictionary = found if found is Dictionary else {}
			rules = CustomCompetitionInstall.build_league_rules(doc,
				str(ctx["saved_mode"]), cid)
		var built := CustomCompetitionFixtures.custom_fixtures(str(ctx["saved_mode"]), rules,
			int(ctx["seed"]) + (base_index + j) * 97, cid)
		if built.is_empty():
			return {"ok": false, "error": "the fixtures could not be built for %s" % cid}
		rules["season_start"] = str(built[0]["kickoff"])
		rules["season_end"] = str(built[built.size() - 1]["kickoff"])
		CustomCompetitionInstall.write_rules(cid, rules)
		var first := str(ctx["first"])
		if first == "" or str(built[0]["kickoff"]) < first:
			first = str(built[0]["kickoff"])
		ctx["first"] = first
		(ctx["built"] as Array).append({"competition_id": cid, "fixtures": built})
		(ctx["rules_map"] as Dictionary)[cid] = rules
	return {"ok": true}


static func _find_doc(ctx: Dictionary, id: String) -> Variant:
	for raw in ctx.get("custom_docs", []):
		if str((raw as Dictionary).get("id", "")) == id:
			return (raw as Dictionary)["doc"]
	return null
