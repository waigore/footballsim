class_name LeagueTableViewBuilder
extends RefCounted


static func build(screen: Object, state: Dictionary, rules: Dictionary) -> Dictionary:
	var tab := str(screen.sheets.book.table.league_tab)
	var comps: Array = state.get("competitions", [])
	if tab == "" or not has_comp(comps, tab):
		tab = str(state.get("primary", "PL"))
	var tables: Dictionary = state.get("tables", {})
	var rules_by: Dictionary = state.get("rules_by", {})
	var out := {"table": tables.get(tab, state.get("table", [])),
		"rules": rules_by.get(tab, state.get("rules", rules)),
		"competitions": comps, "league_tab": tab,
		"name": state.get("name", ""), "date": state.get("date", ""),
		"interests": state.get("interests", []),
		"touch": bool(screen.touch)}
	var raw_season: Variant = screen.get("season")
	var season: LeagueSeason = raw_season if raw_season is LeagueSeason else null
	if season != null and tab in ["SSL", "SCL"]:
		var swiss := SwissProjection.table(tab, out["table"], out["rules"])
		out["zones"] = swiss["zones"]
		out["markers"] = swiss["markers"]
		out["notice"] = str(swiss["notice"])
	if season != null and tab in ["SC3", "SD"]:
		var italy := ItalianProjection.table(season, tab, out["table"], out["rules"])
		out["zones"] = italy["zones"]
		out["markers"] = italy["markers"]
		out["notice"] = str(italy["notice"])
	var table = screen.get("sheets").get("book").get("table")
	if table is LeagueTableView:
		out["tab_scroll"] = (table as LeagueTableView).tab_scroll
	return out


static func has_comp(comps: Array, competition_id: String) -> bool:
	for comp in comps:
		if str(comp.get("id", "")) == competition_id:
			return true
	return false
