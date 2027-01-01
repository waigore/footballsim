class_name LeagueUiState
extends RefCounted


signal changed(scope: String)

var mode := "wizard"
var wizard := {"name": "", "calendar_mode": "generated",
	"competitions": ["PL"], "floors": {"England": "PL"}, "floor_open": "", "cups_off": [],
	"regions_closed": ["south_america", "asia_oceania"],
	"uefa": true, "conmebol": false, "season_start": "europe", "season_start_override": false,
	"error": ""}
var europe := {"comp": "", "tab": "", "round": ""}
var europe_draw := {"competition": "", "round": "", "revealed": 0, "done": false, "t": 0.0}
var stats_filter := {
	"league": "", "month": "", "team": "", "stat": "goals",
	"tab": "clubs",
	"club_family": "coefficients", "club_metric": "club.uefa_five_year",
	"player_family": "overall", "player_metric": "player.overall",
	"scope": "", "scope_id": "", "position": "", "query": "",
	"sort_desc": true, "focus": {},
}
var stats_return := {}
var report_filter := {"league": "", "interest": false}
var hub_filter := {"league": "", "interest": false}
var hub_filter_date := ""
var hub_scroll := 0.0
var interest_query := ""
var player_interest_query := ""
var player_interest_page := 0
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
var news_filter := {"lens": "world", "category": "", "competition_id": "", "club_id": "",
	"player_id": "", "pick": "", "query": ""}
var news_article_id := 0
var news_unread := 0
var news_return := {}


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
