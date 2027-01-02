class_name LeagueStatsActions
extends RefCounted

const ACTION_AUTHORITY := {
	"statjump:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statscard:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statscat:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statscolsort:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsattrgrp:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statscycle:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsfamily:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statskind:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsleague:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsmetric:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsmonth:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statspage:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statspos:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsquery": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsrecsub:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsscope:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statssort:value": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statssub:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsstat:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statstab:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsteam": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}


static var ROUTES := {
	"statsleague:": func(screen: Object, rest: String) -> bool:
		screen.state.stats_filter["league"] = rest
		screen.refresh()
		return true,
	"statsmonth:": func(screen: Object, rest: String) -> bool:
		LeagueStatsActions._shift_month(screen, int(rest))
		return true,
	"statsstat:": func(screen: Object, rest: String) -> bool:
		screen.state.stats_filter["stat"] = rest
		screen.refresh()
		return true,
	"statsteam": func(screen: Object, _rest: String) -> bool:
		screen.refresh()
		return true,
	"statsquery": func(screen: Object, _rest: String) -> bool:
		LeagueStatsTabs.reset_page(screen.state.stats_filter)
		screen.refresh()
		return true,
	"statstab:": func(screen: Object, rest: String) -> bool:
		return LeagueStatsActions._tab(screen, rest),
	"statskind:": func(screen: Object, rest: String) -> bool:
		return LeagueStatsActions._kind(screen, rest),
	"statscard:": func(screen: Object, rest: String) -> bool:
		return LeagueStatsActions._card(screen, rest),
	"statscat:": func(screen: Object, rest: String) -> bool:
		return LeagueStatsTableActions.category(screen, rest),
	"statscolsort:": func(screen: Object, rest: String) -> bool:
		return LeagueStatsTableActions.col_sort(screen, rest),
	"statssub:": func(screen: Object, rest: String) -> bool:
		return LeagueStatsTableActions.sub_view(screen, rest),
	"statsrecsub:": func(screen: Object, rest: String) -> bool:
		return LeagueStatsTableActions.rec_sub(screen, rest),
	"statsattrgrp:": func(screen: Object, rest: String) -> bool:
		return LeagueStatsTableActions.attr_group(screen, rest),
	"statsfamily:": func(screen: Object, rest: String) -> bool:
		return LeagueStatsActions._family(screen, rest),
	"statsmetric:": func(screen: Object, rest: String) -> bool:
		return LeagueStatsActions._metric(screen, rest),
	"statsscope:": func(screen: Object, rest: String) -> bool:
		return LeagueStatsActions._scope(screen, rest),
	"statscycle:": func(screen: Object, rest: String) -> bool:
		return LeagueStatsActions._cycle(screen, int(rest)),
	"statspos:": func(screen: Object, rest: String) -> bool:
		return LeagueStatsActions._position(screen, rest),
	"statssort:value": func(screen: Object, _rest: String) -> bool:
		return LeagueStatsActions._sort(screen),
	"statspage:": func(screen: Object, rest: String) -> bool:
		return LeagueStatsActions._page(screen, int(rest)),
	"statjump:": func(screen: Object, rest: String) -> bool:
		return LeagueStatsActions._jump(screen, rest),
}


static func press(screen: Object, id: String) -> bool:
	return DoorRoutes.press(ROUTES, screen, id)


static func _commit(screen: Object, filters: Dictionary) -> bool:
	filters["focus"] = {}
	filters["focus_scroll"] = false
	LeagueUiState.stats_project(filters)
	screen.refresh()
	return true


static func leave_to_wiki(screen: Object) -> void:
	screen.wiki_return_requested.emit()


static func _shift_month(screen: Object, delta: int) -> void:
	var base := str(screen.state.stats_filter.get("month", ""))
	if base == "":
		var date := str(screen.season.state().get("date", "")) if screen.season != null else ""
		base = date.substr(0, 7)
	if base != "":
		screen.state.stats_filter["month"] = LeagueMonth.shift(base, delta)
	screen.refresh()


static func _tab(screen: Object, tab: String) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	if not LeagueStatsTabs.switch_to(filters, tab):
		return false
	_scroll_top(screen)
	screen.refresh()
	return true


static func _scroll_top(screen: Object) -> void:
	var body: Variant = screen.get("body")
	if body != null and body.has_method("scroll_to"):
		body.scroll_to(0.0)


static func _kind(screen: Object, kind: String) -> bool:
	if kind != "clubs" and kind != "players":
		return false
	var filters: Dictionary = screen.state.stats_filter
	if LeagueStatsTabs.active(filters) != LeagueStatsTabs.EXPLORER:
		return false
	var state := LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.EXPLORER)
	var metric_kind := StatMetrics.PLAYER if kind == "players" else StatMetrics.CLUB
	var prefix := "player_" if kind == "players" else "club_"
	var pick := StatMetricCatalog.resolve_selection(metric_kind,
		str(state.get(prefix + "family", "")), str(state.get(prefix + "metric", "")))
	_apply_metric(screen, metric_kind, str(pick["family"]), str(pick["metric"]))
	return true


static func _card(screen: Object, rest: String) -> bool:
	var parts := rest.split(":")
	if parts.size() != 2 or str(parts[0]) != "view_all":
		return false
	return _view_all(screen, str(parts[1]))


static func _view_all(screen: Object, card_id: String) -> bool:
	var dest := LeagueStatsOverviewLayout.destination(card_id)
	if dest.is_empty():
		return false
	var filters: Dictionary = screen.state.stats_filter
	var source := _active_state(filters)
	var scope := str(source.get("scope", StatMetrics.LEAGUE))
	var scope_id := str(source.get("scope_id", ""))
	var tab := str(dest.get("tab", ""))
	if not LeagueStatsTabs.switch_to(filters, tab):
		return false
	var target := LeagueUiState.stats_tab_of(filters, tab)
	var resolved := scope if StatCohortIndex.SCOPES.has(scope) else StatMetrics.LEAGUE
	target["scope"] = resolved
	target["scope_id"] = "" if resolved == StatMetrics.WORLD else scope_id
	var category := str(dest.get("category", ""))
	if category != "" and (tab == LeagueStatsTabs.CLUBS or tab == LeagueStatsTabs.PLAYERS):
		target["category"] = category
		target["sub"] = str(dest.get("sub", ""))
		target["sort_col"] = ""
		target["sort_desc"] = true
		target["position"] = ""
	if tab == LeagueStatsTabs.MATCHDAYS and dest.has("sec"):
		target["sec"] = str(dest.get("sec", ""))
	target["page"] = 0
	filters["query"] = ""
	_scroll_top(screen)
	return _commit(screen, filters)


static func _family(screen: Object, family: String) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	var kind := _kind_of(filters)
	if kind == "":
		return false
	var families: Array = StatMetrics.CLUB_FAMILIES if kind == StatMetrics.CLUB \
		else StatMetrics.PLAYER_FAMILIES
	if not families.has(family):
		return false
	var pick := StatMetricCatalog.resolve_selection(kind, family, "")
	_apply_metric(screen, kind, str(pick["family"]), str(pick["metric"]))
	return true


static func _metric(screen: Object, metric: String) -> bool:
	var entry := StatMetricCatalog.entry(metric)
	if entry.is_empty():
		return false
	var kind := str(entry.get("kind", ""))
	if kind != StatMetrics.CLUB and kind != StatMetrics.PLAYER:
		return false
	_apply_metric(screen, kind, str(entry.get("hub_family", "")), metric)
	return true


static func _apply_metric(screen: Object, kind: String, family: String,
		metric: String) -> void:
	var filters: Dictionary = screen.state.stats_filter
	var explorer := LeagueStatsTabs.active(filters) == LeagueStatsTabs.EXPLORER
	var state := LeagueUiState.stats_tab_of(filters,
		LeagueStatsTabs.EXPLORER if explorer else _metric_tab(filters, kind))
	if explorer:
		state["explore_kind"] = "players" if kind == StatMetrics.PLAYER else "clubs"
		var prefix := "player_" if kind == StatMetrics.PLAYER else "club_"
		state[prefix + "family"] = family
		state[prefix + "metric"] = metric
	else:
		state["family"] = family
		state["metric"] = metric
	var scope := StatMetricCatalog.default_scope_for(metric, kind)
	state["scope"] = scope
	state["scope_id"] = StatMetricCatalog.first_scope_id(scope)
	state["page"] = 0
	_commit(screen, filters)


static func _metric_tab(filters: Dictionary, kind: String) -> String:
	var tab := LeagueStatsTabs.active(filters)
	if tab == LeagueStatsTabs.CLUBS or tab == LeagueStatsTabs.PLAYERS:
		return tab
	return "players" if kind == StatMetrics.PLAYER else "clubs"


static func _scope(screen: Object, scope: String) -> bool:
	if not StatCohortIndex.SCOPES.has(scope):
		return false
	var filters: Dictionary = screen.state.stats_filter
	var state := _active_state(filters)
	state["scope"] = scope
	state["scope_id"] = StatMetricCatalog.first_scope_id(scope)
	state["page"] = 0
	return _commit(screen, filters)


static func _cycle(screen: Object, delta: int) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	var state := _active_state(filters)
	var scope := str(state.get("scope", ""))
	if not StatCohortIndex.SCOPES.has(scope) or scope == StatMetrics.WORLD:
		return false
	var ids: Array = StatCohortIndex.shared().scope_ids(scope)
	if ids.size() < 2:
		return false
	var at: int = ids.find(str(state.get("scope_id", "")))
	if at < 0:
		at = 0
	else:
		at = (at + delta + ids.size()) % ids.size()
	state["scope_id"] = str(ids[at])
	state["page"] = 0
	return _commit(screen, filters)


static func _position(screen: Object, group: String) -> bool:
	var pos := "" if group == "all" else group
	if not StatMetricCatalog.POSITION_GROUPS.has(pos):
		return false
	var filters: Dictionary = screen.state.stats_filter
	var tab := LeagueStatsTabs.active(filters)
	if tab != LeagueStatsTabs.PLAYERS and tab != LeagueStatsTabs.EXPLORER:
		return false
	var state := _active_state(filters)
	if tab == LeagueStatsTabs.PLAYERS and str(state.get("sub", "")) == "clean_sheets":
		return false
	state["position"] = pos
	state["page"] = 0
	return _commit(screen, filters)


static func _sort(screen: Object) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	if LeagueStatsTabs.active(filters) != LeagueStatsTabs.EXPLORER:
		return false
	var state := _active_state(filters)
	state["sort_desc"] = not bool(state.get("sort_desc", true))
	state["page"] = 0
	return _commit(screen, filters)


static func _page(screen: Object, delta: int) -> bool:
	if delta == 0:
		return false
	var filters: Dictionary = screen.state.stats_filter
	var tab := LeagueStatsTabs.active(filters)
	if tab != LeagueStatsTabs.CLUBS and tab != LeagueStatsTabs.PLAYERS \
			and tab != LeagueStatsTabs.EXPLORER:
		return false
	var state := LeagueUiState.stats_tab_of(filters, tab)
	state["page"] = maxi(int(state.get("page", 0)) + delta, 0)
	filters["focus"] = {}
	filters["focus_scroll"] = false
	LeagueUiState.stats_project(filters)
	_scroll_top(screen)
	screen.refresh()
	return true


static func _jump(screen: Object, rest: String) -> bool:
	var parts := rest.split(":")
	if parts.is_empty():
		return false
	var metric := str(parts[0])
	var scope := str(parts[1]) if parts.size() > 1 else ""
	var position := str(parts[2]) if parts.size() > 2 else ""
	var entry := StatMetricCatalog.entry(metric)
	if entry.is_empty():
		return false
	var kind := str(entry.get("kind", ""))
	var filters: Dictionary = screen.state.stats_filter
	if metric == "club.uefa_five_year" and scope == StatMetrics.CONTINENT:
		var clubs := LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.CLUBS)
		clubs["category"] = "continental"
		clubs["sub"] = "uefa_five_year"
		clubs["scope"] = StatMetrics.CONTINENT
		clubs["scope_id"] = "europe"
		clubs["position"] = ""
		clubs["sort_col"] = ""
		clubs["sort_desc"] = true
		clubs["page"] = 0
		filters["tab"] = LeagueStatsTabs.CLUBS
		filters["query"] = ""
		LeagueDoors.go(screen, LeagueScreen.MODE_STATS)
		return _commit(screen, filters)
	var explorer := LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.EXPLORER)
	var is_player := kind == StatMetrics.PLAYER
	explorer["explore_kind"] = "players" if is_player else "clubs"
	var prefix := "player_" if is_player else "club_"
	explorer[prefix + "family"] = str(entry.get("hub_family", ""))
	explorer[prefix + "metric"] = metric
	var resolved := scope if StatCohortIndex.SCOPES.has(scope) \
		else StatMetricCatalog.default_scope_for(metric, kind)
	explorer["scope"] = resolved
	explorer["scope_id"] = StatMetricCatalog.first_scope_id(resolved)
	explorer["position"] = position \
		if is_player and StatMetricCatalog.POSITION_GROUPS.has(position) else ""
	explorer["sort_desc"] = true
	explorer["page"] = 0
	filters["tab"] = LeagueStatsTabs.EXPLORER
	filters["query"] = ""
	LeagueDoors.go(screen, LeagueScreen.MODE_STATS)
	return _commit(screen, filters)


static func _active_state(filters: Dictionary) -> Dictionary:
	return LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.active(filters))


static func _last_page(filters: Dictionary, state: Dictionary, tab: String) -> int:
	var metric := _page_metric(state, tab)
	if metric == "":
		return 0
	var scope := str(state.get("scope", ""))
	var scope_id := ""
	if scope != StatMetrics.WORLD:
		scope_id = str(state.get("scope_id", ""))
		if scope_id == "":
			scope_id = StatMetricCatalog.first_scope_id(scope)
	var pos := _page_position(state, tab)
	var page := StatCohortIndex.shared().leaderboard_page(metric, scope, scope_id, pos,
		str(filters.get("query", "")), bool(state.get("sort_desc", true)), 0)
	return maxi(int(page.get("total_pages", 0)) - 1, 0)


static func _page_metric(state: Dictionary, tab: String) -> String:
	if tab == LeagueStatsTabs.EXPLORER:
		var kind := str(state.get("explore_kind", "clubs"))
		return str(state.get("player_metric", "")) if kind == "players" \
			else str(state.get("club_metric", ""))
	return str(state.get("metric", ""))


static func _page_position(state: Dictionary, tab: String) -> String:
	if tab == LeagueStatsTabs.PLAYERS:
		return str(state.get("position", ""))
	if tab == LeagueStatsTabs.EXPLORER \
			and str(state.get("explore_kind", "clubs")) == "players":
		return str(state.get("position", ""))
	return ""


static func _kind_of(filters: Dictionary) -> String:
	var tab := LeagueStatsTabs.canonical(str(filters.get("tab", "")))
	if tab == LeagueStatsTabs.CLUBS:
		return StatMetrics.CLUB
	if tab == LeagueStatsTabs.PLAYERS:
		return StatMetrics.PLAYER
	if tab == LeagueStatsTabs.EXPLORER:
		var state := LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.EXPLORER)
		return StatMetrics.PLAYER if str(state.get("explore_kind", "clubs")) == "players" \
			else StatMetrics.CLUB
	return ""
