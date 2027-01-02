class_name LeagueStatsTableActions
extends RefCounted


static func category(screen: Object, cat: String) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	if LeagueStatsTabs.active(filters) != LeagueStatsTabs.PLAYERS:
		return false
	if not LeagueStatsPlayersSpec.CATEGORIES.has(cat):
		return false
	var state := LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.PLAYERS)
	state["category"] = cat
	state["sub"] = ""
	state["sort_col"] = ""
	state["sort_desc"] = true
	state["page"] = 0
	return LeagueStatsActions._commit(screen, filters)


static func sub_view(screen: Object, sub: String) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	if LeagueStatsTabs.active(filters) != LeagueStatsTabs.PLAYERS:
		return false
	if not LeagueStatsPlayersSpec.SUB_LABELS.has(sub):
		return false
	var state := LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.PLAYERS)
	state["sub"] = sub
	state["sort_col"] = ""
	state["sort_desc"] = true
	state["page"] = 0
	return LeagueStatsActions._commit(screen, filters)


static func col_sort(screen: Object, col: String) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	if LeagueStatsTabs.active(filters) != LeagueStatsTabs.PLAYERS:
		return false
	var state := LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.PLAYERS)
	var entry := _column_of(_columns_of(state), col)
	if entry.is_empty() or str(entry.get("sort", "")) == "":
		return false
	if str(state.get("sort_col", "")) == col:
		state["sort_desc"] = not bool(state.get("sort_desc", true))
	else:
		state["sort_col"] = col
		state["sort_desc"] = str(entry.get("sort", "desc")) != "asc"
	state["page"] = 0
	return LeagueStatsActions._commit(screen, filters)


static func attr_group(screen: Object, group: String) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	if LeagueStatsTabs.active(filters) != LeagueStatsTabs.EXPLORER:
		return false
	var state := LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.EXPLORER)
	if str(state.get("explore_kind", "clubs")) != "players":
		return false
	var ids: Array = LeagueStatsExplorerSpec.group_ids(group)
	if ids.is_empty():
		return false
	state["attr_group"] = group
	state["player_family"] = "attributes"
	state["player_metric"] = str(ids[0])
	state["scope"] = StatMetricCatalog.default_scope_for(str(ids[0]), StatMetrics.PLAYER)
	state["scope_id"] = StatMetricCatalog.first_scope_id(str(state["scope"]))
	state["page"] = 0
	return LeagueStatsActions._commit(screen, filters)


static func _columns_of(state: Dictionary) -> Array:
	var cat := str(state.get("category", ""))
	if not LeagueStatsPlayersSpec.is_category(cat):
		cat = LeagueStatsPlayersSpec.DEFAULT_CATEGORY
	var sub := str(state.get("sub", ""))
	if not LeagueStatsPlayersSpec.subs_for(cat).has(sub):
		sub = LeagueStatsPlayersSpec.default_sub(cat)
	return LeagueStatsPlayersSpec.columns(cat, sub)["wide"]


static func _column_of(cols: Array, col: String) -> Dictionary:
	for raw in cols:
		var entry: Dictionary = raw
		if str(entry.get("id", "")) == col:
			return entry
	return {}
