class_name LeagueUiState
extends RefCounted


signal changed(scope: String)

const STATS_TAB_FIELDS := ["category", "sub", "attr_group", "scope", "scope_id",
	"position", "sort_col", "sort_desc", "page"]
const STATS_SUB_TABS := ["overview", "clubs", "players", "matchdays", "explorer"]

var mode := "wizard"
var wizard := {"name": "", "calendar_mode": "generated",
	"competitions": ["PL"], "floors": {"England": "PL"}, "floor_open": "", "cups_off": [],
	"regions_closed": ["south_america", "asia_oceania"],
	"uefa": true, "conmebol": false, "season_start": "europe", "season_start_override": false,
	"error": ""}
var europe := {"comp": "", "tab": "", "round": ""}
var europe_draw := {"competition": "", "round": "", "revealed": 0, "done": false, "t": 0.0}
var stats_filter := {}
var stats_return := {}
var report_filter := {"league": "", "interest": false}
var hub_filter := {"league": "", "interest": false}
var hub_filter_date := ""
var hub_scroll := 0.0
var interest_query := ""
var player_interest_query := ""
var player_interest_page := 0
var news_filter := {}
var news_article_id := 0
var news_unread := 0
var news_return := {}
var job_query := ""
var calendar_filter := ""
var cups_round := ""
var cup_focus := ""
var rules := {"target": "", "club_id": "", "rank": 0, "cups": {}, "playoff": ""}
var detail := {"toggled": {}, "floor_open": "", "error": ""}
var draw_state := {"shown": 0, "clock": 0.0}
var month := ""
var day := ""
var advance_target := ""
var advance_notice := ""
var day_fixtures: Array = []
var days_cache := {}
var report: Dictionary = {}
var roundup: Array = []
var saves: Array = []
var load_from := "menu"
var load_error := ""
var sys := {"status": "", "error": "", "naming": false, "name": ""}
var report_back := "hub"
var market_pages := {}
var war_pick := ""
var war_more := false
var war_rationale := ""
var loan_pick := ""
var market_notice := ""
var market_notice_day := ""


func _init() -> void:
	stats_filter = default_stats_filter()


func clear_market() -> void:
	market_pages = {}
	war_pick = ""
	war_more = false
	war_rationale = ""
	loan_pick = ""
	market_notice = ""
	market_notice_day = ""


func set_market_notice(text: String, day: String) -> void:
	market_notice = text
	market_notice_day = day


func market_notice_for(day: String) -> String:
	if market_notice == "" or market_notice_day != day:
		return ""
	return market_notice


func set_mode(next: String) -> void:
	if mode == next:
		return
	mode = next
	mark("mode")


func mark(scope: String) -> void:
	changed.emit(scope)


func open_wizard(uefa_available: bool, conmebol_available: bool = false) -> void:
	mode = "wizard"
	var floors := LeagueFloors.default_floors()
	var competitions := LeagueFloors.floor_set(floors)
	wizard = {"name": "", "calendar_mode": "generated",
		"competitions": competitions, "floors": floors, "floor_open": "",
		"seed": 0,
		"uefa": uefa_available and LeagueFloors.region_live(floors, "europe"),
		"conmebol": conmebol_available and LeagueFloors.region_live(floors, "south_america"),
		"cups_off": [], "regions_closed": LeagueWizardRegions.initial_closed(floors),
		"season_start": LeagueWizardActions.default_start(floors, competitions),
		"season_start_override": false, "error": "",
		"kickoff_note": "", "busy_step": ""}
	wizard["kickoff_note"] = LeagueWizardActions.kickoff_note_for(
		wizard["competitions"], str(wizard["season_start"]))
	mark("wizard")


func set_filter(scope: String, key: String, value: Variant) -> void:
	if scope == "stats":
		if stats_filter.get(key, null) == value:
			return
		stats_filter[key] = value
	elif scope == "report":
		if report_filter.get(key, null) == value:
			return
		report_filter[key] = value
	else:
		return
	mark(scope)


static func default_stats_filter() -> Dictionary:
	var tabs := {}
	for tab in STATS_SUB_TABS:
		tabs[tab] = stats_tab_default(tab)
	return {
		"league": "", "month": "", "team": "", "stat": "goals",
		"tab": "overview", "page": 1, "explore_kind": "clubs",
		"club_family": str((tabs["explorer"] as Dictionary)["club_family"]),
		"club_metric": str((tabs["explorer"] as Dictionary)["club_metric"]),
		"player_family": str((tabs["explorer"] as Dictionary)["player_family"]),
		"player_metric": str((tabs["explorer"] as Dictionary)["player_metric"]),
		"scope": str((tabs["overview"] as Dictionary)["scope"]),
		"scope_id": str((tabs["overview"] as Dictionary)["scope_id"]),
		"category": "", "sub": "", "sort_col": "", "sec": "matchdays", "attr_group": "",
		"position": "", "query": "", "sort_desc": true, "focus": {}, "focus_scroll": false,
		"overview": tabs["overview"], "clubs": tabs["clubs"],
		"players": tabs["players"], "matchdays": tabs["matchdays"],
		"explorer": tabs["explorer"],
	}


static func stats_tab_default(tab: String) -> Dictionary:
	if tab == "overview":
		return {"scope": StatMetrics.LEAGUE, "scope_id": "", "page": 0}
	if tab == "explorer":
		return {"scope": "", "scope_id": "", "position": "", "sort_desc": true,
			"page": 0, "explore_kind": "clubs", "attr_group": "",
			"club_family": "coefficients", "club_metric": "club.uefa_five_year",
			"player_family": "overall", "player_metric": "player.overall"}
	if tab == "matchdays":
		return {"sec": "matchdays", "scope": StatMetrics.LEAGUE, "scope_id": "",
			"position": "", "sort_col": "", "sort_desc": true, "page": 0}
	if tab == "players":
		return {"category": "", "sub": "", "scope": StatMetrics.LEAGUE, "scope_id": "",
			"position": "", "sort_col": "", "sort_desc": true, "page": 0}
	if tab == "clubs":
		return {"category": "", "sub": "", "scope": StatMetrics.LEAGUE, "scope_id": "",
			"position": "", "sort_col": "", "sort_desc": true, "page": 0}
	return {"family": "coefficients", "metric": "club.uefa_five_year",
		"scope": StatMetrics.LEAGUE, "scope_id": "", "position": "",
		"sort_desc": true, "page": 0}


static func stats_tab_of(filters: Dictionary, tab: String) -> Dictionary:
	if not STATS_SUB_TABS.has(tab):
		return filters
	var raw: Variant = filters.get(tab)
	if raw is Dictionary:
		var found := raw as Dictionary
		var defaults := stats_tab_default(tab)
		for key in defaults:
			if not found.has(key):
				found[key] = defaults[key]
		return found
	var fresh := stats_tab_default(tab)
	if str(filters.get("tab", "")) == tab:
		_seed_tab(filters, fresh, tab)
	filters[tab] = fresh
	return fresh


static func _seed_tab(filters: Dictionary, fresh: Dictionary, tab: String) -> void:
	if tab == "explorer":
		if filters.has("explore_kind"):
			fresh["explore_kind"] = str(filters["explore_kind"])
		for key in ["club_family", "club_metric", "player_family", "player_metric"]:
			if filters.has(key) and str(filters[key]) != "":
				fresh[key] = str(filters[key])
	for key in ["scope", "scope_id", "position", "sort_desc"]:
		if fresh.has(key) and filters.has(key):
			fresh[key] = filters[key]
	if filters.has("page"):
		fresh["page"] = maxi(int(filters["page"]) - 1, 0)


static func stats_project(filters: Dictionary) -> void:
	var overview := stats_tab_of(filters, "overview")
	var clubs := stats_tab_of(filters, "clubs")
	var players := stats_tab_of(filters, "players")
	var matchdays := stats_tab_of(filters, "matchdays")
	var explorer := stats_tab_of(filters, "explorer")
	filters["club_family"] = str(explorer.get("club_family", ""))
	filters["club_metric"] = str(explorer.get("club_metric", ""))
	filters["player_family"] = str(explorer.get("player_family", ""))
	filters["player_metric"] = str(explorer.get("player_metric", ""))
	var tab := LeagueStatsTabs.canonical(str(filters.get("tab", "")))
	if tab == "":
		tab = "overview"
	filters["tab"] = tab
	if tab == "clubs":
		_project_tab(filters, clubs)
	elif tab == "players":
		_project_tab(filters, players)
	elif tab == "matchdays":
		_project_tab(filters, matchdays)
		filters["sec"] = str(matchdays.get("sec", "matchdays"))
	elif tab == "overview":
		filters["scope"] = str(overview.get("scope", StatMetrics.LEAGUE))
		filters["scope_id"] = str(overview.get("scope_id", ""))
		filters["page"] = int(overview.get("page", 0)) + 1
	elif tab == "explorer":
		_project_tab(filters, explorer)
		var kind := str(explorer.get("explore_kind", "clubs"))
		filters["explore_kind"] = kind
		if kind == "players":
			filters["player_family"] = str(explorer.get("player_family", ""))
			filters["player_metric"] = str(explorer.get("player_metric", ""))
		else:
			filters["club_family"] = str(explorer.get("club_family", ""))
			filters["club_metric"] = str(explorer.get("club_metric", ""))


static func _project_tab(filters: Dictionary, state: Dictionary) -> void:
	for key in STATS_TAB_FIELDS:
		if not state.has(key):
			continue
		if key == "page":
			filters[key] = int(state[key]) + 1
		else:
			filters[key] = state[key]
