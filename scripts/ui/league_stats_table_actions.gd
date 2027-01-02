class_name LeagueStatsTableActions
extends RefCounted


static func category(screen: Object, cat: String) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	var tab := LeagueStatsTabs.active(filters)
	if tab != LeagueStatsTabs.CLUBS and tab != LeagueStatsTabs.PLAYERS:
		return false
	var cats: Array = LeagueStatsClubsSpec.CATEGORIES if tab == LeagueStatsTabs.CLUBS \
		else LeagueStatsPlayersSpec.CATEGORIES
	if not cats.has(cat):
		return false
	var state := LeagueUiState.stats_tab_of(filters, tab)
	state["category"] = cat
	state["sub"] = ""
	state["sort_col"] = ""
	state["sort_desc"] = true
	state["page"] = 0
	return LeagueStatsActions._commit(screen, filters)


static func sub_view(screen: Object, sub: String) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	var tab := LeagueStatsTabs.active(filters)
	if tab != LeagueStatsTabs.CLUBS and tab != LeagueStatsTabs.PLAYERS:
		return false
	var known: Dictionary = LeagueStatsClubsSpec.SUB_LABELS if tab == LeagueStatsTabs.CLUBS \
		else LeagueStatsPlayersSpec.SUB_LABELS
	if not known.has(sub):
		return false
	var state := LeagueUiState.stats_tab_of(filters, tab)
	state["sub"] = sub
	state["sort_col"] = ""
	state["sort_desc"] = true
	state["page"] = 0
	return LeagueStatsActions._commit(screen, filters)


static func col_sort(screen: Object, col: String) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	var tab := LeagueStatsTabs.active(filters)
	if tab != LeagueStatsTabs.CLUBS and tab != LeagueStatsTabs.PLAYERS:
		return false
	var state := LeagueUiState.stats_tab_of(filters, tab)
	var entry := _column_of(_columns_of(tab, state), col)
	if entry.is_empty() or str(entry.get("sort", "")) == "":
		return false
	if str(state.get("sort_col", "")) == col:
		state["sort_desc"] = not bool(state.get("sort_desc", true))
	else:
		state["sort_col"] = col
		state["sort_desc"] = str(entry.get("sort", "desc")) != "asc"
	state["page"] = 0
	return LeagueStatsActions._commit(screen, filters)


static func rec_sub(screen: Object, sec: String) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	if LeagueStatsTabs.active(filters) != LeagueStatsTabs.MATCHDAYS:
		return false
	if not LeagueStatsView.RECORD_SECTIONS.has(sec):
		return false
	var state := LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.MATCHDAYS)
	state["sec"] = sec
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


static func _columns_of(tab: String, state: Dictionary) -> Array:
	if tab == LeagueStatsTabs.PLAYERS:
		var cat := str(state.get("category", ""))
		if not LeagueStatsPlayersSpec.is_category(cat):
			cat = LeagueStatsPlayersSpec.DEFAULT_CATEGORY
		var sub := str(state.get("sub", ""))
		if not LeagueStatsPlayersSpec.subs_for(cat).has(sub):
			sub = LeagueStatsPlayersSpec.default_sub(cat)
		return LeagueStatsPlayersSpec.columns(cat, sub)["wide"]
	var ccat := str(state.get("category", ""))
	if not LeagueStatsClubsSpec.is_category(ccat):
		ccat = LeagueStatsClubsSpec.DEFAULT_CATEGORY
	var csub := str(state.get("sub", ""))
	if not LeagueStatsClubsSpec.subs_for(ccat).has(csub):
		csub = LeagueStatsClubsSpec.default_sub(ccat)
	return LeagueStatsClubsSpec.columns(ccat, csub)["wide"]


static func _column_of(cols: Array, col: String) -> Dictionary:
	for raw in cols:
		var entry: Dictionary = raw
		if str(entry.get("id", "")) == col:
			return entry
	return {}
