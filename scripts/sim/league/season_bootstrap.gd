class_name SeasonBootstrap
extends RefCounted


static func create(name: String, rules: Dictionary, seed: int = 0,
		competitions: Array = ["PL"], status: String = "in_progress",
		placements: Array = [], custom_competitions: Array = []) -> LeagueSave:
	var save := LeagueSaveBoot.create(name, rules, seed, competitions, status)
	if save == null:
		# gd-tools: no cover start
		return null
		# gd-tools: no cover end
	LeagueSave.current = save
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var installed := CustomCompetitionInstall.apply(save, custom_competitions, rules)
	if not bool(installed.get("ok", false)):
		LeagueSave.last_error = "custom competitions could not be installed: %s" % str(
			installed.get("error", ""))
		LeagueSaveBoot.discard(save.path)
		return null
	var placed := CustomClubRewrite.apply(save, placements)
	if not bool(placed.get("ok", false)):
		LeagueSave.last_error = "custom clubs could not be placed: %s" % str(placed.get("error", ""))
		LeagueSaveBoot.discard(save.path)
		return null
	var plan: Array = (installed.get("plan", []) as Array).duplicate()
	plan.append_array(placed.get("plan", []))
	var seeded := seed_save(save, plan)
	if not bool(seeded.get("ok", false)):
		# gd-tools: no cover start
		LeagueSave.last_error = str(seeded.get("error", "the market could not be seeded"))
		LeagueSaveBoot.discard(save.path)
		return null
		# gd-tools: no cover end
	PLDatabase.transaction("COMMIT;")
	return save


static func seed_save(save: LeagueSave, plan: Array = []) -> Dictionary:
	var start := str(save.rules.get("season_start", ""))
	var contracts := MarketContracts.bootstrap(save, start)
	if not bool(contracts.get("ok", false)):
		# gd-tools: no cover start
		return {"ok": false, "error": "the contracts could not be written"}
		# gd-tools: no cover end
	var actives: Array = save.actives.duplicate()
	save.actives.append_array(CustomCompetitionInstall.installed_cup_ids(save))
	var money := MarketFinance.bootstrap(save)
	save.actives = actives
	if not bool(money.get("ok", false)):
		# gd-tools: no cover start
		return {"ok": false, "error": "the club finances could not be written"}
		# gd-tools: no cover end
	if not CustomClubStaff.settle(save, plan):
		# gd-tools: no cover start
		return {"ok": false, "error": "the custom club finances could not be written"}
		# gd-tools: no cover end
	save.put_meta(MarketTick.AI_KEY, "on")
	save.put_meta(JobTick.ENABLED_KEY, "on")
	var intake := YouthIntake.apply(save, 0, start if start != "" else save.current_date(),
		save.full_actives())
	if not bool(intake.get("ok", false)):
		# gd-tools: no cover start
		return {"ok": false, "error": "the academy intake could not be written"}
		# gd-tools: no cover end
	var development := DevelopmentBootstrap.ensure(save)
	if not bool(development.get("ok", false)):
		# gd-tools: no cover start
		return {"ok": false, "error": "the player development could not be written"}
		# gd-tools: no cover end
	MarketConstraints.after_bootstrap()
	JobBootstrap.ensure(save)
	ClubLinkSeed.ensure(save)
	return {"ok": true}


static func resume(save: LeagueSave) -> void:
	LeaguePlayerInterest.sweep_orphans_static()
	MarketTick.invalidate()
	MarketShortlist.reset()
	JobBootstrap.ensure(save)
	ClubLinkSeed.ensure(save)
