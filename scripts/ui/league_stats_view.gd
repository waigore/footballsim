class_name LeagueStatsView
extends RefCounted


const POSITION_GROUPS := ["", "GK", "CB", "FB", "PIVOT", "WING", "CAM", "ST"]
const SCOPE_ORDER := [StatMetrics.LEAGUE, StatMetrics.COUNTRY,
	StatMetrics.CONTINENT, StatMetrics.WORLD]
const PAGE_SIZE := 50


static func build(screen: Object, state: Dictionary) -> Dictionary:
	var season = screen.season
	var filters: Dictionary = screen.state.stats_filter
	var tab := LeagueStatsTabs.active(filters)
	var legacy := tab == LeagueStatsTabs.MATCHDAYS
	var days: Array = _days(season, filters) if legacy else []
	var view := {"name": state.get("name", ""), "complete": bool(state.get("complete", false)),
		"reports": days, "interests": state.get("interests", []),
		"player_interests": state.get("player_interests", []),
		"played": int(state.get("played", 0)),
		"competitions": state.get("competitions", []), "filters": filters,
		"leaders": _leaders(season, filters) if legacy else [], "touch": bool(screen.touch),
		"hub": tab, "tab": tab}
	if tab == LeagueStatsTabs.OVERVIEW:
		_fill_overview(view, filters)
	elif tab == LeagueStatsTabs.CLUBS:
		_fill_hub(view, filters, LeagueUiState.stats_tab_of(filters, tab), StatMetrics.CLUB)
	elif tab == LeagueStatsTabs.PLAYERS:
		_fill_hub(view, filters, LeagueUiState.stats_tab_of(filters, tab), StatMetrics.PLAYER)
	elif tab == LeagueStatsTabs.EXPLORER:
		_fill_explorer(view, filters)
	LeagueUiState.stats_project(filters)
	return view


static func _fill_overview(view: Dictionary, filters: Dictionary) -> void:
	var state := LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.OVERVIEW)
	var scope := str(state.get("scope", StatMetrics.LEAGUE))
	if not SCOPE_ORDER.has(scope):
		scope = StatMetrics.LEAGUE
	state["scope"] = scope
	var index := StatCohortIndex.shared()
	var available_scope := index.available()
	var ids: Array = []
	if available_scope and scope != StatMetrics.WORLD:
		ids = index.scope_ids(scope)
	var scope_id := str(state.get("scope_id", ""))
	if scope == StatMetrics.WORLD or ids.is_empty():
		scope_id = ""
	elif not ids.has(scope_id):
		scope_id = str(ids[0])
	state["scope_id"] = scope_id
	var label := str(StatMetricCatalog.SCOPE_LABELS.get(scope, scope.to_upper()))
	if available_scope and scope != StatMetrics.WORLD:
		var computed := index.scope_label("", scope, scope_id)
		if computed != "":
			label = computed
	if scope == StatMetrics.WORLD:
		label = "WORLD"
	var overview := LeagueStatsOverviewLayout.model(scope, scope_id)
	_annotate(overview, view)
	view["hub_scopes"] = _scope_items(scope)
	view["hub_scope"] = scope
	view["hub_scope_id"] = scope_id
	view["hub_scope_ids"] = ids
	view["hub_scope_index"] = ids.find(scope_id)
	view["hub_scope_label"] = label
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
		_fill_hub(view, filters, state, metric_kind, "player_family", "player_metric")
	else:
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
		kind: String, family_key: String = "family", metric_key: String = "metric") -> void:
	var is_club := kind == StatMetrics.CLUB
	var families: Array = StatMetrics.CLUB_FAMILIES if is_club else StatMetrics.PLAYER_FAMILIES
	var family := str(state.get(family_key, families[0]))
	if not families.has(family):
		family = str(families[0])
	state[family_key] = family
	var entries: Array = _entries(kind, family)
	var metric := str(state.get(metric_key, ""))
	if not _has_entry(entries, metric):
		metric = str((entries[0] as Dictionary).get("id", "")) if not entries.is_empty() else ""
	state[metric_key] = metric
	var scope := _scope_for(str(state.get("scope", "")), metric, is_club)
	state["scope"] = scope
	var index := StatCohortIndex.shared()
	var available_scope := index.available()
	var ids: Array = []
	if available_scope and scope != StatMetrics.WORLD:
		ids = index.scope_ids(scope)
	var scope_id := str(state.get("scope_id", ""))
	if scope == StatMetrics.WORLD or ids.is_empty():
		scope_id = ""
	elif scope_id == "" or not ids.has(scope_id):
		scope_id = str(ids[0])
	state["scope_id"] = scope_id
	var position := ""
	if not is_club:
		position = str(state.get("position", ""))
		if not POSITION_GROUPS.has(position):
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
	var label := str(StatMetricCatalog.SCOPE_LABELS.get(scope, scope.to_upper()))
	if available_scope and scope != StatMetrics.WORLD:
		var computed := index.scope_label(metric, scope, scope_id)
		if computed != "":
			label = computed
	if scope == StatMetrics.WORLD:
		label = "WORLD"
	view["hub_families"] = _family_items(families, family)
	view["hub_metrics"] = _entry_items(entries, metric)
	view["hub_scopes"] = _scope_items(scope)
	view["hub_scope"] = scope
	view["hub_scope_id"] = scope_id
	view["hub_scope_ids"] = ids
	view["hub_scope_index"] = ids.find(scope_id)
	view["hub_scope_label"] = label
	view["hub_positions"] = _position_items(position)
	view["hub_query"] = query
	view["hub_search_label"] = "SEARCH CLUBS" if is_club else "SEARCH PLAYERS"
	view["hub_sort_desc"] = sort_desc
	view["hub_family"] = family
	view["hub_metric"] = metric
	view["hub_metric_label"] = _metric_label(entries, metric)
	view["scroll_focus"] = bool(filters.get("focus_scroll", false))
	view.merge(_table(metric, kind, scope, scope_id, position, query, sort_desc,
		focus, available_scope, int(state.get("page", 0)), state), true)


static func _entries(kind: String, family: String) -> Array:
	var out: Array = []
	for raw in StatMetricCatalog.all_for(kind):
		var item: Dictionary = raw
		if str(item.get("hub_family", "")) == family:
			out.append(item)
	return out


static func _has_entry(entries: Array, metric: String) -> bool:
	if metric == "":
		return false
	for raw in entries:
		if str((raw as Dictionary).get("id", "")) == metric:
			return true
	return false


static func _metric_label(entries: Array, metric: String) -> String:
	for raw in entries:
		var item: Dictionary = raw
		if str(item.get("id", "")) == metric:
			return str(item.get("hub_label", ""))
	return ""


static func _scope_for(scope: String, metric: String, is_club: bool) -> String:
	if scope == StatMetrics.POSITION_LEAGUE:
		return StatMetrics.LEAGUE
	if SCOPE_ORDER.has(scope):
		return scope
	if not is_club:
		return StatMetrics.LEAGUE
	var fallback := StatMetrics.default_scope(metric)
	if fallback == StatMetrics.CONTINENT or fallback == StatMetrics.LEAGUE:
		return fallback
	return StatMetrics.LEAGUE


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


static func _scope_items(scope: String) -> Array:
	var out: Array = []
	for raw in SCOPE_ORDER:
		var key := str(raw)
		out.append({"id": key,
			"label": str(StatMetricCatalog.SCOPE_LABELS.get(key, key.to_upper())),
			"selected": key == scope})
	return out


static func _position_items(position: String) -> Array:
	var out: Array = []
	for raw in POSITION_GROUPS:
		var key := str(raw)
		out.append({"id": key, "label": "ALL" if key == "" else key,
			"selected": key == position})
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
				query, sort_desc, page, PAGE_SIZE, focus)
			var focus_index := int(result.get("focus_index", -1))
			var focus_page := int(result.get("focus_page", 0))
			if focus_index >= 0 and focus_page != int(result.get("page", 0)):
				result = index.leaderboard_page(metric, scope, scope_id, position,
					query, sort_desc, focus_page, PAGE_SIZE, focus)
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


static func _days(season: LeagueSeason, filters: Dictionary) -> Array:
	var days: Array = []
	if season == null:
		return days
	var dates := season.record.fixtures.dates()
	var query := str(filters.get("team", ""))
	var clubs := {}
	if query.strip_edges() != "":
		var ids: Array = []
		for date in dates:
			for fx in season.record.fixtures.on(date, str(filters.get("league", ""))):
				ids.append(str(fx.get("home_club_id", "")))
				ids.append(str(fx.get("away_club_id", "")))
		clubs = PLRepository.shared().clubs_by_ids(ids)
	for date in dates:
		if str(filters.get("month", "")) != "" and not date.begins_with(str(filters["month"])):
			continue
		var rows: Array = season.record.fixtures.on(date, str(filters.get("league", "")))
		var done: int = 0
		var leagues: Array = []
		for fx in rows:
			if str(fx["status"]) != "played":
				continue
			if not _team_matches(fx, query, clubs):
				continue
			done += 1
			var cid := str(fx.get("competition_id", ""))
			if not leagues.has(cid):
				leagues.append(cid)
		if done > 0:
			days.append({"date": date, "label": FixtureCalendar.day_label(date),
				"played": done, "matchday": int((rows[0] as Dictionary).get("matchday", 1)),
				"leagues": leagues})
	return days


static func _team_matches(fx: Dictionary, query: String, clubs: Dictionary) -> bool:
	if query.strip_edges() == "":
		return true
	for key in ["home_club_id", "away_club_id"]:
		var club: Dictionary = clubs.get(str(fx.get(key, "")), {})
		if EntitySearch.matches([club.get("name", ""), club.get("abbr", ""),
				club.get("short", "")], query):
			return true
	return false


static func _leaders(season: LeagueSeason, filters: Dictionary) -> Array:
	if season == null:
		return []
	var q := str(filters.get("team", "")).strip_edges().to_lower()
	var teams: Array = []
	if q != "":
		teams = _matching_clubs(q)
		if teams.is_empty():
			return []
	var rows := PLRepository.shared().sim_leaders(8, str(filters.get("league", "")),
		str(filters.get("stat", "goals")), teams)
	var stat := "assists" if str(filters.get("stat", "goals")) == "assists" else "goals"
	for row in rows:
		row["stat_value"] = int(row.get(stat, 0))
	return rows


static func _matching_clubs(query: String) -> Array:
	var teams: Array = []
	for hit in EntitySearch.run(query, EntitySearch.CLUB, 400):
		teams.append(str(hit["id"]))
	return teams
