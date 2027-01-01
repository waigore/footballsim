class_name LeagueStatsActions
extends RefCounted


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
	filters["explore_kind"] = kind
	var metric_kind := StatMetrics.PLAYER if kind == "players" else StatMetrics.CLUB
	var family_key := "player_family" if kind == "players" else "club_family"
	var metric_key := "player_metric" if kind == "players" else "club_metric"
	var families: Array = StatMetrics.PLAYER_FAMILIES if kind == "players" \
		else StatMetrics.CLUB_FAMILIES
	var family := str(filters.get(family_key, families[0]))
	if not families.has(family):
		family = str(families[0])
	var entries: Array = _entries(metric_kind, family)
	var metric := str(filters.get(metric_key, ""))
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
	var scope := str(filters.get("scope", StatMetrics.LEAGUE))
	var scope_id := str(filters.get("scope_id", ""))
	var tab := str(dest.get("tab", ""))
	if not LeagueStatsTabs.switch_to(filters, tab):
		return false
	var resolved := scope if SCOPE_ORDER.has(scope) else StatMetrics.LEAGUE
	filters["scope"] = resolved
	filters["scope_id"] = "" if resolved == StatMetrics.WORLD else scope_id
	var family := str(dest.get("family", ""))
	var metric := str(dest.get("metric", ""))
	if family != "" and metric != "":
		if tab == LeagueStatsTabs.CLUBS:
			filters["club_family"] = family
			filters["club_metric"] = metric
		elif tab == LeagueStatsTabs.PLAYERS:
			filters["player_family"] = family
			filters["player_metric"] = metric
	filters["position"] = ""
	filters["query"] = ""
	filters["sort_desc"] = true
	filters["focus"] = {}
	filters["focus_scroll"] = false
	filters["page"] = 1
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
	var key := "club_family" if kind == StatMetrics.CLUB else "player_family"
	filters[key] = family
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
	if kind == StatMetrics.CLUB:
		filters["club_family"] = family
		filters["club_metric"] = metric
	else:
		filters["player_family"] = family
		filters["player_metric"] = metric
	var scope := _default_scope(metric, kind)
	filters["scope"] = scope
	filters["scope_id"] = _first_scope_id(scope)
	filters["focus"] = {}
	LeagueStatsTabs.reset_page(filters)
	screen.refresh()


static func _scope(screen: Object, scope: String) -> bool:
	if not SCOPE_ORDER.has(scope):
		return false
	var filters: Dictionary = screen.state.stats_filter
	filters["scope"] = scope
	filters["scope_id"] = _first_scope_id(scope)
	filters["focus"] = {}
	LeagueStatsTabs.reset_page(filters)
	screen.refresh()
	return true


static func _cycle(screen: Object, delta: int) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	var scope := str(filters.get("scope", ""))
	if not SCOPE_ORDER.has(scope) or scope == StatMetrics.WORLD:
		return false
	var ids: Array = StatCohortIndex.shared().scope_ids(scope)
	if ids.size() < 2:
		return false
	var at: int = ids.find(str(filters.get("scope_id", "")))
	if at < 0:
		at = 0
	else:
		at = (at + delta + ids.size()) % ids.size()
	filters["scope_id"] = str(ids[at])
	filters["focus"] = {}
	LeagueStatsTabs.reset_page(filters)
	screen.refresh()
	return true


static func _position(screen: Object, group: String) -> bool:
	var pos := "" if group == "all" else group
	if not POSITION_GROUPS.has(pos):
		return false
	var filters: Dictionary = screen.state.stats_filter
	filters["position"] = pos
	filters["focus"] = {}
	LeagueStatsTabs.reset_page(filters)
	screen.refresh()
	return true


static func _sort(screen: Object) -> bool:
	var filters: Dictionary = screen.state.stats_filter
	filters["sort_desc"] = not bool(filters.get("sort_desc", true))
	filters["focus"] = {}
	LeagueStatsTabs.reset_page(filters)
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
	filters["tab"] = "players" if kind == StatMetrics.PLAYER else "clubs"
	if kind == StatMetrics.PLAYER:
		filters["player_family"] = str(entry.get("hub_family", ""))
		filters["player_metric"] = metric
	else:
		filters["club_family"] = str(entry.get("hub_family", ""))
		filters["club_metric"] = metric
	var resolved := scope if SCOPE_ORDER.has(scope) else _default_scope(metric, kind)
	filters["scope"] = resolved
	if resolved == StatMetrics.CONTINENT and metric == "club.uefa_five_year":
		filters["scope_id"] = "europe"
	else:
		filters["scope_id"] = _first_scope_id(resolved)
	filters["position"] = ""
	filters["query"] = ""
	filters["sort_desc"] = true
	filters["focus"] = {}
	filters["focus_scroll"] = false
	LeagueDoors.go(screen, LeagueScreen.MODE_STATS)
	screen.refresh()
	return true


static func _kind_of(filters: Dictionary) -> String:
	var tab := LeagueStatsTabs.canonical(str(filters.get("tab", "")))
	if tab == LeagueStatsTabs.CLUBS:
		return StatMetrics.CLUB
	if tab == LeagueStatsTabs.PLAYERS:
		return StatMetrics.PLAYER
	if tab == LeagueStatsTabs.EXPLORER:
		return StatMetrics.PLAYER if str(filters.get("explore_kind", "clubs")) == "players" \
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
