class_name LeagueTableViewBuilder
extends RefCounted


static func build(screen: Object, state: Dictionary, rules: Dictionary) -> Dictionary:
	var tab := str(screen.sheets.book.table.league_tab)
	var comps: Array = state.get("competitions", [])
	if tab == "" or not has_comp(comps, tab):
		tab = str(state.get("primary", "PL"))
	var tables: Dictionary = state.get("tables", {})
	var rules_by: Dictionary = state.get("rules_by", {})
	return {"table": tables.get(tab, state.get("table", [])),
		"rules": rules_by.get(tab, state.get("rules", rules)),
		"competitions": comps, "league_tab": tab,
		"name": state.get("name", ""), "date": state.get("date", ""),
		"interests": state.get("interests", []),
		"touch": bool(screen.touch)}


static func has_comp(comps: Array, competition_id: String) -> bool:
	for comp in comps:
		if str(comp.get("id", "")) == competition_id:
			return true
	return false
