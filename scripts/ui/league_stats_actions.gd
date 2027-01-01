class_name LeagueStatsActions
extends RefCounted

const ACTION_AUTHORITY := {
	"statjump:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statscycle:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsfamily:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsleague:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsmetric:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsmonth:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statspage:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statspos:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsquery": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsscope:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statssort:value": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsstat:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statstab:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsteam": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



const POSITION_GROUPS := ["", "GK", "CB", "FB", "PIVOT", "WING", "CAM", "ST"]
const SCOPE_ORDER := [StatMetrics.LEAGUE, StatMetrics.COUNTRY,
	StatMetrics.CONTINENT, StatMetrics.WORLD]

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
	screen.refresh()
	return true


static func _kind(screen: Object, kind: String) -> bool:
	if kind != "clubs" and kind != "players":
		return false
	var filters: Dictionary = screen.state.stats_filter
	if LeagueStatsTabs.active(filters) != LeagueStatsTabs.EXPLORER:
		return false
	var state := LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.EXPLORER)
	state["explore_kind"] = kind
	var metric_kind := StatMetrics.PLAYER if kind == "players" else StatMetrics.CLUB
	var family_key := "player_family" if kind == "players" else "club_family"
	var metric_key := "player_metric" if kind == "players" else "club_metric"
	var families: Array = StatMetrics.PLAYER_FAMILIES if kind == "players" \
		else StatMetrics.CLUB_FAMILIES
	var family := str(state.get(family_key, families[0]))
	if not families.has(family):
		family = str(families[0])
	var entries: Array = _entries(metric_kind, family)
	var metric := str(state.get(metric_key, ""))
	if not _has_metric(entries, metric):
		metric = str((entries[0] as Dictionary).get("id", "")) if not entries.is_empty() else ""
	_apply_metric(screen, metric_kind, family, metric)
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
	var resolved := scope if SCOPE_ORDER.has(scope) else StatMetrics.LEAGUE
	target["scope"] = resolved
	target["scope_id"] = "" if resolved == StatMetrics.WORLD else scope_id
	var family := str(dest.get("family", ""))
	var metric := str(dest.get("metric", ""))
	if family != "" and metric != "":
		if tab == LeagueStatsTabs.CLUBS or tab == LeagueStatsTabs.PLAYERS:
			target["family"] = family
			target["metric"] = metric
	target["position"] = ""
	target["sort_desc"] = true
	target["page"] = 0
	filters["query"] = ""
	filters["focus"] = {}
	filters["focus_scroll"] = false
	LeagueUiState.stats_project(filters)
	screen.refresh()
	return true


static func _family(screen: Object, family: String) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	var kind := _kind_of(filters)
	if kind == "":
		return false
	var families: Array = StatMetrics.CLUB_FAMILIES if kind == StatMetrics.CLUB \
		else StatMetrics.PLAYER_FAMILIES
	if not families.has(family):
		return false
	var entries: Array = _entries(kind, family)
	var metric := str((entries[0] as Dictionary).get("id", "")) if not entries.is_empty() else ""
	_apply_metric(screen, kind, family, metric)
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
	var tab := LeagueStatsTabs.active(filters)
	var state: Dictionary
	if tab == LeagueStatsTabs.EXPLORER:
		state = LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.EXPLORER)
		state["explore_kind"] = "players" if kind == StatMetrics.PLAYER else "clubs"
		if kind == StatMetrics.PLAYER:
			state["player_family"] = family
			state["player_metric"] = metric
		else:
			state["club_family"] = family
			state["club_metric"] = metric
	elif tab == LeagueStatsTabs.CLUBS or tab == LeagueStatsTabs.PLAYERS:
		state = LeagueUiState.stats_tab_of(filters, tab)
		state["family"] = family
		state["metric"] = metric
	else:
		state = LeagueUiState.stats_tab_of(filters,
			"players" if kind == StatMetrics.PLAYER else "clubs")
		state["family"] = family
		state["metric"] = metric
	var scope := _default_scope(metric, kind)
	state["scope"] = scope
	state["scope_id"] = _first_scope_id(scope)
	state["page"] = 0
	filters["focus"] = {}
	filters["focus_scroll"] = false
	LeagueUiState.stats_project(filters)
	screen.refresh()


static func _scope(screen: Object, scope: String) -> bool:
	if not SCOPE_ORDER.has(scope):
		return false
	var filters: Dictionary = screen.state.stats_filter
	var state := _active_state(filters)
	state["scope"] = scope
	state["scope_id"] = _first_scope_id(scope)
	state["page"] = 0
	filters["focus"] = {}
	filters["focus_scroll"] = false
	LeagueUiState.stats_project(filters)
	screen.refresh()
	return true


static func _cycle(screen: Object, delta: int) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	var state := _active_state(filters)
	var scope := str(state.get("scope", ""))
	if not SCOPE_ORDER.has(scope) or scope == StatMetrics.WORLD:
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
	filters["focus"] = {}
	filters["focus_scroll"] = false
	LeagueUiState.stats_project(filters)
	screen.refresh()
	return true


static func _position(screen: Object, group: String) -> bool:
	var pos := "" if group == "all" else group
	if not POSITION_GROUPS.has(pos):
		return false
	var filters: Dictionary = screen.state.stats_filter
	if _kind_of(filters) == "":
		return false
	var state := _active_state(filters)
	state["position"] = pos
	state["page"] = 0
	filters["focus"] = {}
	filters["focus_scroll"] = false
	LeagueUiState.stats_project(filters)
	screen.refresh()
	return true


static func _sort(screen: Object) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	if _kind_of(filters) == "":
		return false
	var state := _active_state(filters)
	state["sort_desc"] = not bool(state.get("sort_desc", true))
	state["page"] = 0
	filters["focus"] = {}
	filters["focus_scroll"] = false
	LeagueUiState.stats_project(filters)
	screen.refresh()
	return true


static func _page(screen: Object, delta: int) -> bool:
	if delta == 0:
		return false
	var filters: Dictionary = screen.state.stats_filter
	var tab := LeagueStatsTabs.active(filters)
	if tab != LeagueStatsTabs.CLUBS and tab != LeagueStatsTabs.PLAYERS:
		return false
	var state := LeagueUiState.stats_tab_of(filters, tab)
	var last := _last_page(filters, state, tab)
	state["page"] = clampi(int(state.get("page", 0)) + delta, 0, last)
	filters["focus"] = {}
	filters["focus_scroll"] = false
	LeagueUiState.stats_project(filters)
	var body: Variant = screen.get("body")
	if body != null and body.has_method("scroll_to"):
		body.scroll_to(0.0)
	screen.refresh()
	return true


static func _jump(screen: Object, rest: String) -> bool:
	var parts := rest.split(":")
	if parts.is_empty():
		return false
	var metric := str(parts[0])
	var scope := str(parts[1]) if parts.size() > 1 else ""
	var entry := StatMetricCatalog.entry(metric)
	if entry.is_empty():
		return false
	var kind := str(entry.get("kind", ""))
	var filters: Dictionary = screen.state.stats_filter
	var tab := "players" if kind == StatMetrics.PLAYER else "clubs"
	var state := LeagueUiState.stats_tab_of(filters, tab)
	state["family"] = str(entry.get("hub_family", ""))
	state["metric"] = metric
	var resolved := scope if SCOPE_ORDER.has(scope) else _default_scope(metric, kind)
	state["scope"] = resolved
	if resolved == StatMetrics.CONTINENT and metric == "club.uefa_five_year":
		state["scope_id"] = "europe"
	else:
		state["scope_id"] = _first_scope_id(resolved)
	state["position"] = ""
	state["sort_desc"] = true
	state["page"] = 0
	filters["tab"] = tab
	filters["query"] = ""
	filters["focus"] = {}
	filters["focus_scroll"] = false
	LeagueUiState.stats_project(filters)
	LeagueDoors.go(screen, LeagueScreen.MODE_STATS)
	screen.refresh()
	return true


static func _active_state(filters: Dictionary) -> Dictionary:
	return LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.active(filters))


static func _last_page(filters: Dictionary, state: Dictionary, tab: String) -> int:
	var metric := str(state.get("metric", ""))
	if metric == "":
		return 0
	var scope := str(state.get("scope", ""))
	var scope_id := ""
	if scope != StatMetrics.WORLD:
		scope_id = str(state.get("scope_id", ""))
		if scope_id == "":
			scope_id = _first_scope_id(scope)
	var pos := str(state.get("position", "")) if tab == "players" else ""
	var page := StatCohortIndex.shared().leaderboard_page(metric, scope, scope_id, pos,
		str(filters.get("query", "")), bool(state.get("sort_desc", true)), 0)
	return maxi(int(page.get("total_pages", 0)) - 1, 0)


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


static func _has_metric(entries: Array, metric: String) -> bool:
	if metric == "":
		return false
	for raw in entries:
		if str((raw as Dictionary).get("id", "")) == metric:
			return true
	return false


static func _entries(kind: String, family: String) -> Array:
	var out: Array = []
	for raw in StatMetricCatalog.all_for(kind):
		var item: Dictionary = raw
		if str(item.get("hub_family", "")) == family:
			out.append(item)
	return out


static func _default_scope(metric: String, kind: String) -> String:
	if kind == StatMetrics.PLAYER:
		return StatMetrics.LEAGUE
	var fallback := StatMetrics.default_scope(metric)
	if fallback == StatMetrics.CONTINENT or fallback == StatMetrics.LEAGUE:
		return fallback
	return StatMetrics.LEAGUE


static func _first_scope_id(scope: String) -> String:
	if scope == StatMetrics.WORLD:
		return ""
	var index := StatCohortIndex.shared()
	if not index.available():
		return ""
	var ids: Array = index.scope_ids(scope)
	return str(ids[0]) if not ids.is_empty() else ""
