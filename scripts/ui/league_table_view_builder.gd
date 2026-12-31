class_name LeagueTableViewBuilder
extends RefCounted


static func build(screen: Object, state: Dictionary, rules: Dictionary) -> Dictionary:
	var table_view := table_is(screen)
	var comps: Array = state.get("competitions", [])
	var sheets: Variant = screen.get("sheets")
	var book: Variant = (sheets as Object).get("book") if sheets is Object else null
	var raw_table: Variant = (book as Object).get("table") if book is Object else null
	var raw_tab: Variant = (raw_table as Object).get("league_tab") if raw_table is Object else null
	var raw_filter: Variant = (raw_table as Object).get("detail_filter") \
		if raw_table is Object else null
	var tab := str(raw_tab) if raw_tab != null else ""
	var filter := str(raw_filter) if raw_filter != null else "all"
	if tab == "" or not has_comp(comps, tab):
		tab = str(state.get("primary", "PL"))
	if filter != "all":
		var allowed := LeagueTableStrips.visible_comps(comps, filter)
		if not allowed.is_empty() and not has_comp(allowed, tab):
			tab = str((allowed[0] as Dictionary).get("id", tab))
	var tables: Dictionary = state.get("tables", {})
	var rules_by: Dictionary = state.get("rules_by", {})
	var out := {"table": tables.get(tab, state.get("table", [])),
		"rules": rules_by.get(tab, state.get("rules", rules)),
		"competitions": comps, "league_tab": tab, "filter": filter,
		"name": state.get("name", ""), "date": state.get("date", ""),
		"interests": state.get("interests", []),
		"touch": bool(screen.touch)}
	var raw_season: Variant = screen.get("season")
	var season: LeagueSeason = raw_season if raw_season is LeagueSeason else null
	var detail := "full"
	if season != null and season.save != null:
		detail = season.save.detail_of(tab)
	out["detail"] = detail
	if detail == "fast":
		out["fast_notice"] = true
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
	if table_view != null:
		out["tab_scroll"] = table_view.strips.tab_scroll
	return out


static func table_is(screen: Object) -> LeagueTableView:
	var sheets: Variant = screen.get("sheets")
	if sheets == null:
		return null
	var raw: Variant = (sheets as Object).get("book")
	if raw == null:
		return null
	var table: Variant = (raw as Object).get("table")
	return table as LeagueTableView if table is LeagueTableView else null


static func has_comp(comps: Array, competition_id: String) -> bool:
	for comp in comps:
		if str(comp.get("id", "")) == competition_id:
			return true
	return false
