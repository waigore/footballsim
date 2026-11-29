class_name LeagueSaveDoors
extends RefCounted


static func start_season(screen: Object) -> void:
	if screen.season == null:
		return
	var result := SeasonRollover.apply(screen.season)
	if not bool(result.get("ok", false)):
		screen.refresh()
		return
	screen.nav.clear()
	screen.report = {}
	screen.roundup = []
	screen.mode = screen.MODE_HUB
	screen.month = LeagueMonth.state_month(screen.season, screen.month)
	screen.refresh()


static func create(screen: Object) -> void:
	var comps: Array = screen.wizard.get("competitions", ["PL"])
	if comps.is_empty():
		comps = ["PL"]
	var name := LeagueStartSheet.save_name(str(screen.wizard.get("name", "")))
	var countries: Array = LeagueWizardActions.cups_on(screen)
	var uefa := bool(screen.wizard.get("uefa", false)) and LeagueEurope.available()
	var created: LeagueSeason = LeagueSeason.create(name,
		str(screen.wizard["calendar_mode"]), str(screen.wizard["advance_mode"]), 0, comps,
		not countries.is_empty(), countries, uefa)
	if created == null:
		screen.wizard["error"] = "The season could not be created."
		screen.refresh()
		return
	screen.season = created

	screen.nav.clear()
	screen.season_opened.emit(created)
	screen.mode = screen.MODE_HUB
	screen.month = LeagueMonth.state_month(screen.season, screen.month)
	screen.refresh()


static func open_save(screen: Object, slug: String) -> void:
	LeagueSystemActions.unload(screen)
	var opened: LeagueSeason = LeagueSeason.open(slug)
	if opened == null:
		screen.wizard["error"] = LeagueSave.last_error if LeagueSave.last_error != "" \
			else "That save could not be opened."
		screen.mode = screen.MODE_WIZARD
		screen.refresh()
		return
	screen.open_season(opened, str(opened.state().get("status", "")) == "complete")


static func delete_save(screen: Object, slug: String) -> void:
	if screen.season != null and screen.season.save.slug == slug:
		LeagueSystemActions.unload(screen)
	LeagueSaveCatalog.remove(slug)
	screen.saves = LeagueSaveCatalog.list()
	screen.refresh()
