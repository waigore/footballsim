class_name LeaguePoses
extends RefCounted


var _rows := {}


func _init(screen: LeagueScreen) -> void:
	_bind(screen.sheets.hub, LeagueScreen.MODE_HUB, "hub_layout", "draw_hub_chrome", "")
	_bind(screen.sheets.start, LeagueScreen.MODE_WIZARD, "wizard_layout", "draw_wizard_chrome",
		"start_layer")
	_bind(screen.sheets.setup, "setup", "layout", "draw_chrome", "")
	_bind(screen.sheets.place, LeagueModes.MODE_PLACE, "layout", "draw_chrome", "")
	_bind(screen.sheets.load_sheet, LeagueScreen.MODE_LOAD, "load_layout", "draw_load_chrome",
		"start_layer")
	_bind(screen.sheets.book, LeagueScreen.MODE_TABLE, "table_layout", "draw_table_chrome",
		"table_layer")
	_bind(screen.sheets.book, LeagueScreen.MODE_CALENDAR, "calendar_layout", "draw_calendar_chrome",
		"calendar_layer")
	_bind(screen.sheets.book, LeagueScreen.MODE_REPORT, "report_layout", "draw_report_chrome",
		"report_layer")
	_bind(screen.sheets.book, LeagueScreen.MODE_PODIUM, "podium_layout", "draw_podium_chrome",
		"podium_layer")
	_bind(screen.sheets.system, LeagueScreen.MODE_SYSTEM, "layout", "draw_chrome", "system_layer")
	_bind(screen.sheets.stats, LeagueScreen.MODE_STATS, "layout", "draw_chrome", "")
	_bind(screen.sheets.interest, LeagueScreen.MODE_INTEREST, "layout", "draw_chrome", "")
	_bind(screen.sheets.interest_news, "interest_news", "layout", "draw_chrome",
		"interest_news_layer")
	_bind(screen.sheets.player_interest, LeagueScreen.MODE_PLAYER_INTEREST, "layout",
		"draw_chrome", "")
	_bind(screen.sheets.player_brief, LeagueScreen.MODE_PLAYER_BRIEF, "layout", "draw_chrome", "")
	_bind(screen.sheets.europe, LeagueScreen.MODE_EUROPE, "layout", "draw_chrome", "europe_layer")
	_bind(screen.sheets.europe_stage, LeagueScreen.MODE_EUROPE_STAGE, "layout", "draw_chrome",
		"stage_layer")
	_bind(screen.sheets.europe_draw, LeagueScreen.MODE_EUROPE_DRAW, "layout", "draw_chrome",
		"draw_layer")
	_bind(screen.sheets.conmebol, LeagueScreen.MODE_CONMEBOL, "hub_layout", "draw_hub_chrome",
		"conmebol_layer")
	_bind(screen.sheets.conmebol, LeagueScreen.MODE_CONMEBOL_STAGE, "stage_layout",
		"draw_stage_chrome", "conmebol_layer")
	_bind(screen.sheets.afc, LeagueScreen.MODE_AFC, "hub_layout", "draw_hub_chrome", "afc_layer")
	_bind(screen.sheets.afc, LeagueScreen.MODE_AFC_STAGE, "stage_layout", "draw_stage_chrome",
		"afc_layer")
	_bind(screen.sheets.cups, LeagueScreen.MODE_CUPS, "cups_layout", "draw_cups_chrome", "")
	_bind(screen.sheets.friendly, LeagueScreen.MODE_FRIENDLY, "layout", "draw_chrome",
		"friendly_layer")
	_bind(screen.sheets.cup, LeagueScreen.MODE_CUP, "cup_layout", "draw_cup_chrome", "")
	_bind(screen.sheets.bracket, LeagueScreen.MODE_BRACKET, "bracket_layout", "draw_chrome", "")
	_bind(screen.sheets.cup_draw, LeagueScreen.MODE_CUP_DRAW, "draw_layout", "draw_chrome",
		"body_board")
	_bind(screen.sheets.transfers, LeagueScreen.MODE_TRANSFERS, "layout", "draw_chrome",
		"body_board")
	_bind(screen.sheets.deal, LeagueScreen.MODE_DEAL, "layout", "draw_chrome", "body_board")
	_bind(screen.sheets.war, LeagueScreen.MODE_WAR, "layout", "draw_chrome", "body_board")
	_bind(screen.sheets.news, LeagueScreen.MODE_NEWS, "layout", "draw_chrome", "body_board")
	_bind(screen.sheets.news_hub, LeagueScreen.MODE_NEWS_HUB, "layout", "draw_chrome",
		"body_board")
	_bind(screen.sheets.news_article, LeagueScreen.MODE_NEWS_ARTICLE, "layout", "draw_chrome",
		"body_board")
	screen.sheets.news_hub.screen = screen
	screen.sheets.news_article.screen = screen
	_bind(screen.sheets.networks, LeagueScreen.MODE_NETWORKS, "layout", "draw_chrome",
		"body_board")
	_bind(screen.sheets.jobs, LeagueScreen.MODE_JOBS, "layout", "draw_chrome", "body_board")
	_bind(screen.sheets.job, LeagueScreen.MODE_JOB, "layout", "draw_chrome", "body_board")
	_bind(screen.sheets.job_pick, LeagueScreen.MODE_JOB_PICK, "layout", "draw_chrome",
		"body_board")
	_bind(screen.sheets.rules, LeagueScreen.MODE_RULES, "layout", "draw_chrome", "rules_layer")
	_bind(screen.sheets.detail, LeagueScreen.MODE_DETAIL, "layout", "draw_chrome",
		"detail_layer")


func of(mode: String) -> LeaguePose:
	return _rows.get(mode) as LeaguePose


func size() -> int:
	return _rows.size()


func _bind(sheet: RefCounted, mode: String, layout: String, chrome: String,
		layer: String) -> void:
	_rows[mode] = LeaguePose.new(sheet, mode, layout, chrome, layer)