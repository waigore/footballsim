class_name SeasonBootstrap
extends RefCounted


static func create(name: String, rules: Dictionary, seed: int = 0,
		competitions: Array = ["PL"], status: String = "in_progress") -> LeagueSave:
	var save := LeagueSaveBoot.create(name, rules, seed, competitions, status)
	if save == null:
		return null
	LeagueSave.current = save
	var seeded := seed_save(save)
	if not bool(seeded.get("ok", false)):
		LeagueSave.last_error = str(seeded.get("error", "the market could not be seeded"))
		LeagueSaveBoot.discard(save.path)
		return null
	return save


static func seed_save(save: LeagueSave) -> Dictionary:
	var start := str(save.rules.get("season_start", ""))
	var contracts := MarketContracts.bootstrap(save, start)
	if not bool(contracts.get("ok", false)):
		return {"ok": false, "error": "the contracts could not be written"}
	var money := MarketFinance.bootstrap(save)
	if not bool(money.get("ok", false)):
		return {"ok": false, "error": "the club finances could not be written"}
	save.put_meta(MarketTick.AI_KEY, "on")
	save.put_meta(JobTick.ENABLED_KEY, "on")
	var intake := YouthIntake.apply(save, 0, start if start != "" else save.current_date(),
		save.actives)
	if not bool(intake.get("ok", false)):
		return {"ok": false, "error": "the academy intake could not be written"}
	var development := DevelopmentBootstrap.ensure(save)
	if not bool(development.get("ok", false)):
		return {"ok": false, "error": "the player development could not be written"}
	MarketConstraints.after_bootstrap()
	JobBootstrap.ensure(save)
	return {"ok": true}


static func resume(save: LeagueSave) -> void:
	MarketTick.invalidate()
	MarketShortlist.reset()
	JobBootstrap.ensure(save)
