class_name LeagueStatsView
extends RefCounted


const RECORD_SECTIONS := ["matchdays", "records", "best_xi"]
const RECORD_LABELS := {"matchdays": "MATCHDAYS", "records": "RECORDS", "best_xi": "BEST XI"}


static func build(screen: Object, state: Dictionary) -> Dictionary:
	var season = screen.season
	var filters: Dictionary = screen.state.stats_filter
	var tab := LeagueStatsTabs.active(filters)
	var rec_sec := ""
	var mstate: Dictionary = {}
	if tab == LeagueStatsTabs.MATCHDAYS:
		mstate = LeagueUiState.stats_tab_of(filters, tab)
		rec_sec = _rec_section(mstate)
	var legacy := tab == LeagueStatsTabs.MATCHDAYS and rec_sec == "matchdays"
	var days: Array = LeagueStatsMatchdayModel.days(season, filters) if legacy else []
	var view := {"name": state.get("name", ""), "complete": bool(state.get("complete", false)),
		"reports": days, "interests": state.get("interests", []),
		"player_interests": state.get("player_interests", []),
		"played": int(state.get("played", 0)),
		"competitions": state.get("competitions", []), "filters": filters,
		"leaders": LeagueStatsMatchdayModel.leaders(season, filters) if legacy else [],
		"touch": bool(screen.touch), "hub": tab, "tab": tab}
	if tab == LeagueStatsTabs.OVERVIEW:
		_fill_overview(view, filters)
	elif tab == LeagueStatsTabs.CLUBS or tab == LeagueStatsTabs.PLAYERS:
		_fill_curated(view, filters, tab)
	elif tab == LeagueStatsTabs.MATCHDAYS:
		view["rec_section"] = rec_sec
		view["rec_subs"] = _rec_subs(rec_sec)
		if rec_sec == "records":
			view["records"] = LeagueStatsRecordsModel.build(mstate, filters, view)
		elif rec_sec == "best_xi":
			view["best_xi"] = LeagueStatsBestXiModel.build(mstate, filters, view)
	elif tab == LeagueStatsTabs.EXPLORER:
		_fill_explorer(view, filters)
	LeagueUiState.stats_project(filters)
	return view


static func _rec_section(state: Dictionary) -> String:
	var sec := str(state.get("sec", "matchdays"))
	if not RECORD_SECTIONS.has(sec):
		sec = "matchdays"
		state["sec"] = sec
	return sec


static func _rec_subs(selected: String) -> Array:
	var out: Array = []
	for raw in RECORD_SECTIONS:
		var key := str(raw)
		out.append({"id": key, "label": str(RECORD_LABELS.get(key, key.to_upper())),
			"selected": key == selected})
	return out


static func _fill_curated(view: Dictionary, filters: Dictionary, tab: String) -> void:
	var state := LeagueUiState.stats_tab_of(filters, tab)
	if tab == LeagueStatsTabs.PLAYERS:
		view["table"] = LeagueStatsPlayersModel.build(state, filters, view)
	else:
		view["table"] = LeagueStatsClubsModel.build(state, filters, view)


static func _fill_overview(view: Dictionary, filters: Dictionary) -> void:
	var state := LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.OVERVIEW)
	var index := StatCohortIndex.shared()
	var available_scope := index.available()
	var scope := StatMetrics.LEAGUE if not StatCohortIndex.SCOPES.has(str(state.get("scope", ""))) \
		else str(state["scope"])
	state["scope"] = scope
	var block := LeagueStatsTableData.scope_block(state, scope)
	var overview := LeagueStatsOverviewLayout.model(scope, str(block.get("scope_id", "")))
	_annotate(overview, view)
	LeagueStatsTableData.fill_scope(view, scope, block)
	view["hub_status"] = str(overview.get("status", ""))
	view["overview"] = overview
	view["hub_query"] = ""
	view["scroll_focus"] = false


static func _fill_explorer(view: Dictionary, filters: Dictionary) -> void:
	var state := LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.EXPLORER)
	var kind := "players" if str(state.get("explore_kind", "clubs")) == "players" \
		else "clubs"
	state["explore_kind"] = kind
	var metric_kind := StatMetrics.PLAYER if kind == "players" else StatMetrics.CLUB
	if metric_kind == StatMetrics.PLAYER:
		var filter_ids: Array = []
		var pick := StatMetricCatalog.resolve_selection(StatMetrics.PLAYER,
			str(state.get("player_family", "")), str(state.get("player_metric", "")))
		if str(pick["family"]) == "attributes":
			var group := LeagueStatsExplorerSpec.resolve_group(state)
			filter_ids = LeagueStatsExplorerSpec.group_ids(group)
			view["hub_attr_groups"] = LeagueStatsExplorerSpec.group_items(group)
		else:
			view["hub_attr_groups"] = []
		_fill_hub(view, filters, state, metric_kind, "player_family", "player_metric",
			filter_ids)
	else:
		view["hub_attr_groups"] = []
		_fill_hub(view, filters, state, metric_kind, "club_family", "club_metric")
	view["hub_kind"] = kind
	view["hub_kinds"] = [
		{"id": "clubs", "label": "CLUBS", "selected": kind == "clubs"},
		{"id": "players", "label": "PLAYERS", "selected": kind == "players"},
	]


static func _annotate(overview: Dictionary, view: Dictionary) -> void:
	var interests: Array = view.get("interests", [])
	var player_interests: Array = view.get("player_interests", [])
	for raw_card in overview.get("cards", []):
		for raw_row in (raw_card as Dictionary).get("rows", []):
			var row: Dictionary = raw_row
			var kind := str(row.get("kind", ""))
			if kind == "club":
				row["starred"] = interests.has(str(row.get("id", "")))
			elif kind == "player" or kind == "best_xi":
				row["starred"] = player_interests.has(str(row.get("id", "")))


static func _fill_hub(view: Dictionary, filters: Dictionary, state: Dictionary,
		kind: String, family_key: String = "family", metric_key: String = "metric",
		filter_ids: Array = []) -> void:
	var is_club := kind == StatMetrics.CLUB
	var families: Array = StatMetrics.CLUB_FAMILIES if is_club else StatMetrics.PLAYER_FAMILIES
	var pick := StatMetricCatalog.resolve_selection(kind, str(state.get(family_key, "")),
		str(state.get(metric_key, "")))
	var family := str(pick["family"])
	var entries: Array = StatMetricCatalog.for_family(kind, family)
	if not filter_ids.is_empty():
		entries = _filter_entries(entries, filter_ids)
	var metric := str(state.get(metric_key, ""))
	if StatMetricCatalog.find_entry(entries, metric).is_empty():
		metric = str((entries[0] as Dictionary).get("id", "")) if not entries.is_empty() \
			else str(pick["metric"])
	state[family_key] = family
	state[metric_key] = metric
	var scope := StatMetricCatalog.resolve_scope(str(state.get("scope", "")), metric, kind)
	state["scope"] = scope
	var index := StatCohortIndex.shared()
	var available_scope := index.available()
	var block := LeagueStatsTableData.scope_block(state, scope)
	var scope_id := str(block.get("scope_id", ""))
	var position := ""
	if not is_club:
		position = str(state.get("position", ""))
		if not StatMetricCatalog.POSITION_GROUPS.has(position):
			position = ""
		state["position"] = position
	var query := str(filters.get("query", ""))
	var sort_desc := bool(state.get("sort_desc", true))
	state["sort_desc"] = sort_desc
	var focus: Dictionary = {}
	var raw_focus: Variant = filters.get("focus")
	if raw_focus is Dictionary:
		focus = raw_focus as Dictionary
	filters["focus"] = focus
	view["hub_families"] = _family_items(families, family)
	view["hub_metrics"] = _entry_items(entries, metric)
	view["hub_meaning"] = str(StatMetricCatalog.find_entry(entries, metric).get("meaning", ""))
	LeagueStatsTableData.fill_scope(view, scope, block)
	view["hub_positions"] = LeagueStatsTableData.position_items(position)
	view["hub_query"] = query
	view["hub_search_label"] = "SEARCH CLUBS" if is_club else "SEARCH PLAYERS"
	view["hub_sort_desc"] = sort_desc
	view["hub_family"] = family
	view["hub_metric"] = metric
	view["hub_metric_label"] = str(StatMetricCatalog.find_entry(entries, metric).get("hub_label", ""))
	view["scroll_focus"] = bool(filters.get("focus_scroll", false))
	view.merge(_table(metric, kind, scope, scope_id, position, query, sort_desc,
		focus, available_scope, int(state.get("page", 0)), state), true)


static func _filter_entries(entries: Array, ids: Array) -> Array:
	var out: Array = []
	for raw in entries:
		var entry: Dictionary = raw
		if ids.has(str(entry.get("id", ""))):
			out.append(entry)
	return out


static func _family_items(families: Array, family: String) -> Array:
	var out: Array = []
	for raw in families:
		var key := str(raw)
		out.append({"id": key,
			"label": str(StatMetricCatalog.FAMILY_LABELS.get(key, key.to_upper())),
			"selected": key == family})
	return out


static func _entry_items(entries: Array, metric: String) -> Array:
	var out: Array = []
	for raw in entries:
		var item: Dictionary = raw
		var id := str(item.get("id", ""))
		out.append({"id": id, "label": str(item.get("hub_label", id)),
			"selected": id == metric})
	return out


static func _table(metric: String, kind: String, scope: String, scope_id: String,
		position: String, query: String, sort_desc: bool, focus: Dictionary,
		available_scope: bool, page: int, state: Dictionary) -> Dictionary:
	var is_club := kind == StatMetrics.CLUB
	var rows: Array = []
	var empty_note := ""
	var compare_note := ""
	var total := 0
	var current_page := 0
	var total_pages := 0
	var available := false
	if metric != "" and available_scope:
		var index := StatCohortIndex.shared()
		var base := index.distribution(metric, scope, scope_id, "")
		available = not base.is_empty()
		if available:
			var dist := index.distribution(metric, scope, scope_id, position)
			var result := index.leaderboard_page(metric, scope, scope_id, position,
				query, sort_desc, page, StatCohortIndex.PAGE_SIZE, focus)
			var focus_index := int(result.get("focus_index", -1))
			var focus_page := int(result.get("focus_page", 0))
			if focus_index >= 0 and focus_page != int(result.get("page", 0)):
				result = index.leaderboard_page(metric, scope, scope_id, position,
					query, sort_desc, focus_page, StatCohortIndex.PAGE_SIZE, focus)
			rows = result.get("rows", []) as Array
			total = int(result.get("total", 0))
			current_page = int(result.get("page", 0))
			total_pages = int(result.get("total_pages", 0))
			state["page"] = current_page
			if rows.is_empty():
				empty_note = "NO CLUBS MATCH THESE FILTERS." if is_club else "NO PLAYERS MATCH THESE FILTERS."
			else:
				_decorate(rows, metric, kind, focus)
				if int(dist.get("count", 0)) < 2:
					compare_note = "NOT ENOUGH CLUBS TO COMPARE." if is_club else "NOT ENOUGH PLAYERS TO COMPARE."
		else:
			empty_note = "NOT AVAILABLE IN THIS SAVE."
			state["page"] = 0
	else:
		state["page"] = 0
	return {"hub_rows": rows, "hub_available": available, "hub_empty_note": empty_note,
		"hub_compare_note": compare_note, "hub_focus": focus,
		"hub_total": total, "hub_page": current_page, "hub_total_pages": total_pages}


static func _decorate(rows: Array, metric: String, kind: String, focus: Dictionary) -> void:
	var target := "team" if kind == StatMetrics.CLUB else "player"
	var focus_page := str(focus.get("page", ""))
	var focus_id := str(focus.get("id", ""))
	for raw in rows:
		var row: Dictionary = raw
		row["value_text"] = StatMetricCatalog.format(metric, row.get("value", 0.0))
		row["pct_text"] = StatMetricCatalog.cue(metric, int(row.get("percentile", -1)))
		row["focus"] = focus_page == target and focus_id == str(row.get("id", ""))
