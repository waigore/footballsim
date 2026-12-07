class_name LeagueView
extends RefCounted


static func pose_names() -> Dictionary:
	return {
		LeagueScreen.MODE_HUB: "fixtures", LeagueScreen.MODE_TABLE: "table",
		LeagueScreen.MODE_CALENDAR: "calendar", LeagueScreen.MODE_INTEREST: "interest",
		LeagueScreen.MODE_STATS: "stats", LeagueScreen.MODE_SYSTEM: "system",
		LeagueScreen.MODE_REPORT: "fixtures", LeagueScreen.MODE_PODIUM: "stats",
		LeagueScreen.MODE_EUROPE: "europe", LeagueScreen.MODE_EUROPE_STAGE: "europe",
		LeagueScreen.MODE_EUROPE_DRAW: "europe",
		LeagueScreen.MODE_CONMEBOL: "conmebol", LeagueScreen.MODE_CONMEBOL_STAGE: "conmebol",
		LeagueScreen.MODE_CUPS: "cups", LeagueScreen.MODE_CUP: "cups",
		LeagueScreen.MODE_BRACKET: "cups", LeagueScreen.MODE_CUP_DRAW: "cups",
		LeagueScreen.MODE_TRANSFERS: "transfers", LeagueScreen.MODE_DEAL: "transfers",
		LeagueScreen.MODE_WAR: "transfers", LeagueScreen.MODE_NEWS: "transfers",
		LeagueScreen.MODE_JOBS: "jobs", LeagueScreen.MODE_JOB: "jobs",
		LeagueScreen.MODE_JOB_PICK: "jobs",
	}


static func sheets() -> Dictionary:
	return {
		LeagueScreen.MODE_HUB: ["hub", "hub_layout", "", "draw_hub_chrome"],
		LeagueScreen.MODE_WIZARD: ["start", "wizard_layout", "", "draw_wizard_chrome",
			"start_layer"],
		LeagueScreen.MODE_LOAD: ["load", "load_layout", "", "draw_load_chrome",
			"start_layer"],
		LeagueScreen.MODE_TABLE: ["book", "table_layout", "", "draw_table_chrome", "table_layer"],
		LeagueScreen.MODE_CALENDAR: ["book", "calendar_layout", "",
			"draw_calendar_chrome", "calendar_layer"],
		LeagueScreen.MODE_REPORT: ["book", "report_layout", "", "draw_report_chrome",
			"report_layer"],
		LeagueScreen.MODE_PODIUM: ["book", "podium_layout", "", "draw_podium_chrome",
			"podium_layer"],
		LeagueScreen.MODE_SYSTEM: ["system", "layout", "", "draw_chrome", "system_layer"],
		LeagueScreen.MODE_STATS: ["stats", "layout", "", "draw_chrome"],
		LeagueScreen.MODE_INTEREST: ["interest", "layout", "", "draw_chrome"],
		LeagueScreen.MODE_EUROPE: ["europe", "layout", "", "draw_chrome", "europe_layer"],
		LeagueScreen.MODE_EUROPE_STAGE: ["europe_stage", "layout", "", "draw_chrome",
			"stage_layer"],
		LeagueScreen.MODE_EUROPE_DRAW: ["europe_draw", "layout", "", "draw_chrome",
			"draw_layer"],
		LeagueScreen.MODE_CONMEBOL: ["conmebol", "hub_layout", "", "draw_hub_chrome",
			"conmebol_layer"],
		LeagueScreen.MODE_CONMEBOL_STAGE: ["conmebol", "stage_layout", "", "draw_stage_chrome",
			"conmebol_layer"],
		LeagueScreen.MODE_CUPS: ["cups", "cups_layout", "", "draw_cups_chrome"],
		LeagueScreen.MODE_CUP: ["cup", "cup_layout", "", "draw_cup_chrome"],
		LeagueScreen.MODE_BRACKET: ["bracket", "bracket_layout", "", "draw_chrome"],
		LeagueScreen.MODE_CUP_DRAW: ["draw", "draw_layout", "", "draw_chrome",
			"body_board"],
		LeagueScreen.MODE_TRANSFERS: ["transfers", "layout", "", "draw_chrome", "body_board"],
		LeagueScreen.MODE_DEAL: ["deal", "layout", "", "draw_chrome", "body_board"],
		LeagueScreen.MODE_WAR: ["war", "layout", "", "draw_chrome", "body_board"],
		LeagueScreen.MODE_NEWS: ["news", "layout", "", "draw_chrome", "body_board"],
		LeagueScreen.MODE_JOBS: ["jobs", "layout", "", "draw_chrome", "body_board"],
		LeagueScreen.MODE_JOB: ["job", "layout", "", "draw_chrome", "body_board"],
		LeagueScreen.MODE_JOB_PICK: ["job_pick", "layout", "", "draw_chrome", "body_board"],
	}


static func pose(mode: String) -> Array:
	return sheets().get(mode, [])


static func header_primary(mode: String) -> bool:
	return mode == LeagueScreen.MODE_HUB or mode == LeagueScreen.MODE_REPORT \
		or mode == LeagueScreen.MODE_TABLE or mode == LeagueScreen.MODE_CALENDAR \
		or mode == LeagueScreen.MODE_WIZARD


static func panel_reading(mode: String) -> String:
	return str(pose_names().get(mode, ""))

static func build(screen) -> Dictionary:
	var mode: String = str(screen.mode)
	if mode == LeagueScreen.MODE_WIZARD or mode == LeagueScreen.MODE_LOAD:
		if mode == LeagueScreen.MODE_LOAD:
			return {"saves": screen.state.saves, "touch": bool(screen.touch)}

		var wiz: Dictionary = screen.state.wizard.duplicate()
		wiz["focus"] = str(screen.focus.kind)
		wiz["touch"] = bool(screen.touch)
		wiz["cup_countries"] = LeagueWizardActions.cup_countries(screen)
		wiz["cups_on"] = LeagueWizardActions.cups_on(screen)
		return wiz
	var season = screen.season
	var rules: Dictionary = season.rules if season != null else LeagueRules.defaults()
	var state: Dictionary = season.state() if season != null else {"rules": rules}
	if mode == LeagueScreen.MODE_CUPS:
		return {"cups": LeagueCupView.cups(screen.season), "touch": bool(screen.touch),
			"name": str(state.get("name", ""))}
	if mode == LeagueScreen.MODE_CUP or mode == LeagueScreen.MODE_BRACKET:
		return LeagueCupView.cup(screen.season, str(screen.state.cup_focus), str(screen.state.cups_round))
	if mode == LeagueScreen.MODE_CUP_DRAW:
		var drawn := LeagueCupView.draw(screen.season, str(screen.state.cup_focus),
			str(screen.state.cups_round))
		drawn["shown"] = int((screen.state.draw_state as Dictionary).get("shown", 0))
		drawn["touch"] = bool(screen.touch)
		return drawn
	if mode == LeagueScreen.MODE_SYSTEM:
		return LeagueSystemActions.view(screen)
	if mode == LeagueScreen.MODE_TRANSFERS:
		return LeagueMarketView.hub(screen)
	if mode == LeagueScreen.MODE_DEAL:
		return LeagueMarketView.deal(screen)
	if mode == LeagueScreen.MODE_WAR:
		return LeagueMarketView.war(screen)
	if mode == LeagueScreen.MODE_NEWS:
		return LeagueMarketView.news(screen)
	if mode == LeagueScreen.MODE_JOBS:
		return JobView.hub(screen)
	if mode == LeagueScreen.MODE_JOB:
		return JobView.episode(screen)
	if mode == LeagueScreen.MODE_JOB_PICK:
		return JobView.pick(screen)
	if mode == LeagueScreen.MODE_EUROPE:
		return LeagueEuropeView.hub(screen)
	if mode == LeagueScreen.MODE_CONMEBOL:
		return LeagueConmebolView.hub(screen)
	if mode == LeagueScreen.MODE_CONMEBOL_STAGE:
		return LeagueConmebolView.stage(screen)
	if mode == LeagueScreen.MODE_EUROPE_STAGE:
		return LeagueEuropeView.stage(screen)
	if mode == LeagueScreen.MODE_EUROPE_DRAW:
		return LeagueEuropeView.draw(screen)


	if mode == LeagueScreen.MODE_STATS:
		return LeagueStatsView.build(screen, state)
	if mode == LeagueScreen.MODE_INTEREST:
		return LeagueInterestView.build(screen, state, season)
	if mode == LeagueScreen.MODE_TABLE:
		return LeagueTableViewBuilder.build(screen, state, rules)
	if mode == LeagueScreen.MODE_CALENDAR:
		var calendar := LeagueCalendarViewBuilder.build(screen, state, season)
		calendar["can_advance"] = LeagueCalendarView.can_advance(state,
			str(screen.state.day), season)
		calendar["advance_target"] = str(screen.state.advance_target)
		calendar["advance_notice"] = str(screen.state.advance_notice)
		calendar["advance"] = LeagueBusy.advance_state(screen)
		return calendar
	if mode == LeagueScreen.MODE_REPORT:
		return LeagueReportView.build(screen, state)
	if mode == LeagueScreen.MODE_PODIUM:
		return LeaguePodiumView.build(screen, state, rules)
	var view: Dictionary = state.duplicate()


	view["touch"] = bool(screen.touch)
	if season != null:
		view["plan"] = season.plan()
		view["can_suggest"] = bool(view.get("can_suggest", false))
		view["settling"] = season.finishing
	else:
		view["plan"] = []
	if mode == LeagueScreen.MODE_HUB:
		LeagueHubFilters.sync(screen.state, str(state.get("date", "")))
		view["filters"] = screen.state.hub_filter
		view["hub_scroll"] = float(screen.state.hub_scroll)
	view["screen"] = mode
	return view
