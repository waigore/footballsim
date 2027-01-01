class_name LeagueScreenPages
extends LeagueScreenRefresh


func open_wizard() -> void:
	screen.mode = LeagueScreen.MODE_WIZARD
	screen.delete.clear()
	screen.nav.clear()
	screen.state.open_wizard(LeagueEurope.available(), LeagueConmebol.available())
	LeaguePlaceDoors.refresh_count(screen)
	screen.visible = true
	screen.refresh()


func open_load() -> void:
	screen.mode = LeagueScreen.MODE_LOAD
	screen.delete.clear()
	screen.nav.clear()
	screen.state.load_from = "menu"
	screen.state.load_error = ""
	screen.state.saves = LeagueSaveCatalog.list()
	screen.visible = true
	screen.refresh()

func reset_hub_state() -> void:
	screen.delete.clear()
	screen.state.report = {}
	screen.state.roundup = []
	screen.state.report_back = screen.MODE_HUB
	screen.state.stats_return = {}
	screen.state.news_return = {}
	screen.state.news_article_id = 0
	LeagueNewsFilters.reset(screen.state)
	LeagueReportActions.reset(screen)
	screen.nav.clear()


func land_hub() -> void:
	if screen.season == null:
		return
	screen.mode = screen.MODE_HUB
	reset_hub_state()
	var date := ""
	if screen.season.save != null:
		date = str(screen.season.save.current_date())
	LeagueHubFilters.sync(screen.state, date)
	screen.state.month = LeagueMonth.state_month(screen.season, screen.state.month)
	screen.refresh()


func open_season(target: LeagueSeason, show_podium: bool = false) -> void:
	screen.season = target
	reset_hub_state()
	screen.state.stats_return = {}
	LeagueHubFilters.reset(screen.state)
	LeagueNewsFilters.reset(screen.state)
	LeagueNewsBadge.sync(screen)

	screen.season_opened.emit(target)
	if show_podium or (target != null and str(target.state().get("status", "")) == "complete"):
		screen.mode = LeagueScreen.MODE_PODIUM
	else:
		screen.mode = LeagueScreen.MODE_HUB
	screen.state.month = LeagueMonth.state_month(screen.season, screen.state.month)
	screen.visible = true
	screen.refresh()

func show_report(fixture_id: String) -> void:
	if screen.season == null:
		return
	push_page()
	screen.state.report = screen.season.report(fixture_id)
	screen.state.roundup = []
	screen.mode = LeagueScreen.MODE_REPORT
	screen.refresh()

func show_roundup(reports: Array) -> void:
	push_page()
	screen.state.report = {}
	LeagueReportActions.reset(screen)
	screen.state.roundup = reports
	screen.mode = LeagueScreen.MODE_REPORT
	screen.refresh()


func push_page() -> void:
	screen.nav.push(LeagueNavStack.snapshot(screen))

func close() -> void:
	screen.visible = false
	screen.mode = LeagueScreen.MODE_HUB
	screen.delete.clear()
	screen.state.stats_return = {}

	screen.focus.blur()

	screen.nav.clear()
	screen.closed.emit()


func open_save(slug: String) -> void:
	LeagueSaveDoors.open_save(screen, slug)
