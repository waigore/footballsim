class_name LeagueStatsPlayersModel
extends RefCounted


const DAY_ONE_NOTE := "No season matches played yet — switch to Market & Value or Squad & Talent for live leaders."
const EMPTY_NOTE := "NO PLAYERS MATCH THESE FILTERS."
const UNAVAILABLE_NOTE := "NOT AVAILABLE IN THIS SAVE."


static func build(state: Dictionary, filters: Dictionary, view: Dictionary) -> Dictionary:
	var scope := StatMetricCatalog.resolve_scope(str(state.get("scope", "")),
		"player.overall", StatMetrics.PLAYER)
	state["scope"] = scope
	var block := LeagueStatsTableData.scope_block(state, scope)
	LeagueStatsTableData.fill_scope(view, scope, block)
	var scope_id := str(block.get("scope_id", ""))
	var query := str(filters.get("query", ""))
	view["hub_query"] = query
	view["hub_search_label"] = "SEARCH PLAYERS"
	view["scroll_focus"] = bool(filters.get("focus_scroll", false))
	var available := StatCohortIndex.shared().available()
	var played := LeagueStatsTableData.played(scope, scope_id) if available else 0
	var cat := _category(state, played)
	var sub := _sub(state, cat)
	var gk_only := sub == "clean_sheets" and (cat == "season_leaders" or cat == "career")
	var pos := str(state.get("position", ""))
	if not StatMetricCatalog.POSITION_GROUPS.has(pos):
		pos = ""
	if gk_only:
		pos = "GK"
	state["position"] = pos
	view["hub_categories"] = _options(LeagueStatsPlayersSpec.CATEGORIES, cat,
		LeagueStatsPlayersSpec.CATEGORY_LABELS)
	view["hub_subs"] = _options(LeagueStatsPlayersSpec.subs_for(cat), sub,
		LeagueStatsPlayersSpec.SUB_LABELS)
	view["hub_positions"] = LeagueStatsTableData.position_items(pos)
	if gk_only:
		for raw in view["hub_positions"]:
			var option: Dictionary = raw
			if str(option.get("id", "")) != "GK":
				option["disabled"] = true
	view["hub_gk_only"] = gk_only
	var cols := LeagueStatsPlayersSpec.columns(cat, sub)
	var def_col := LeagueStatsPlayersSpec.default_col(cat, sub)
	var sort_col := str(state.get("sort_col", ""))
	var sort_desc := bool(state.get("sort_desc", true))
	if sort_col == "" or not _sortable(cols["wide"], sort_col):
		sort_col = def_col
		sort_desc = LeagueStatsPlayersSpec.first_dir(cols["wide"], def_col)
	state["sort_col"] = sort_col
	state["sort_desc"] = sort_desc
	var custom := sort_col != def_col \
		or sort_desc != LeagueStatsPlayersSpec.first_dir(cols["wide"], def_col)
	var page := int(state.get("page", 0))
	var rows: Array = []
	var total := 0
	var pages := 1
	if available:
		var fetch := _fetcher(cat, sub, scope, scope_id, pos)
		var sliced := _slice(fetch, query, pos, page, custom, sort_col, sort_desc)
		rows = sliced.get("rows", [])
		total = int(sliced.get("total", rows.size()))
		pages = int(sliced.get("total_pages", 1))
		page = int(sliced.get("page", 1)) - 1
	state["page"] = page
	var stars := _star_set(view.get("player_interests", []))
	var focus: Dictionary = filters.get("focus", {}) if filters.get("focus") is Dictionary \
		else {}
	var focus_id := str(focus.get("id", "")) if str(focus.get("page", "")) == "player" else ""
	var table_rows: Array = []
	var offset := page * StatHubReads.PAGE_SIZE
	for i in range(rows.size()):
		var item := _row(rows[i] as Dictionary, stars, focus_id)
		(item["cells"] as Dictionary)["rank"] = LeagueStatsTableData.text_cell(
			str(offset + i + 1), "dim")
		table_rows.append(item)
	var empty_note := ""
	if not available:
		empty_note = UNAVAILABLE_NOTE
	elif table_rows.is_empty():
		if played <= 0 and (cat == "season_leaders" or cat == "form_rating"):
			empty_note = DAY_ONE_NOTE
		else:
			empty_note = EMPTY_NOTE
	return {"player": true, "wide_min": LeagueStatsPlayersSpec.WIDE_MIN,
		"mid_min": LeagueStatsTableLayout.MID_MIN,
		"cols_wide": cols["wide"], "cols_mid": cols["mid"], "cols_narrow": cols["narrow"],
		"rows": table_rows, "sort_col": sort_col, "sort_desc": sort_desc, "sortable": true,
		"available": available, "empty_note": empty_note, "compare_note": "",
		"page": page, "total": total, "total_pages": pages}


static func _slice(fetch: Callable, query: String, pos: String, page: int,
		custom: bool, sort_col: String, sort_desc: bool) -> Dictionary:
	if query.strip_edges() == "" and pos == "" and not custom:
		return fetch.call(page + 1)
	var all := LeagueStatsTableData.collect(fetch)
	var kept := LeagueStatsTableData.filtered(all["rows"], query, pos)
	if custom:
		kept = _sort_rows(kept, sort_col, sort_desc)
	return LeagueStatsTableData.paged(kept, page, int(all["played"]))


static func _sort_rows(rows: Array, sort_col: String, sort_desc: bool) -> Array:
	var pairs: Array = []
	for raw in rows:
		pairs.append({"raw": raw, "row": _row(raw as Dictionary, {}, "")})
	pairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var av := LeagueStatsTableData.number_of(a["row"] as Dictionary, sort_col)
		var bv := LeagueStatsTableData.number_of(b["row"] as Dictionary, sort_col)
		if av != bv:
			return av > bv if sort_desc else av < bv
		return StatHubReads.compare_name(a["raw"] as Dictionary,
			b["raw"] as Dictionary) < 0
	)
	var out: Array = []
	for item in pairs:
		out.append(item["raw"])
	return out


static func _category(state: Dictionary, played: int) -> String:
	var cat := str(state.get("category", ""))
	if not LeagueStatsPlayersSpec.is_category(cat):
		cat = LeagueStatsPlayersSpec.DEFAULT_CATEGORY if played > 0 \
			else LeagueStatsPlayersSpec.PRESEASON_CATEGORY
		state["category"] = cat
	return cat


static func _sub(state: Dictionary, cat: String) -> String:
	var subs: Array = LeagueStatsPlayersSpec.subs_for(cat)
	if subs.is_empty():
		state["sub"] = ""
		return ""
	var sub := str(state.get("sub", ""))
	if not subs.has(sub):
		sub = LeagueStatsPlayersSpec.default_sub(cat)
		state["sub"] = sub
	return sub


static func _fetcher(cat: String, sub: String, scope: String, scope_id: String,
		pos: String) -> Callable:
	if cat == "season_leaders":
		return func(page: int) -> Dictionary:
			return StatHubPlayers.season_leaders(scope, scope_id, sub, page)
	if cat == "form_rating":
		return func(page: int) -> Dictionary:
			return StatHubPlayers.season_leaders(scope, scope_id, "rating", page)
	if cat == "market_value":
		return func(page: int) -> Dictionary:
			return StatHubTalent.market(scope, scope_id, sub, page)
	if cat == "squad_talent":
		if sub == "rated":
			return func(page: int) -> Dictionary:
				return StatHubTalent.rated(scope, scope_id, pos, page)
		if sub == "youngsters":
			return func(page: int) -> Dictionary:
				return StatHubTalent.youngsters(scope, scope_id, page)
		if sub == "risers":
			return func(page: int) -> Dictionary:
				return StatHubTalent.risers(scope, scope_id, page)
		return func(page: int) -> Dictionary:
			return StatHubTalent.fallers(scope, scope_id, page)
	return func(page: int) -> Dictionary:
		return StatHubPlayers.career_leaders(scope, scope_id, sub, page)


static func _row(raw: Dictionary, stars: Dictionary, focus_id: String) -> Dictionary:
	var pid := str(raw.get("id", ""))
	return {"id": pid, "name": str(raw.get("name", "")),
		"club_id": str(raw.get("club_id", "")),
		"club_name": str(raw.get("club_name", "")),
		"position": str(raw.get("position_group", raw.get("position", ""))),
		"age": int(raw.get("age", 0)),
		"starred": stars.has(pid), "focus": focus_id != "" and focus_id == pid,
		"cells": _cells(raw), "pips": []}


static func _cells(raw: Dictionary) -> Dictionary:
	var c := {}
	c["rank"] = LeagueStatsTableData.text_cell(str(int(raw.get("rank", 0))), "dim")
	c["pos"] = LeagueStatsTableData.text_cell(
		str(raw.get("position_group", raw.get("position", ""))))
	c["age"] = LeagueStatsTableData.int_cell(raw.get("age", 0))
	for key in ["apps", "goals", "assists", "clean_sheets", "yellow", "red", "cards",
			"ovr"]:
		if raw.has(key):
			c[_key(key)] = LeagueStatsTableData.int_cell(raw[key])
	if raw.has("goals") or raw.has("assists"):
		c["contrib"] = LeagueStatsTableData.int_cell(
			int(raw.get("goals", 0)) + int(raw.get("assists", 0)))
	if raw.has("market_value"):
		c["value"] = LeagueStatsTableData.money_cell(raw["market_value"])
	if raw.has("wage"):
		c["wage"] = LeagueStatsTableData.money_cell(raw["wage"])
	if raw.has("contract_end"):
		var end := str(raw.get("contract_end", ""))
		c["contract"] = LeagueStatsTableData.text_cell("—" if end == "" else end, "dim")
	if raw.has("form"):
		var form := float(raw.get("form", -1.0))
		var cell := LeagueStatsTableData.text_cell("—", "dim", -1.0)
		if form >= 0.0:
			cell = LeagueStatsTableData.text_cell("%.1f" % form, "text", form)
		c["rating"] = cell
		c["recent"] = cell
	if raw.has("ovr_change"):
		var change := float(raw.get("ovr_change", 0.0))
		var amount := int(round(change))
		var text := "+%d" % amount if amount > 0 else str(amount)
		c["delta"] = LeagueStatsTableData.text_cell(text,
			"live" if amount > 0 else "danger", change)
	c["ga"] = LeagueStatsTableData.text_cell("—", "dim")
	return c


static func _key(field: String) -> String:
	if field == "clean_sheets":
		return "clean"
	return field


static func _star_set(list: Array) -> Dictionary:
	var out := {}
	for raw in list:
		out[str(raw)] = true
	return out


static func _options(keys: Array, selected: String, labels: Dictionary) -> Array:
	var out: Array = []
	for raw in keys:
		var key := str(raw)
		out.append({"id": key, "label": str(labels.get(key, key.to_upper())),
			"selected": key == selected})
	return out


static func _sortable(cols: Array, id: String) -> bool:
	for raw in cols:
		var col: Dictionary = raw
		if str(col.get("id", "")) == id and str(col.get("sort", "")) != "":
			return true
	return false
