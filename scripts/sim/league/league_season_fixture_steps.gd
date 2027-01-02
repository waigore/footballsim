class_name LeagueSeasonFixtureSteps
extends RefCounted


static func is_custom_ref(raw: Variant) -> bool:
	return LeagueSeasonCustom.is_custom_ref(raw)


static func build_for_context(ctx: Dictionary, cid: String, index: int) -> Dictionary:
	var comp_rules := LeagueSeasonCustom.rules_for(ctx, cid, str(ctx["saved_mode"]))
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
	if not _split_schedule(cid):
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
		var scottish_rules := rules
		if competition_id == "SPL":
			scottish_rules = _cap_split(rules, TwoBandSplit.ROUNDS)
		return ScottishSchedule.build(mode, scottish_rules, seed, competition_id, align_years)
	if KoreaSchedule.handles(competition_id):
		return KoreaSchedule.build(mode, rules, seed, competition_id, align_years)
	if SwissSchedule.handles(competition_id):
		var swiss_rules := rules
		if competition_id == "SSL":
			swiss_rules = _cap_split(rules, TwoBandSplit.ROUNDS)
		return SwissSchedule.build(mode, swiss_rules, seed, competition_id, align_years)
	if DanishSplit.META.has(competition_id):
		return FixtureCalendar.build(mode, _cap_split(rules, DanishSplit.ROUNDS),
			seed, competition_id, align_years)
	if AustrianSplit.ABL == competition_id:
		return FixtureCalendar.build(mode, _cap_split(rules, AustrianSplit.ROUNDS),
			seed, competition_id, align_years)
	if IsraeliSplit.META.has(competition_id):
		var rounds: int = 10 if competition_id == "IPL" else 7
		return FixtureCalendar.build(mode, _cap_split(rules, rounds),
			seed, competition_id, align_years)
	if CzechSplit.CZ1 == competition_id:
		return FixtureCalendar.build(mode, _cap_split(rules, CzechSplit.ROUNDS),
			seed, competition_id, align_years)
	if RulesSplit.handles(competition_id, rules):
		return RulesSplit.pre_split(mode, rules, seed, competition_id, align_years)
	if ArgentinaSchedule.is_zoned(competition_id, rules) and mode != "real":
		return ArgentinaSchedule.build(competition_id, rules, seed)
	if LeagueGroups.grouped(rules) and mode != "real":
		return LeagueGroups.build(competition_id, rules, seed)["fixtures"]
	return FixtureCalendar.build(mode, rules, seed, competition_id, align_years)


static func _split_schedule(competition_id: String) -> bool:
	return DanishSplit.META.has(competition_id) or AustrianSplit.ABL == competition_id \
		or IsraeliSplit.META.has(competition_id) or CzechSplit.CZ1 == competition_id \
		or competition_id == "SPL" or competition_id == "SSL"


static func _cap_split(rules: Dictionary, rounds: int) -> Dictionary:
	var capped: Dictionary = rules.duplicate(true)
	var season_end := str(capped.get("season_end", ""))
	if season_end != "":
		capped["season_end"] = FixtureCalendar.add_days(season_end, -(rounds * 7 + 1))
	return capped


static func custom_fixtures(ctx: Dictionary, save: LeagueSave) -> Dictionary:
	var leagues: Array = ctx.get("custom_leagues", [])
	var base_index := (ctx["wanted"] as Array).size()
	for j in range(leagues.size()):
		var id := str(leagues[j])
		var cid := CustomCompetitionInstall.internal_id(id)
		var rules: Dictionary = save.rules_for(cid)
		if rules.is_empty():
			rules = LeagueSeasonCustom.rules_for(ctx, cid, str(ctx["saved_mode"]))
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
