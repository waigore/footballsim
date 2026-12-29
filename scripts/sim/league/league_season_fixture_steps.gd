class_name LeagueSeasonFixtureSteps
extends RefCounted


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


static func build_for_context(ctx: Dictionary, cid: String, index: int) -> Dictionary:
	var comp_rules := LeagueRules.defaults(str(ctx["saved_mode"]), "", cid)
	if CustomCompetitionSchema.custom_id(cid) != "":
		for raw in ctx.get("custom_docs", []):
			if str((raw as Dictionary).get("id", "")) == CustomCompetitionSchema.custom_id(cid):
				comp_rules = CustomCompetitionInstall.build_league_rules(
					(raw as Dictionary)["doc"], str(ctx["saved_mode"]), cid)
				break
	var info := {"mode": "opening", "years": 0}
	var start := str(ctx.get("season_start", ""))
	if SeasonStart.valid(start):
		info = SeasonStart.apply_epoch(comp_rules, cid, start)
	(ctx["align"] as Dictionary)[cid] = info
	var fixtures := build_fixtures(str(ctx["saved_mode"]), comp_rules,
		int(ctx["seed"]) + index * 97, cid, int(info.get("years", 0)))
	if fixtures.is_empty():
		return {"ok": false, "error": "the fixtures could not be built for %s" % cid}
	comp_rules["season_start"] = str(fixtures[0]["kickoff"])
	comp_rules["season_end"] = str(fixtures[fixtures.size() - 1]["kickoff"])
	var first := str(ctx["first"])
	if first == "" or str(fixtures[0]["kickoff"]) < first:
		first = str(fixtures[0]["kickoff"])
	ctx["first"] = first
	(ctx["built"] as Array).append({"competition_id": cid, "fixtures": fixtures})
	(ctx["rules_map"] as Dictionary)[cid] = comp_rules
	return {"ok": true}


static func build_fixtures(mode: String, rules: Dictionary, seed: int,
		competition_id: String, align_years: int = 0) -> Array:
	if CustomCompetitionSchema.custom_id(competition_id) != "":
		return CustomCompetitionFixtures.custom_fixtures(mode, rules, seed, competition_id)
	if ScottishSchedule.handles(competition_id):
		return ScottishSchedule.build(mode, rules, seed, competition_id, align_years)
	if KoreaSchedule.handles(competition_id):
		return KoreaSchedule.build(mode, rules, seed, competition_id, align_years)
	if SwissSchedule.handles(competition_id):
		return SwissSchedule.build(mode, rules, seed, competition_id, align_years)
	if RulesSplit.handles(competition_id, rules):
		return RulesSplit.pre_split(mode, rules, seed, competition_id, align_years)
	if ArgentinaSchedule.is_zoned(competition_id, rules) and mode != "real":
		return ArgentinaSchedule.build(competition_id, rules, seed)
	if LeagueGroups.grouped(rules) and mode != "real":
		return LeagueGroups.build(competition_id, rules, seed)["fixtures"]
	return FixtureCalendar.build(mode, rules, seed, competition_id, align_years)


static func custom_fixtures(ctx: Dictionary, save: LeagueSave) -> Dictionary:
	var leagues: Array = ctx.get("custom_leagues", [])
	var base_index := (ctx["wanted"] as Array).size()
	for j in range(leagues.size()):
		var id := str(leagues[j])
		var cid := CustomCompetitionInstall.internal_id(id)
		var rules: Dictionary = save.rules_for(cid)
		if rules.is_empty():
			var doc: Dictionary = {}
			for raw in ctx.get("custom_docs", []):
				if str((raw as Dictionary).get("id", "")) == id:
					doc = (raw as Dictionary)["doc"]
			rules = CustomCompetitionInstall.build_league_rules(doc,
				str(ctx["saved_mode"]), cid)
		var fixtures := CustomCompetitionFixtures.custom_fixtures(str(ctx["saved_mode"]), rules,
			int(ctx["seed"]) + (base_index + j) * 97, cid)
		if fixtures.is_empty():
			return {"ok": false, "error": "the fixtures could not be built for %s" % cid}
		rules["season_start"] = str(fixtures[0]["kickoff"])
		rules["season_end"] = str(fixtures[fixtures.size() - 1]["kickoff"])
		CustomCompetitionInstall.write_rules(cid, rules)
		var first := str(ctx["first"])
		if first == "" or str(fixtures[0]["kickoff"]) < first:
			first = str(fixtures[0]["kickoff"])
		ctx["first"] = first
		(ctx["built"] as Array).append({"competition_id": cid, "fixtures": fixtures})
		(ctx["rules_map"] as Dictionary)[cid] = rules
	return {"ok": true}


static func write_groups(competition_id: String, groups: Array) -> void:
	LeagueGroups.write_groups(competition_id, groups)
