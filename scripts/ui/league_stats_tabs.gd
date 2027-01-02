class_name LeagueStatsTabs
extends RefCounted


const OVERVIEW := "overview"
const PLAYERS := "players"
const CLUBS := "clubs"
const MATCHDAYS := "matchdays"
const EXPLORER := "explorer"
const ORDER := [OVERVIEW, PLAYERS, CLUBS, MATCHDAYS, EXPLORER]
const ALIASES := {"records": MATCHDAYS}


static func canonical(tab: String) -> String:
	var key := str(ALIASES.get(tab, tab))
	return key if ORDER.has(key) else ""


static func active(filters: Dictionary) -> String:
	var raw := str(filters.get("tab", ""))
	if raw == "" and (filters.has("league") or filters.has("month")
			or filters.has("team") or filters.has("stat")):
		raw = MATCHDAYS
	var key := canonical(raw)
	if key == "":
		key = OVERVIEW
	filters["tab"] = key
	return key


static func switch_to(filters: Dictionary, raw: String) -> bool:
	var target := canonical(raw)
	if target == "":
		return false
	var cur := active(filters)
	var had_query := str(filters.get("query", "")).strip_edges() != ""
	if had_query:
		_reset_tab_page(filters, cur)
	if target != cur:
		LeagueUiState.stats_tab_of(filters, target)
		filters["tab"] = target
	filters["query"] = ""
	filters["focus"] = {}
	filters["focus_scroll"] = false
	LeagueUiState.stats_project(filters)
	return true


static func reset_page(filters: Dictionary) -> void:
	_reset_tab_page(filters, active(filters))
	LeagueUiState.stats_project(filters)


static func _reset_tab_page(filters: Dictionary, tab: String) -> void:
	if not LeagueUiState.STATS_SUB_TABS.has(tab):
		return
	var state := LeagueUiState.stats_tab_of(filters, tab)
	if state.has("page"):
		state["page"] = 0
