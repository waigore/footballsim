class_name SeasonBootstrap
extends RefCounted


static func create(name: String, rules: Dictionary, seed: int = 0,
		competitions: Array = ["PL"], status: String = "in_progress",
		placements: Array = [], custom_competitions: Array = [],
		full: Variant = null) -> LeagueSave:
	var state := SeasonBootstrapRun.begin(name, rules, seed, competitions, status,
		placements, custom_competitions, full)
	while not SeasonBootstrapRun.step(state, -1):
		pass
	if not bool(state.get("ok", true)):
		# gd-tools: no cover start
		LeagueSave.last_error = str(state.get("error", ""))
		return null
		# gd-tools: no cover end
	return state["save"] as LeagueSave


static func seed_save(save: LeagueSave, plan: Array = []) -> Dictionary:
	var state := SeedSaveRun.begin(save, plan)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	while not SeedSaveRun.step(state, -1):
		pass
	if not bool(state.get("ok", true)):
		# gd-tools: no cover start
		PLDatabase.transaction("ROLLBACK;")
		return state["result"]
		# gd-tools: no cover end
	PLDatabase.transaction("COMMIT;")
	return state["result"]


static func resume(save: LeagueSave) -> void:
	LeaguePlayerInterest.sweep_orphans_static()
	MarketTick.invalidate()
	MarketShortlist.reset()
	JobBootstrap.ensure(save)
	ClubLinkSeed.ensure(save)
