class_name LeagueSaveDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"delete:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"delete:all": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"drift:dismiss": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"open:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"pbrief:continue": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"pbrief:open": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"season:new": {"category": "all", "scope": "world", "sim_entry": ["SeasonRollover.apply"], "god_coupled": false},
}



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
	if id == "delete:all":
		screen.delete.ask_all(screen.state.saves,
			screen.season != null or LeagueSave.current != null)
		screen.refresh()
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
		screen.state.wizard["error"] = "Pick at least one nation for Full Simulation."
		screen.refresh()
		return null
	var name := LeagueStartSheet.save_name(str(screen.state.wizard.get("name", "")))
	var countries: Array = LeagueWizardActions.cups_on(screen)
	var custom_refs: Array = LeagueWizardCustom.selected_refs(screen.state.wizard)
	var custom_cups := false
	var docs := LeagueWizardCustom.docs()
	for id in LeagueWizardCustom.selected_ids(screen.state.wizard):
		if str((docs.get(str(id), {}) as Dictionary).get("kind", "")) != "league":
			custom_cups = true
	var uefa := bool(screen.state.wizard.get("uefa", false)) and LeagueEurope.available()
	var conmebol := bool(screen.state.wizard.get("conmebol", false)) and LeagueConmebol.available()
	var afc := bool(screen.state.wizard.get("afc", false)) and LeagueAfc.available()
	var start := str(screen.state.wizard.get("season_start", "europe"))
	var seed_value := int(screen.state.wizard.get("seed", 0))
	var job: LeagueBusyJob = LeagueSeasonBoot.begin_create(name,
		str(screen.state.wizard["calendar_mode"]), "", seed_value,
		comps, not countries.is_empty() or custom_cups, countries, uefa, conmebol, start,
		LeaguePlaceDoors.placements_of(screen), afc, custom_refs, true)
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


static func delete_all(screen: Object) -> void:
	if screen.season != null:
		LeagueSystemActions.unload(screen)
	elif LeagueSave.current != null:
		LeagueSave.close()
	LeagueSaveCatalog.remove_all()
	screen.state.load_error = ""
	screen.state.saves = LeagueSaveCatalog.list()
	screen.refresh()
