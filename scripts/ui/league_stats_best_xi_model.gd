class_name LeagueStatsBestXiModel
extends RefCounted


const WIDE_MIN := 900.0
const UNAVAILABLE := "NOT AVAILABLE IN THIS SAVE."
const LINES := [
	{"id": "attack", "label": "ATTACK", "slots": [9, 10, 11]},
	{"id": "midfield", "label": "MIDFIELD", "slots": [6, 8, 7]},
	{"id": "defense", "label": "DEFENSE", "slots": [2, 3, 4, 5]},
	{"id": "goalkeeper", "label": "GOALKEEPER", "slots": [1]},
]
const ALL_SLOTS := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
const SLOT_FAMILY := {1: "GK", 2: "FB", 3: "CB", 4: "CB", 5: "FB", 6: "PIVOT",
	7: "PIVOT", 8: "CAM", 9: "WING", 10: "ST", 11: "WING"}


static func build(state: Dictionary, _filters: Dictionary, view: Dictionary) -> Dictionary:
	var scope := StatMetricCatalog.resolve_scope(str(state.get("scope", "")),
		"club.season_points", StatMetrics.CLUB)
	state["scope"] = scope
	var block := LeagueStatsTableData.scope_block(state, scope)
	LeagueStatsTableData.fill_scope(view, scope, block)
	var scope_id := str(block.get("scope_id", ""))
	view["hub_query"] = ""
	view["scroll_focus"] = false
	var available := StatCohortIndex.shared().available()
	var raw: Dictionary = {"rows": [], "mode": "preseason", "min_apps": 0,
		"played_matches": 0}
	if available:
		raw = StatHubBestXI.best_xi(scope, scope_id)
	var mode := str(raw.get("mode", "preseason"))
	var min_apps := int(raw.get("min_apps", 0))
	var stars := _star_set(view.get("player_interests", []))
	var slots := {}
	for entry in raw.get("rows", []):
		var row: Dictionary = entry
		var slot := int(row.get("slot", 0))
		slots[slot] = {
			"id": str(row.get("id", "")), "name": str(row.get("name", "")),
			"club_id": str(row.get("club_id", "")),
			"club_name": str(row.get("club_name", "")),
			"position": str(row.get("position_group", "")),
			"ovr": int(row.get("ovr", 0)), "rating": float(row.get("rating", -1.0)),
			"score": float(row.get("score", 0.0)), "apps": int(row.get("apps", 0)),
			"goals": int(row.get("goals", 0)), "assists": int(row.get("assists", 0)),
			"clean_sheets": int(row.get("clean_sheets", 0)),
			"starred": stars.has(str(row.get("id", ""))),
		}
	var out := {"available": available, "mode": mode, "min_apps": min_apps,
		"played_matches": int(raw.get("played_matches", 0)), "slots": slots,
		"wide_min": WIDE_MIN, "scope_label": str(block.get("label", "")),
		"header": "SEASON BEST XI · 4-3-3" if mode == "season" \
			else "PRE-SEASON BEST XI · 4-3-3",
		"sub": ("MIN %d APPS" % min_apps) if mode == "season" \
			else "RANKED BY OVERALL RATING",
		"note": ""}
	if not available:
		out["note"] = UNAVAILABLE
	return out


static func rating_text(row: Dictionary, mode: String) -> String:
	if mode == "preseason":
		return str(int(row.get("ovr", 0)))
	return "%.1f" % float(row.get("score", 0.0))


static func output_text(row: Dictionary, slot: int, mode: String) -> String:
	if mode == "preseason":
		return "OVR %d" % int(row.get("ovr", 0))
	if str(SLOT_FAMILY.get(slot, "")) == "GK":
		return "%d CS" % int(row.get("clean_sheets", 0))
	return "%dG %dA" % [int(row.get("goals", 0)), int(row.get("assists", 0))]


static func _star_set(list: Array) -> Dictionary:
	var out := {}
	for raw in list:
		out[str(raw)] = true
	return out
