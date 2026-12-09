class_name LeaguePoses
extends RefCounted


var _rows := {}


func _init(screen: LeagueScreen) -> void:
	_bind(screen.hub, LeagueScreen.MODE_HUB, "hub_layout", "draw_hub_chrome", "")
	_bind(screen.start, LeagueScreen.MODE_WIZARD, "wizard_layout", "draw_wizard_chrome",
		"start_layer")
	_bind(screen.load_sheet, LeagueScreen.MODE_LOAD, "load_layout", "draw_load_chrome",
		"start_layer")
	_bind(screen.book, LeagueScreen.MODE_TABLE, "table_layout", "draw_table_chrome",
		"table_layer")
	_bind(screen.book, LeagueScreen.MODE_CALENDAR, "calendar_layout", "draw_calendar_chrome",
		"calendar_layer")
	_bind(screen.book, LeagueScreen.MODE_REPORT, "report_layout", "draw_report_chrome",
		"report_layer")
	_bind(screen.book, LeagueScreen.MODE_PODIUM, "podium_layout", "draw_podium_chrome",
		"podium_layer")
	_bind(screen.system, LeagueScreen.MODE_SYSTEM, "layout", "draw_chrome", "system_layer")
	_bind(screen.sheet_stats, LeagueScreen.MODE_STATS, "layout", "draw_chrome", "")
	_bind(screen.sheet_interest, LeagueScreen.MODE_INTEREST, "layout", "draw_chrome", "")
	_bind(screen.sheet_player_interest, LeagueScreen.MODE_PLAYER_INTEREST, "layout",
		"draw_chrome", "")
	_bind(screen.sheet_player_brief, LeagueScreen.MODE_PLAYER_BRIEF, "layout", "draw_chrome", "")
	_bind(screen.sheet_europe, LeagueScreen.MODE_EUROPE, "layout", "draw_chrome", "europe_layer")
	_bind(screen.sheet_europe_stage, LeagueScreen.MODE_EUROPE_STAGE, "layout", "draw_chrome",
		"stage_layer")
	_bind(screen.sheet_europe_draw, LeagueScreen.MODE_EUROPE_DRAW, "layout", "draw_chrome",
		"draw_layer")
	_bind(screen.sheet_conmebol, LeagueScreen.MODE_CONMEBOL, "hub_layout", "draw_hub_chrome",
		"conmebol_layer")
	_bind(screen.sheet_conmebol, LeagueScreen.MODE_CONMEBOL_STAGE, "stage_layout",
		"draw_stage_chrome", "conmebol_layer")
	_bind(screen.sheet_cups, LeagueScreen.MODE_CUPS, "cups_layout", "draw_cups_chrome", "")
	_bind(screen.sheet_cup, LeagueScreen.MODE_CUP, "cup_layout", "draw_cup_chrome", "")
	_bind(screen.sheet_bracket, LeagueScreen.MODE_BRACKET, "bracket_layout", "draw_chrome", "")
	_bind(screen.sheet_cup_draw, LeagueScreen.MODE_CUP_DRAW, "draw_layout", "draw_chrome",
		"body_board")
	_bind(screen.sheet_transfers, LeagueScreen.MODE_TRANSFERS, "layout", "draw_chrome",
		"body_board")
	_bind(screen.sheet_deal, LeagueScreen.MODE_DEAL, "layout", "draw_chrome", "body_board")
	_bind(screen.sheet_war, LeagueScreen.MODE_WAR, "layout", "draw_chrome", "body_board")
	_bind(screen.sheet_news, LeagueScreen.MODE_NEWS, "layout", "draw_chrome", "body_board")
	_bind(screen.sheet_jobs, LeagueScreen.MODE_JOBS, "layout", "draw_chrome", "body_board")
	_bind(screen.sheet_job, LeagueScreen.MODE_JOB, "layout", "draw_chrome", "body_board")
	_bind(screen.sheet_job_pick, LeagueScreen.MODE_JOB_PICK, "layout", "draw_chrome",
		"body_board")


func of(mode: String) -> LeaguePose:
	return _rows.get(mode) as LeaguePose


func size() -> int:
	return _rows.size()


func _bind(sheet: RefCounted, mode: String, layout: String, chrome: String,
		layer: String) -> void:
	_rows[mode] = LeaguePose.new(sheet, mode, layout, chrome, layer)
