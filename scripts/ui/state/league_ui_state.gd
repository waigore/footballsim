class_name LeagueUiState
extends RefCounted


signal changed(scope: String)

var mode := "wizard"
var wizard := {"name": "", "calendar_mode": "generated",
	"competitions": ["PL"], "floors": {"England": "PL"}, "floor_open": "", "cups_off": [],
	"uefa": true, "conmebol": false, "season_start": "europe", "season_start_override": false,
	"error": ""}
var europe := {"comp": "", "tab": "", "round": ""}
var europe_draw := {"competition": "", "round": "", "revealed": 0, "done": false, "t": 0.0}
var stats_filter := {"league": "", "month": "", "team": "", "stat": "goals"}
var report_filter := {"league": "", "interest": false}
var hub_filter := {"league": "", "interest": false}
var hub_filter_date := ""
var hub_scroll := 0.0
var interest_query := ""
var busy_stop_ok := false
var interest_news_filter := ""
var interest_news_club := ""
var setup_query := ""
var setup_nation := ""
var setup_league := ""
var setup_tab := "pick"
var setup_alerts := ""
var player_interest_query := ""
var player_interest_page := 0
var job_query := ""
var calendar_filter := ""
var cups_round := ""
var cup_focus := ""
var rules := {"target": "", "club_id": "", "rank": 0, "cups": {}, "playoff": ""}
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
var sys := {"status": "", "error": "", "naming": false, "name": ""}
var report_back := "hub"
var market_menu := ""
var market_pages := {}
var war_pick := ""
var war_more := false
var loan_pick := ""


func clear_market() -> void:
	market_menu = ""
	market_pages = {}
	war_pick = ""
	war_more = false
	loan_pick = ""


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
	wizard = {"name": "", "calendar_mode": "generated",
		"competitions": LeagueFloors.floor_set(floors), "floors": floors, "floor_open": "",
		"uefa": uefa_available and LeagueFloors.region_live(floors, "europe"),
		"conmebol": conmebol_available and LeagueFloors.region_live(floors, "south_america"),
		"cups_off": [],
		"season_start": LeagueWizardActions.default_start(floors),
		"season_start_override": false, "error": ""}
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
