class_name LeagueStatsTabs
extends RefCounted


const OVERVIEW := "overview"
const PLAYERS := "players"
const CLUBS := "clubs"
const MATCHDAYS := "matchdays"
const EXPLORER := "explorer"
const ORDER := [OVERVIEW, PLAYERS, CLUBS, MATCHDAYS, EXPLORER]
const ALIASES := {"records": MATCHDAYS}
const BASE_KEYS := ["scope", "scope_id", "page"]
const KEYS_OF := {
	OVERVIEW: BASE_KEYS,
	PLAYERS: ["scope", "scope_id", "query", "sort_desc", "position", "focus",
		"focus_scroll", "page", "player_family", "player_metric"],
	CLUBS: ["scope", "scope_id", "query", "sort_desc", "focus", "focus_scroll",
		"page", "club_family", "club_metric"],
	MATCHDAYS: ["scope", "scope_id", "page", "league", "month", "team", "stat"],
	EXPLORER: ["scope", "scope_id", "query", "sort_desc", "position", "focus",
		"focus_scroll", "page", "explore_kind", "club_family", "club_metric",
		"player_family", "player_metric"],
}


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
	if not (filters.get("tabs") is Dictionary):
		filters["tabs"] = {}
	return key


static func defaults(tab: String) -> Dictionary:
	var out := {"scope": StatMetrics.LEAGUE, "scope_id": "", "page": 1, "query": "",
		"sort_desc": true, "position": "", "focus": {}, "focus_scroll": false}
	match tab:
		CLUBS:
			out["club_family"] = str(StatMetrics.CLUB_FAMILIES[0])
			out["club_metric"] = ""
		PLAYERS:
			out["player_family"] = str(StatMetrics.PLAYER_FAMILIES[0])
			out["player_metric"] = ""
		MATCHDAYS:
			out["league"] = ""
			out["month"] = ""
			out["team"] = ""
			out["stat"] = "goals"
		EXPLORER:
			out["explore_kind"] = "clubs"
			out["scope"] = ""
			out["club_family"] = str(StatMetrics.CLUB_FAMILIES[0])
			out["club_metric"] = ""
			out["player_family"] = str(StatMetrics.PLAYER_FAMILIES[0])
			out["player_metric"] = ""
	return out


static func snapshot(filters: Dictionary, tab: String) -> Dictionary:
	var out := {}
	for raw in KEYS_OF.get(tab, BASE_KEYS):
		var key := str(raw)
		if filters.has(key):
			out[key] = _copy(filters[key])
	return out


static func switch_to(filters: Dictionary, raw: String) -> bool:
	var target := canonical(raw)
	if target == "":
		return false
	var cur := active(filters)
	if target != cur:
		var buckets: Dictionary = filters["tabs"]
		buckets[cur] = snapshot(filters, cur)
		var saved: Variant = buckets.get(target)
		_restore(filters, saved if saved is Dictionary else defaults(target), target)
		filters["tab"] = target
	var had_query := str(filters.get("query", "")).strip_edges() != ""
	filters["query"] = ""
	filters["focus"] = {}
	filters["focus_scroll"] = false
	if had_query:
		filters["page"] = 1
	return true


static func reset_page(filters: Dictionary) -> void:
	filters["page"] = 1


static func _restore(filters: Dictionary, source: Dictionary, target: String) -> void:
	var seed := defaults(target)
	for raw in KEYS_OF.get(target, BASE_KEYS):
		var key := str(raw)
		if source.has(key):
			filters[key] = _copy(source[key])
		elif seed.has(key):
			filters[key] = _copy(seed[key])


static func _copy(value: Variant) -> Variant:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	return value
