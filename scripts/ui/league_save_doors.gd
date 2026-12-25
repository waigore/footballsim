class_name LeagueSaveDoors
extends RefCounted


static var ROUTES := {
	"season:new": Callable(LeagueSaveDoors, "start_season"),
	"pbrief:continue": Callable(LeagueSaveDoors, "close_brief").bind(false),
	"pbrief:open": Callable(LeagueSaveDoors, "close_brief").bind(true),
	"drift:dismiss": Callable(LeagueSaveDoors, "dismiss_drift"),
}


static func press(screen: Object, id: String) -> bool:
	if id.begins_with("open:"):
		open_save(screen, id.substr(5))
		return true
	if id.begins_with("delete:"):
		screen.delete.ask_from(screen.state.saves, id.substr(7))
		screen.refresh()
		return true
	if ROUTES.has(id):
		(ROUTES[id] as Callable).call(screen)
		return true
	return false


static func dismiss_drift(screen: Object) -> void:
	if screen.season != null:
		CustomClubLoadCheck.dismiss(screen.season.save)
		CustomCompetitionLoadCheck.dismiss(screen.season.save)
	screen.refresh()


static func start_season(screen: Object) -> void:
	if screen.season == null:
		return
	var result := SeasonRollover.apply(screen.season)
	if not bool(result.get("ok", false)):
		screen.refresh()
		return
	screen.nav.clear()
	screen.state.report = {}
	screen.state.roundup = []
	screen.state.month = LeagueMonth.state_month(screen.season, screen.state.month)
	if LeaguePlayerBrief.has_updates(screen.season):
		screen.mode = screen.MODE_PLAYER_BRIEF
		screen.refresh()
		return
	screen.mode = screen.MODE_HUB
	screen.refresh()
	LeagueSeasonDoors.seek_interest(screen)


static func close_brief(screen: Object, to_interest: bool) -> void:
	if screen.season != null and screen.season.record != null:
		screen.season.record.player_interest.clear_updates()
	if to_interest:
		screen.state.player_interest_query = ""
		screen.state.player_interest_page = 0
		screen.mode = screen.MODE_PLAYER_INTEREST
		screen.refresh()
		return
	screen.mode = screen.MODE_HUB
	screen.refresh()
	LeagueSeasonDoors.seek_interest(screen)


static func pending_name(screen: Object) -> String:
	return LeagueStartSheet.save_name(str(screen.state.wizard.get("name", "")))


static func taken(screen: Object) -> Array:
	return LeagueSaveCatalog.find_by_name(pending_name(screen))


static func create_over(screen: Object, drop: Array) -> void:
	screen.set("overwrite_drop", drop.duplicate())
	LeagueBusy.next(screen, LeagueBusy.CREATE,
		func() -> LeagueBusyJob: return create(screen))


static func create(screen: Object) -> LeagueBusyJob:
	var comps: Array = LeagueWizardActions.competitions_of(screen)
	if comps.is_empty():
		screen.state.wizard["error"] = "Pick at least one nation to include."
		screen.refresh()
		return null
	var checked := CustomCompetitionSetup.review(
		screen.state.wizard.get("floors", {}),
		screen.state.wizard.get("replacements", []),
		screen.state.wizard.get("customs", []))
	if not bool(checked.get("ok", false)):
		screen.state.wizard["error"] = str(checked.get("error", ""))
		screen.refresh()
		return null
	var built: Array = []
	var customs: Array = []
	for raw in comps:
		if CustomCompetitionSchema.custom_id(str(raw)) != "":
			customs.append(str(raw))
		else:
			built.append(str(raw))
	var name := LeagueStartSheet.save_name(str(screen.state.wizard.get("name", "")))
	var countries: Array = LeagueWizardActions.cups_on(screen)
	var lib := CustomCompetitionSetup.library()
	for raw in customs:
		var doc: Variant = lib.get(CustomCompetitionSetup.raw_id(str(raw)), null)
		if doc is Dictionary and str((doc as Dictionary).get("kind", "")) != "league":
			var cup_country := str(((doc as Dictionary).get("identity", {}) \
				as Dictionary).get("country", ""))
			if cup_country != "" and not countries.has(cup_country):
				countries.append(cup_country)
	var uefa := bool(screen.state.wizard.get("uefa", false)) and LeagueEurope.available()
	var conmebol := bool(screen.state.wizard.get("conmebol", false)) and LeagueConmebol.available()
	var afc := bool(screen.state.wizard.get("afc", false)) and LeagueAfc.available()
	var start := str(screen.state.wizard.get("season_start", "europe"))
	var job: LeagueBusyJob = LeagueSeasonBoot.begin_create(name,
		str(screen.state.wizard["calendar_mode"]), "", 0,
		built, not countries.is_empty(), countries, uefa, conmebol, start,
		LeaguePlaceDoors.placements_of(screen), afc, customs)
	if job == null:
		screen.state.wizard["error"] = "The season could not be created."
		screen.refresh()
		return null
	screen.set("busy_finish", func(finished: LeagueBusyJob) -> void: finish_create(screen, finished))
	return job


static func finish_create(screen: Object, job: LeagueBusyJob) -> void:
	var raw: Variant = screen.get("overwrite_drop")
	var drop: Array = raw if raw is Array else []
	screen.set("overwrite_drop", [])
	var created: LeagueSeason = job.result as LeagueSeason
	if created == null:
		screen.state.wizard["error"] = job.error if job.error != "" \
			else "The season could not be created."
		screen.mode = screen.MODE_WIZARD
		screen.refresh()
		return
	screen.season = created
	for slug in drop:
		if str(slug) != created.save.slug:
			LeagueSaveCatalog.remove(str(slug))
	screen.nav.clear()
	screen.season_opened.emit(created)
	LeagueInterest.set_auto_advance(created.save, true)
	LeagueInterest.set_setup_done(created.save, false)
	screen.sheets.setup.reset()
	screen.mode = "setup" if not LeagueInterest.setup_done(created.save) \
		else screen.MODE_HUB
	screen.state.month = LeagueMonth.state_month(screen.season, screen.state.month)
	screen.refresh()


static func abandon_new_save(screen: Object) -> void:
	if screen.season == null or screen.season.save == null:
		return
	var slug: String = str(screen.season.save.slug)
	screen.season.close()
	LeagueSeason.active = null
	LeagueSaveCatalog.remove(slug)
	screen.season = null
	screen.nav.clear()
	screen.mode = screen.MODE_WIZARD
	screen.refresh()


static func open_save(screen: Object, slug: String) -> void:
	LeagueSystemActions.unload(screen)
	var opened: LeagueSeason = LeagueSeason.open(slug)
	if opened == null:
		screen.state.load_error = LeagueSave.last_error if LeagueSave.last_error != "" \
			else "That save could not be opened."
		screen.state.saves = LeagueSaveCatalog.list()
		screen.mode = screen.MODE_LOAD
		screen.refresh()
		return
	screen.state.load_error = ""
	screen.pages.open_season(opened, str(opened.state().get("status", "")) == "complete")
	if not LeagueInterest.setup_done(opened.save):
		screen.sheets.setup.reset()
		screen.mode = "setup"
		screen.refresh()


static func delete_save(screen: Object, slug: String) -> void:
	if screen.season != null and screen.season.save.slug == slug:
		LeagueSystemActions.unload(screen)
	LeagueSaveCatalog.remove(slug)
	screen.state.saves = LeagueSaveCatalog.list()
	screen.refresh()
