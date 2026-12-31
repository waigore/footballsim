class_name LeagueSeasonStages
extends RefCounted


const INSTALL_BATCH := 120
const XI_BATCH := 1
const LISTS_BATCH := 2


static func install(ctx: Dictionary, index: int) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var entry: Dictionary = (ctx["built"] as Array)[index]
	var cid := str(entry["competition_id"])
	var fixtures: Array = entry["fixtures"]
	var states: Dictionary = ctx.get("install_states", {})
	ctx["install_states"] = states
	var state: Dictionary = states.get(index, {})
	var record: LeagueFixtures = season.record.fixtures
	if state.is_empty():
		if not record.install_start(cid):
			return {"ok": false, "error": "the fixtures could not be installed"}
		states[index] = {"next": 0, "season": season.save.season_index()}
		return {"ok": true, "again": true}
	var next_index := int(state["next"])
	if next_index < fixtures.size():
		var stop := mini(next_index + INSTALL_BATCH, fixtures.size())
		if not record.install_batch(fixtures, cid, next_index, stop, int(state["season"])):
			return {"ok": false, "error": "the fixtures could not be installed"}
		state["next"] = stop
		if stop < fixtures.size():
			return {"ok": true, "again": true}
	if not record.install_end(cid, false):
		return {"ok": false, "error": "the fixtures could not be installed"}
	states.erase(index)
	var rules: Dictionary = (ctx["rules_map"] as Dictionary).get(cid, {})
	if LeagueGroups.grouped(rules):
		if LeagueGroups.regional(cid):
			LeagueGroups.write_regional(cid, rules)
		else:
			var groups: Array
			if CustomCompetitionSchema.custom_id(cid) != "":
				groups = CustomCompetitionFixtures.group_split(cid, rules)
			else:
				groups = LeagueGroups.build(cid, rules, int(ctx["seed"]) + index * 97)["groups"]
			LeagueGroups.write_groups(cid, groups)
	return {"ok": true}


static func xi(ctx: Dictionary) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var state: Dictionary = ctx.get("xi_state", {})
	if state.is_empty():
		state = LineupSelection.begin_state()
		ctx["xi_state"] = state
	if not LineupSelection.step_state(state, XI_BATCH):
		return {"ok": true, "again": true}
	ctx["xi_state"] = {}
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules
	return {"ok": true}


static func squads(ctx: Dictionary) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var state: Dictionary = ctx.get("squads_state", {})
	if state.is_empty():
		state = {"bootstrapped": false, "market": {}}
		ctx["squads_state"] = state
	if not bool(state.get("bootstrapped", false)):
		SquadListBootstrap.bootstrap(season.save)
		state["bootstrapped"] = true
		return {"ok": true, "again": true}
	if (state["market"] as Dictionary).is_empty():
		state["market"] = MarketListsSubmitAll.submit_all_state(str(ctx["first"]))
		return {"ok": true, "again": true}
	if not MarketListsSubmitAll.submit_all_step(state["market"], LISTS_BATCH):
		return {"ok": true, "again": true}
	ctx["squads_state"] = {}
	return {"ok": true}
