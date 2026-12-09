class_name LeagueView
extends RefCounted


static func panel_reading(mode: String) -> String:
	return LeaguePose.reading_of(mode)


static func header_primary(mode: String) -> bool:
	return LeaguePose.primary_of(mode)


static func scroll_cue(mode: String) -> bool:
	return LeaguePose.cue_of(mode)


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
	if mode == LeagueScreen.MODE_PLAYER_INTEREST:
		return LeaguePlayerInterestView.build(screen, state, season)
	if mode == LeagueScreen.MODE_PLAYER_BRIEF:
		return LeaguePlayerBriefView.build(screen, season)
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
