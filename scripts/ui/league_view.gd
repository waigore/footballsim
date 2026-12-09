class_name LeagueView
extends RefCounted


const MODES := {
	LeagueScreen.MODE_HUB: {"sheet": "hub", "layout": "hub_layout", "layer": "",
		"chrome": "draw_hub_chrome", "layer_fn": "", "reading": "hub", "primary": true,
		"build": "hub"},
	LeagueScreen.MODE_WIZARD: {"sheet": "start", "layout": "wizard_layout", "layer": "",
		"chrome": "draw_wizard_chrome", "layer_fn": "start_layer", "reading": "",
		"primary": true, "cue": true, "build": "wizard"},
	LeagueScreen.MODE_LOAD: {"sheet": "load", "layout": "load_layout", "layer": "",
		"chrome": "draw_load_chrome", "layer_fn": "start_layer", "reading": "",
		"primary": false, "build": "load"},
	LeagueScreen.MODE_TABLE: {"sheet": "book", "layout": "table_layout", "layer": "",
		"chrome": "draw_table_chrome", "layer_fn": "table_layer", "reading": "table",
		"primary": true, "build": "table"},
	LeagueScreen.MODE_CALENDAR: {"sheet": "book", "layout": "calendar_layout", "layer": "",
		"chrome": "draw_calendar_chrome", "layer_fn": "calendar_layer", "reading": "calendar",
		"primary": true, "build": "calendar"},
	LeagueScreen.MODE_REPORT: {"sheet": "book", "layout": "report_layout", "layer": "",
		"chrome": "draw_report_chrome", "layer_fn": "report_layer", "reading": "hub",
		"primary": true, "build": "report"},
	LeagueScreen.MODE_PODIUM: {"sheet": "book", "layout": "podium_layout", "layer": "",
		"chrome": "draw_podium_chrome", "layer_fn": "podium_layer", "reading": "stats",
		"primary": false, "build": "podium"},
	LeagueScreen.MODE_SYSTEM: {"sheet": "system", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "system_layer", "reading": "system",
		"primary": false, "build": "system"},
	LeagueScreen.MODE_STATS: {"sheet": "stats", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "", "reading": "stats", "primary": false,
		"build": "stats"},
	LeagueScreen.MODE_INTEREST: {"sheet": "interest", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "", "reading": "interest", "primary": false,
		"build": "interest"},
	LeagueScreen.MODE_PLAYER_INTEREST: {"sheet": "player_interest", "layout": "layout",
		"layer": "", "chrome": "draw_chrome", "layer_fn": "", "reading": "player_interest",
		"primary": false, "build": "player_interest"},
	LeagueScreen.MODE_PLAYER_BRIEF: {"sheet": "player_brief", "layout": "layout",
		"layer": "", "chrome": "draw_chrome", "layer_fn": "", "reading": "player_interest",
		"primary": false, "build": "player_brief"},
	LeagueScreen.MODE_EUROPE: {"sheet": "europe", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "europe_layer", "reading": "europe",
		"primary": false, "cue": true, "build": "europe_hub"},
	LeagueScreen.MODE_EUROPE_STAGE: {"sheet": "europe_stage", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "stage_layer", "reading": "europe",
		"primary": false, "build": "europe_stage"},
	LeagueScreen.MODE_EUROPE_DRAW: {"sheet": "europe_draw", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "draw_layer", "reading": "europe",
		"primary": false, "build": "europe_draw"},
	LeagueScreen.MODE_CONMEBOL: {"sheet": "conmebol", "layout": "hub_layout", "layer": "",
		"chrome": "draw_hub_chrome", "layer_fn": "conmebol_layer", "reading": "conmebol",
		"primary": false, "build": "conmebol_hub"},
	LeagueScreen.MODE_CONMEBOL_STAGE: {"sheet": "conmebol", "layout": "stage_layout",
		"layer": "", "chrome": "draw_stage_chrome", "layer_fn": "conmebol_layer",
		"reading": "conmebol", "primary": false, "build": "conmebol_stage"},
	LeagueScreen.MODE_CUPS: {"sheet": "cups", "layout": "cups_layout", "layer": "",
		"chrome": "draw_cups_chrome", "layer_fn": "", "reading": "cups", "primary": false,
		"build": "cups"},
	LeagueScreen.MODE_CUP: {"sheet": "cup", "layout": "cup_layout", "layer": "",
		"chrome": "draw_cup_chrome", "layer_fn": "", "reading": "cups", "primary": false,
		"build": "cup"},
	LeagueScreen.MODE_BRACKET: {"sheet": "bracket", "layout": "bracket_layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "", "reading": "cups", "primary": false,
		"build": "cup"},
	LeagueScreen.MODE_CUP_DRAW: {"sheet": "draw", "layout": "draw_layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "cups",
		"primary": false, "build": "cup_draw"},
	LeagueScreen.MODE_TRANSFERS: {"sheet": "transfers", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "transfers",
		"primary": false, "build": "market_hub"},
	LeagueScreen.MODE_DEAL: {"sheet": "deal", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "transfers",
		"primary": false, "build": "market_deal"},
	LeagueScreen.MODE_WAR: {"sheet": "war", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "transfers",
		"primary": false, "build": "market_war"},
	LeagueScreen.MODE_NEWS: {"sheet": "news", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "transfers",
		"primary": false, "build": "market_news"},
	LeagueScreen.MODE_JOBS: {"sheet": "jobs", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "jobs",
		"primary": false, "build": "jobs"},
	LeagueScreen.MODE_JOB: {"sheet": "job", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "jobs",
		"primary": false, "build": "job"},
	LeagueScreen.MODE_JOB_PICK: {"sheet": "job_pick", "layout": "layout", "layer": "",
		"chrome": "draw_chrome", "layer_fn": "body_board", "reading": "jobs",
		"primary": false, "build": "job_pick"},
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
	var mode := str(screen.mode)
	var builder := str(_row(mode).get("build", ""))
	if builder == "" or not LeagueViewBuilders.BUILDERS.has(builder):
		return {}
	var made: Dictionary = (LeagueViewBuilders.BUILDERS[builder] as Callable).call(screen)
	made["screen"] = mode
	return made
