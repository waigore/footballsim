class_name LeagueView
extends RefCounted


const MODES := {
	LeagueScreen.MODE_HUB: {"sheet": "hub", "layout": "hub_layout",
		"chrome": "draw_hub_chrome", "layer_fn": "", "reading": "hub",
		"primary": true, "build": "hub"},
	LeagueScreen.MODE_WIZARD: {"sheet": "start", "layout": "wizard_layout",
		"chrome": "draw_wizard_chrome", "layer_fn": "start_layer", "reading": "",
		"primary": true, "cue": true, "build": "wizard"},
	LeagueScreen.MODE_LOAD: {"sheet": "load_sheet", "layout": "load_layout",
		"chrome": "draw_load_chrome", "layer_fn": "start_layer", "reading": "",
		"primary": false, "build": "load"},
	LeagueScreen.MODE_TABLE: {"sheet": "book", "layout": "table_layout",
		"chrome": "draw_table_chrome", "layer_fn": "table_layer", "reading": "table",
		"primary": true, "build": "table"},
	LeagueScreen.MODE_CALENDAR: {"sheet": "book", "layout": "calendar_layout",
		"chrome": "draw_calendar_chrome", "layer_fn": "calendar_layer",
		"reading": "calendar", "primary": true, "build": "calendar"},
	LeagueScreen.MODE_REPORT: {"sheet": "book", "layout": "report_layout",
		"chrome": "draw_report_chrome", "layer_fn": "report_layer",
		"reading": "hub", "primary": true, "build": "report"},
	LeagueScreen.MODE_PODIUM: {"sheet": "book", "layout": "podium_layout",
		"chrome": "draw_podium_chrome", "layer_fn": "podium_layer",
		"reading": "stats", "primary": false, "build": "podium"},
	LeagueScreen.MODE_SYSTEM: {"sheet": "system", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "system_layer", "reading": "system",
		"primary": false, "build": "system"},
	LeagueScreen.MODE_STATS: {"sheet": "stats", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "", "reading": "stats",
		"primary": false, "build": "stats"},
	LeagueScreen.MODE_INTEREST: {"sheet": "interest", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "", "reading": "interest",
		"primary": false, "build": "interest"},
	LeagueScreen.MODE_PLAYER_INTEREST: {"sheet": "player_interest", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "", "reading": "player_interest",
		"primary": false, "build": "player_interest"},
	LeagueScreen.MODE_PLAYER_BRIEF: {"sheet": "player_brief", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "", "reading": "player_interest",
		"primary": false, "build": "player_brief"},
	LeagueScreen.MODE_EUROPE: {"sheet": "europe", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "europe_layer", "reading": "europe",
		"primary": false, "cue": true, "build": "europe_hub"},
	LeagueScreen.MODE_EUROPE_STAGE: {"sheet": "europe_stage", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "stage_layer", "reading": "europe",
		"primary": false, "build": "europe_stage"},
	LeagueScreen.MODE_EUROPE_DRAW: {"sheet": "europe_draw", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "draw_layer", "reading": "europe",
		"primary": false, "build": "europe_draw"},
	LeagueScreen.MODE_CONMEBOL: {"sheet": "conmebol", "layout": "hub_layout",
		"chrome": "draw_hub_chrome", "layer_fn": "conmebol_layer",
		"reading": "conmebol", "primary": false, "build": "conmebol_hub"},
	LeagueScreen.MODE_CONMEBOL_STAGE: {"sheet": "conmebol", "layout": "stage_layout",
		"chrome": "draw_stage_chrome", "layer_fn": "conmebol_layer",
		"reading": "conmebol", "primary": false, "build": "conmebol_stage"},
	LeagueScreen.MODE_CUPS: {"sheet": "cups", "layout": "cups_layout",
		"chrome": "draw_cups_chrome", "layer_fn": "", "reading": "cups",
		"primary": false, "build": "cups"},
	LeagueScreen.MODE_CUP: {"sheet": "cup", "layout": "cup_layout",
		"chrome": "draw_cup_chrome", "layer_fn": "", "reading": "cups",
		"primary": false, "build": "cup"},
	LeagueScreen.MODE_BRACKET: {"sheet": "bracket", "layout": "bracket_layout",
		"chrome": "draw_chrome", "layer_fn": "", "reading": "cups",
		"primary": false, "build": "cup"},
	LeagueScreen.MODE_CUP_DRAW: {"sheet": "cup_draw", "layout": "draw_layout",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "cups",
		"primary": false, "build": "cup_draw"},
	LeagueScreen.MODE_TRANSFERS: {"sheet": "transfers", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "transfers",
		"primary": false, "build": "market_hub"},
	LeagueScreen.MODE_DEAL: {"sheet": "deal", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "transfers",
		"primary": false, "build": "market_deal"},
	LeagueScreen.MODE_WAR: {"sheet": "war", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "transfers",
		"primary": false, "build": "market_war"},
	LeagueScreen.MODE_NEWS: {"sheet": "news", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "transfers",
		"primary": false, "build": "market_news"},
	LeagueScreen.MODE_JOBS: {"sheet": "jobs", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "jobs",
		"primary": false, "build": "jobs"},
	LeagueScreen.MODE_JOB: {"sheet": "job", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "jobs",
		"primary": false, "build": "job"},
	LeagueScreen.MODE_JOB_PICK: {"sheet": "job_pick", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "jobs",
		"primary": false, "build": "job_pick"},
	LeagueScreen.MODE_RULES: {"sheet": "rules", "layout": "layout",
		"chrome": "draw_chrome", "layer_fn": "rules_layer", "reading": "",
		"primary": false, "cue": true, "build": "rules"},
}


static func pose(mode: String) -> Dictionary:
	return MODES.get(mode, {})


static func header_primary(mode: String) -> bool:
	return bool(pose(mode).get("primary", false))


static func scroll_cue(mode: String) -> bool:
	return bool(pose(mode).get("cue", false))


static func panel_reading(mode: String) -> String:
	return str(pose(mode).get("reading", ""))


static func build(screen: Object) -> Dictionary:
	var mode := str(screen.mode)
	var builder := str(pose(mode).get("build", ""))
	if builder == "" or not LeagueViewBuilders.BUILDERS.has(builder):
		return {}
	var made: Dictionary = (LeagueViewBuilders.BUILDERS[builder] as Callable).call(screen)
	made["screen"] = mode
	return made
