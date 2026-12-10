class_name LeagueView
extends RefCounted


const MODES := {
	LeagueScreen.MODE_HUB: {"sheet": "hub", "layout": "hub_layout", "layer": "",
		"chrome": "draw_hub_chrome", "layer_fn": "", "reading": "hub", "primary": true},
	LeagueScreen.MODE_WIZARD: {"sheet": "start", "layout": "wizard_layout", "layer": "",
		"chrome": "draw_wizard_chrome", "layer_fn": "start_layer", "reading": "",
		"primary": true, "cue": true},
	LeagueScreen.MODE_LOAD: {"sheet": "load", "layout": "load_layout", "layer": "",
		"chrome": "draw_load_chrome", "layer_fn": "start_layer", "reading": "",
		"primary": false},
	LeagueScreen.MODE_TABLE: {"sheet": "book", "layout": "table_layout", "layer": "",
		"chrome": "draw_table_chrome", "layer_fn": "table_layer", "reading": "table",
		"primary": true},
	LeagueScreen.MODE_CALENDAR: {"sheet": "book", "layout": "calendar_layout", "layer": "",
		"chrome": "draw_calendar_chrome", "layer_fn": "calendar_layer", "reading": "calendar",
		"primary": true},
	LeagueScreen.MODE_REPORT: {"sheet": "book", "layout": "report_layout", "layer": "",
		"chrome": "draw_report_chrome", "layer_fn": "report_layer", "reading": "hub",
		"primary": true},
	LeagueScreen.MODE_PODIUM: {"sheet": "book", "layout": "podium_layout", "layer": "",
		"chrome": "draw_podium_chrome", "layer_fn": "podium_layer", "reading": "stats",
		"primary": false},
	LeagueScreen.MODE_SYSTEM: {"sheet": "system", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "system_layer", "reading": "system",
		"primary": false},
	LeagueScreen.MODE_STATS: {"sheet": "stats", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "", "reading": "stats", "primary": false},
	LeagueScreen.MODE_INTEREST: {"sheet": "interest", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "", "reading": "interest", "primary": false},
	LeagueScreen.MODE_PLAYER_INTEREST: {"sheet": "player_interest", "layout": "layout",
		"layer": "", "chrome": "draw_chrome", "layer_fn": "", "reading": "player_interest",
		"primary": false},
	LeagueScreen.MODE_PLAYER_BRIEF: {"sheet": "player_brief", "layout": "layout",
		"layer": "", "chrome": "draw_chrome", "layer_fn": "", "reading": "player_interest",
		"primary": false},
	LeagueScreen.MODE_EUROPE: {"sheet": "europe", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "europe_layer", "reading": "europe",
		"primary": false, "cue": true},
	LeagueScreen.MODE_EUROPE_STAGE: {"sheet": "europe_stage", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "stage_layer", "reading": "europe",
		"primary": false},
	LeagueScreen.MODE_EUROPE_DRAW: {"sheet": "europe_draw", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "draw_layer", "reading": "europe",
		"primary": false},
	LeagueScreen.MODE_CONMEBOL: {"sheet": "conmebol", "layout": "hub_layout", "layer": "",
		"chrome": "draw_hub_chrome", "layer_fn": "conmebol_layer", "reading": "conmebol",
		"primary": false},
	LeagueScreen.MODE_CONMEBOL_STAGE: {"sheet": "conmebol", "layout": "stage_layout",
		"layer": "", "chrome": "draw_stage_chrome", "layer_fn": "conmebol_layer",
		"reading": "conmebol", "primary": false},
	LeagueScreen.MODE_CUPS: {"sheet": "cups", "layout": "cups_layout", "layer": "",
		"chrome": "draw_cups_chrome", "layer_fn": "", "reading": "cups", "primary": false},
	LeagueScreen.MODE_CUP: {"sheet": "cup", "layout": "cup_layout", "layer": "",
		"chrome": "draw_cup_chrome", "layer_fn": "", "reading": "cups", "primary": false},
	LeagueScreen.MODE_BRACKET: {"sheet": "bracket", "layout": "bracket_layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "", "reading": "cups", "primary": false},
	LeagueScreen.MODE_CUP_DRAW: {"sheet": "draw", "layout": "draw_layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "cups",
		"primary": false},
	LeagueScreen.MODE_TRANSFERS: {"sheet": "transfers", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "transfers",
		"primary": false},
	LeagueScreen.MODE_DEAL: {"sheet": "deal", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "transfers",
		"primary": false},
	LeagueScreen.MODE_WAR: {"sheet": "war", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "transfers",
		"primary": false},
	LeagueScreen.MODE_NEWS: {"sheet": "news", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "transfers",
		"primary": false},
	LeagueScreen.MODE_JOBS: {"sheet": "jobs", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "jobs",
		"primary": false},
	LeagueScreen.MODE_JOB: {"sheet": "job", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "jobs",
		"primary": false},
	LeagueScreen.MODE_JOB_PICK: {"sheet": "job_pick", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "jobs",
		"primary": false},
	LeagueScreen.MODE_RULES: {"sheet": "rules", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "rules_layer", "reading": "",
		"primary": false, "cue": true},
}


static func _row(mode: String) -> Dictionary:
	return MODES.get(mode, {})


static func pose_names() -> Dictionary:
	var out := {}
	for mode in MODES:
		var reading := str((MODES[mode] as Dictionary)["reading"])
		if reading != "":
			out[mode] = reading
	return out


static func sheets() -> Dictionary:
	var out := {}
	for mode in MODES:
		out[mode] = pose(str(mode))
	return out


static func pose(mode: String) -> Array:
	var row := _row(mode)
	if row.is_empty():
		return []
	var out: Array = [str(row["sheet"]), str(row["layout"]), str(row["layer"]),
		str(row["chrome"])]
	var layer_fn := str(row["layer_fn"])
	if layer_fn != "":
		out.append(layer_fn)
	return out


static func header_primary(mode: String) -> bool:
	return bool(_row(mode).get("primary", false))


static func scroll_cue(mode: String) -> bool:
	return bool(_row(mode).get("cue", false))


static func panel_reading(mode: String) -> String:
	return str(_row(mode).get("reading", ""))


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
	if mode == LeagueScreen.MODE_RULES:
		return screen.sheet_rules.view(screen)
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
