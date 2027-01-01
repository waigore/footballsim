class_name LeagueSeasonBoot
extends RefCounted


static func create(name: String, calendar_mode: String, _advance_mode: String = "",
		seed: int = 0, competitions: Array = ["PL"], cups: bool = false,
		cup_countries: Array = [], uefa: bool = false, conmebol: bool = false,
		season_start: String = "", placements: Array = [], afc: bool = false,
		custom_competitions: Array = []) -> LeagueSeasonCore:
	var job := begin_create(name, calendar_mode, "", seed, competitions, cups,
		cup_countries, uefa, conmebol, season_start, placements, afc, custom_competitions)
	var out: Variant = job.run_to_end()
	if job.failed:
		LeagueSave.last_error = job.error
		return null
	return out as LeagueSeasonCore


static func begin_create(name: String, calendar_mode: String, _advance_mode: String = "",
		seed: int = 0, competitions: Array = ["PL"], cups: bool = false,
		cup_countries: Array = [], uefa: bool = false, conmebol: bool = false,
		season_start: String = "", placements: Array = [], afc: bool = false,
		custom_competitions: Array = [], world: bool = false) -> LeagueBusyJob:
	var ctx := {
		"name": name, "calendar_mode": calendar_mode,
		"seed": seed, "competitions": competitions, "cups": cups,
		"countries": cup_countries, "uefa": uefa, "conmebol": conmebol,
		"season_start": season_start, "placements": placements, "afc": afc,
		"custom_competitions": custom_competitions, "world": world,
		"built": [], "rules_map": {}, "first": "", "slug": "", "season": null,
	}
	var job := LeagueBusyJob.new()
	job.push(func() -> Dictionary: return LeagueSeasonSteps.begin(ctx, job))
	return job


static func build_fixtures(mode: String, rules: Dictionary, seed: int,
		competition_id: String, align_years: int = 0) -> Array:
	return LeagueSeasonFixtureSteps.build_fixtures(mode, rules, seed, competition_id,
		align_years)


static func regions_of(competitions: Array) -> Dictionary:
	return LeagueSeasonSteps.regions_of(competitions)


static func known_competitions(wanted: Array) -> Array:
	return LeagueSeasonSteps.known_competitions(wanted)


static func open(slug: String) -> LeagueSeasonCore:
	var save := LeagueSave.open(slug)
	if save == null:
		return null
	SeasonBootstrap.resume(save)
	var season := LeagueSeason.new()
	season.save = save
	season.record = LeagueRecord.new(save)
	season.rules_by = save.rules_by
	season.rules = save.rules
	season.rng.seed = int(str(save.meta.get("seed", "0")))


	season.record.standings.recompute()


	LeagueSplits.recover(season)


	season.record.interest.force_watch()
	LeagueCupState.start(season)
	LeagueUefaState.start(season)
	LeagueConmebolState.start(season)
	LeagueAfcState.start(season)
	season.rules_by = save.rules_by
	season.rules = save.rules
	if save.status() != "complete" and season.record.fixtures.unplayed() == 0:
		save.set_status("complete")
		SeasonSettle.apply(season)
	FixtureScheduler.apply(save)
	LeagueSeasonCore.active = season
	return season
