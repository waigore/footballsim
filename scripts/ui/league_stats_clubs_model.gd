class_name LeagueStatsClubsModel
extends RefCounted


const EMPTY_NOTE := "NO CLUBS MATCH THESE FILTERS."
const UNAVAILABLE_NOTE := "NOT AVAILABLE IN THIS SAVE."
const WAGE_NOTE := "Wage vs position unlocks once domestic league matches have been played."


static func build(state: Dictionary, filters: Dictionary, view: Dictionary) -> Dictionary:
	var scope := StatMetricCatalog.resolve_scope(str(state.get("scope", "")),
		"club.cash", StatMetrics.CLUB)
	state["scope"] = scope
	var block := LeagueStatsTableData.scope_block(state, scope)
	LeagueStatsTableData.fill_scope(view, scope, block)
	var scope_id := str(block.get("scope_id", ""))
	var query := str(filters.get("query", ""))
	view["hub_query"] = query
	view["hub_search_label"] = "SEARCH CLUBS"
	view["scroll_focus"] = bool(filters.get("focus_scroll", false))
	view["hub_positions"] = []
	view["hub_gk_only"] = false
	var available := StatCohortIndex.shared().available()
	var played := LeagueStatsTableData.played(scope, scope_id) if available else 0
	var cat := _category(state)
	var sub := _sub(state, cat)
	view["hub_categories"] = _options(LeagueStatsClubsSpec.CATEGORIES, cat,
		LeagueStatsClubsSpec.CATEGORY_LABELS)
	view["hub_subs"] = _options(LeagueStatsClubsSpec.subs_for(cat), sub,
		LeagueStatsClubsSpec.SUB_LABELS)
	var cols := LeagueStatsClubsSpec.columns(cat, sub)
	var def_col := LeagueStatsClubsSpec.default_col(cat, sub)
	var def_desc := LeagueStatsClubsSpec.first_dir(cols["wide"], def_col) \
		if def_col != "" else true
	var sort_col := str(state.get("sort_col", ""))
	var sort_desc := bool(state.get("sort_desc", true))
	if sort_col == "" or not _sortable(cols["wide"], sort_col):
		sort_col = def_col
		sort_desc = def_desc
	state["sort_col"] = sort_col
	state["sort_desc"] = sort_desc
	var custom := sort_col != def_col or (def_col != "" and sort_desc != def_desc)
	var page := int(state.get("page", 0))
	var rows: Array = []
	var total := 0
	var pages := 1
	if available:
		var stars := _star_set(view.get("interests", []))
		var focus: Dictionary = filters.get("focus", {}) \
			if filters.get("focus") is Dictionary else {}
		var focus_id := str(focus.get("id", "")) if str(focus.get("page", "")) == "team" \
			else ""
		var sliced := _rows(cat, sub, scope, scope_id, query, page, custom, sort_col,
			sort_desc, played, stars, focus_id)
		rows = sliced.get("rows", [])
		total = int(sliced.get("total", rows.size()))
		pages = int(sliced.get("total_pages", 1))
		page = int(sliced.get("page", 1)) - 1
	state["page"] = page
	_renumber(rows, page)
	var empty_note := ""
	if not available:
		empty_note = UNAVAILABLE_NOTE
	elif rows.is_empty():
		empty_note = WAGE_NOTE if played <= 0 and cat == "wage_position" else EMPTY_NOTE
	var caption := LeagueStatsClubsSpec.CAPTION if cat == "table_form" else ""
	return {"player": false, "wide_min": LeagueStatsClubsSpec.wide_min(cat),
		"mid_min": LeagueStatsTableLayout.MID_MIN,
		"cols_wide": cols["wide"], "cols_mid": cols["mid"], "cols_narrow": cols["narrow"],
		"rows": rows, "sort_col": sort_col, "sort_desc": sort_desc, "sortable": true,
		"available": available, "empty_note": empty_note, "compare_note": "",
		"head_caption": caption, "page": page, "total": total, "total_pages": pages}


static func _category(state: Dictionary) -> String:
	var cat := str(state.get("category", ""))
	if not LeagueStatsClubsSpec.is_category(cat):
		cat = LeagueStatsClubsSpec.DEFAULT_CATEGORY
		state["category"] = cat
	return cat


static func _sub(state: Dictionary, cat: String) -> String:
	var subs: Array = LeagueStatsClubsSpec.subs_for(cat)
	if subs.is_empty():
		state["sub"] = ""
		return ""
	var sub := str(state.get("sub", ""))
	if not subs.has(sub):
		sub = LeagueStatsClubsSpec.default_sub(cat)
		state["sub"] = sub
	return sub


static func _rows(cat: String, sub: String, scope: String, scope_id: String, query: String,
		page: int, custom: bool, sort_col: String, sort_desc: bool, played: int,
		stars: Dictionary, focus_id: String) -> Dictionary:
	if cat == "continental":
		return _continental(sub, scope, scope_id, query, page, custom, sort_col, sort_desc,
			stars, focus_id)
	var fetch := _fetch(cat, sub, scope, scope_id, sort_col)
	if query.strip_edges() == "" and not custom:
		var sliced: Dictionary = fetch.call(page + 1)
		var raw_rows: Array = (sliced.get("rows", []) as Array).duplicate()
		raw_rows = _with_forms(raw_rows, cat, scope, scope_id)
		return {"rows": _map(raw_rows, cat, sub, stars, focus_id),
			"total": int(sliced.get("total", raw_rows.size())),
			"total_pages": int(sliced.get("total_pages", 1)),
			"page": int(sliced.get("page", 1))}
	var all := LeagueStatsTableData.collect(fetch)
	var raw_all := _with_forms(all["rows"], cat, scope, scope_id)
	var rows := LeagueStatsTableData.filtered(_map(raw_all, cat, sub, stars, focus_id),
		query, "")
	if custom:
		rows = LeagueStatsTableData.sort_rows(rows, sort_col, sort_desc)
	var local := LeagueStatsTableData.paged(rows, page, int(all["played"]))
	return {"rows": local.get("rows", []), "total": int(local.get("total", rows.size())),
		"total_pages": int(local.get("total_pages", 1)),
		"page": int(local.get("page", 1))}


static func _with_forms(rows: Array, cat: String, scope: String, scope_id: String) -> Array:
	if cat != "streaks":
		return rows
	var forms := {}
	var table := LeagueStatsTableData.collect(func(page: int) -> Dictionary:
		return StatHubClubs.table(scope, scope_id, page, "table"))
	for raw in table["rows"]:
		var row: Dictionary = raw
		forms[str(row.get("id", ""))] = row.get("form", [])
	var out: Array = []
	for raw in rows:
		var copy: Dictionary = (raw as Dictionary).duplicate()
		copy["form"] = forms.get(str(copy.get("id", "")), [])
		out.append(copy)
	return out


static func _fetch(cat: String, sub: String, scope: String, scope_id: String,
		sort_col: String) -> Callable:
	if cat == "table_form":
		return func(page: int) -> Dictionary:
			return StatHubClubs.table(scope, scope_id, page, sub)
	if cat == "attack_defense":
		var kind := "goals_against" if sub == "defense" else "goals_for"
		return func(page: int) -> Dictionary:
			return StatHubClubs.attack_defense(scope, scope_id, kind, page)
	if cat == "home_away":
		return func(page: int) -> Dictionary:
			return StatHubClubs.splits(scope, scope_id, sub, page)
	if cat == "streaks":
		var streak := "longest_win" if sub == "longest" else "current_win"
		return func(page: int) -> Dictionary:
			return StatHubClubs.streaks(scope, scope_id, streak, page)
	if cat == "finances":
		var key := _finance_key(sort_col)
		return func(page: int) -> Dictionary:
			return StatHubClubs.finances(scope, scope_id, key, page)
	return func(page: int) -> Dictionary:
		return StatHubClubs.wage_vs_position(scope, scope_id, page)


static func _finance_key(sort_col: String) -> String:
	match sort_col:
		"spend":
			return "transfer_spend"
		"income":
			return "transfer_income"
		"net":
			return "net_spend"
		"wage_bill":
			return "wage_bill"
		"budget":
			return "wage_budget"
		"ffp":
			return "ffp_headroom"
		"rep":
			return "reputation"
	return "cash"


static func _continental(sub: String, scope: String, scope_id: String, query: String,
		page: int, custom: bool, sort_col: String, sort_desc: bool, stars: Dictionary,
		focus_id: String) -> Dictionary:
	if not LeagueStatsClubsSpec.UEFA_SUBS.has(sub):
		var fetch := func(p: int) -> Dictionary:
			return StatHubClubs.rankings(scope, scope_id, sub, p)
		var all := LeagueStatsTableData.collect(fetch)
		var rows := LeagueStatsTableData.filtered(_map(all["rows"], "continental",
			sub, stars, focus_id), query, "")
		if custom:
			rows = LeagueStatsTableData.sort_rows(rows, sort_col, sort_desc)
		var local := LeagueStatsTableData.paged(rows, page, int(all["played"]))
		return {"rows": local.get("rows", []), "total": int(local.get("total", rows.size())),
			"total_pages": int(local.get("total_pages", 1)),
			"page": int(local.get("page", 1))}
	var parts := {}
	for metric in LeagueStatsClubsSpec.UEFA_SUBS:
		var got := LeagueStatsTableData.collect(func(p: int) -> Dictionary:
			return StatHubClubs.rankings(scope, scope_id, metric, p))
		var mapped := {}
		for raw in got["rows"]:
			mapped[str((raw as Dictionary).get("id", ""))] = raw
		parts[metric] = mapped
	var primary: Dictionary = parts[sub]
	var raw_rows: Array = []
	for cid in primary.keys():
		var base: Dictionary = primary[cid]
		var row := {
			"id": str(cid), "name": str(base.get("name", "")),
			"country": str(base.get("country", "")),
			"percentile": int(base.get("percentile", -1)), "rank": 0,
		}
		for metric in LeagueStatsClubsSpec.UEFA_SUBS:
			var found: Dictionary = (parts[metric] as Dictionary).get(cid, {})
			row[_metric_col(metric)] = float(found.get("value", 0.0))
		raw_rows.append(row)
	var rows := _map(raw_rows, "continental", sub, stars, focus_id)
	if query.strip_edges() != "":
		rows = LeagueStatsTableData.filtered(rows, query, "")
	if custom:
		rows = LeagueStatsTableData.sort_rows(rows, sort_col, sort_desc)
	var local := LeagueStatsTableData.paged(rows, page, 0)
	return {"rows": local.get("rows", []), "total": int(local.get("total", rows.size())),
		"total_pages": int(local.get("total_pages", 1)),
		"page": int(local.get("page", 1))}


static func _metric_col(metric: String) -> String:
	match metric:
		"uefa_seeding":
			return "seeding"
		"uefa_association":
			return "assoc"
	return "five_year"


static func _map(rows: Array, cat: String, sub: String, stars: Dictionary,
		focus_id: String) -> Array:
	var out: Array = []
	for raw in rows:
		out.append(_row(raw as Dictionary, cat, sub, stars, focus_id))
	return out


static func _row(raw: Dictionary, cat: String, sub: String, stars: Dictionary,
		focus_id: String) -> Dictionary:
	var id := str(raw.get("id", raw.get("club_id", "")))
	var name := str(raw.get("name", raw.get("club_name", "")))
	return {"id": id, "name": name, "club_id": id, "club_name": name,
		"position": "", "age": 0, "starred": stars.has(id),
		"focus": focus_id != "" and focus_id == id,
		"cells": _cells(raw, cat, sub), "pips": raw.get("form", [])}


static func _cells(raw: Dictionary, cat: String, sub: String) -> Dictionary:
	var c := {}
	c["rank"] = LeagueStatsTableData.text_cell(str(int(raw.get("rank", 0))), "dim")
	if cat == "table_form":
		for key in ["played", "won", "drawn", "lost", "points", "form_points"]:
			c[key if key != "form_points" else "fpts"] = \
				LeagueStatsTableData.int_cell(raw.get(key, 0))
		c["gd"] = _signed(raw.get("gd", 0))
		c["ppg"] = _decimal(raw.get("ppg", 0.0))
		c["clean"] = LeagueStatsTableData.int_cell(raw.get("clean_sheets", 0))
	elif cat == "attack_defense":
		for key in ["played", "gf", "ga", "clean_sheets"]:
			c[key if key != "clean_sheets" else "clean"] = \
				LeagueStatsTableData.int_cell(raw.get(key, 0))
		c["gd"] = _signed(raw.get("gd", 0))
		c["gf_rate"] = _decimal(raw.get("gf_per_match", 0.0))
		c["ga_rate"] = _decimal(raw.get("ga_per_match", 0.0))
	elif cat == "home_away":
		var block: Dictionary = raw.get(sub, raw)
		for key in ["played", "won", "drawn", "lost", "gf", "ga", "points"]:
			c[key] = LeagueStatsTableData.int_cell(block.get(key, 0))
		c["gd"] = _signed(block.get("gd", 0))
		c["record"] = LeagueStatsTableData.text_cell("%d-%d-%d" % [
			int(block.get("won", 0)), int(block.get("drawn", 0)),
			int(block.get("lost", 0))])
	elif cat == "streaks":
		_streak_cells(c, raw, sub)
	elif cat == "finances":
		_finance_cells(c, raw)
	elif cat == "wage_position":
		_wage_cells(c, raw)
	elif LeagueStatsClubsSpec.UEFA_SUBS.has(sub):
		for metric in LeagueStatsClubsSpec.UEFA_SUBS:
			c[_metric_col(metric)] = _decimal(raw.get(_metric_col(metric), 0.0))
		c["pct"] = LeagueStatsTableData.text_cell(
			StatMetricCatalog.cue("", int(raw.get("percentile", -1))), "soft")
	else:
		c["code"] = LeagueStatsTableData.int_cell(raw.get("rank", 0))
		c["country"] = LeagueStatsTableData.text_cell(str(raw.get("country", "")), "dim")
		c["pct"] = LeagueStatsTableData.text_cell(
			StatMetricCatalog.cue("", int(raw.get("percentile", -1))), "soft")
	return c


static func _streak_cells(c: Dictionary, raw: Dictionary, sub: String) -> void:
	var longest := sub == "longest"
	c["win"] = LeagueStatsTableData.int_cell(
		raw.get("longest_win" if longest else "win_streak", 0))
	c["unbeaten"] = LeagueStatsTableData.int_cell(
		raw.get("longest_unbeaten" if longest else "unbeaten_streak", 0))
	c["clean"] = LeagueStatsTableData.int_cell(
		raw.get("longest_clean_sheet" if longest else "clean_sheet_streak", 0))


static func _finance_cells(c: Dictionary, raw: Dictionary) -> void:
	for raw_key in ["cash", "wage_bill", "wage_budget", "ffp_headroom", "transfer_spend",
			"transfer_income"]:
		var key := str(raw_key)
		var out_id: String = key
		if key == "wage_budget":
			out_id = "budget"
		elif key == "ffp_headroom":
			out_id = "ffp"
		elif key == "transfer_spend":
			out_id = "spend"
		elif key == "transfer_income":
			out_id = "income"
		c[out_id] = LeagueStatsTableData.money_cell(raw.get(key, 0.0))
	var net := int(round(float(raw.get("net_spend", 0.0))))
	var text := "0"
	if net > 0:
		text = "+" + MarketCurrency.format(net)
	elif net < 0:
		text = "-" + MarketCurrency.format(absi(net))
	c["net"] = {"text": text, "tone": "dim" if net == 0 else "text", "value": float(net)}
	c["rep"] = LeagueStatsTableData.int_cell(raw.get("reputation", 0))


static func _wage_cells(c: Dictionary, raw: Dictionary) -> void:
	c["pos"] = LeagueStatsTableData.int_cell(raw.get("table_position", raw.get("position", 0)))
	c["wage_rank"] = LeagueStatsTableData.int_cell(raw.get("wage_rank", 0))
	var delta := int(round(float(raw.get("delta", 0.0))))
	var tone := "dim" if delta == 0 else ("live" if delta > 0 else "danger")
	c["delta"] = _signed(delta, tone)
	c["wage_bill"] = LeagueStatsTableData.money_cell(raw.get("wage_bill", 0.0))


static func _signed(value: Variant, tone: String = "text") -> Dictionary:
	var number := int(round(float(value)))
	var text := "0"
	if number > 0:
		text = "+%d" % number
	elif number < 0:
		text = str(number)
	return {"text": text, "tone": tone, "value": float(number)}


static func _decimal(value: Variant) -> Dictionary:
	var number := float(value)
	return {"text": "%.2f" % number, "tone": "text", "value": number}


static func _renumber(rows: Array, page: int) -> void:
	var offset := page * StatHubReads.PAGE_SIZE
	for i in range(rows.size()):
		var cells: Dictionary = (rows[i] as Dictionary).get("cells", {})
		cells["rank"] = LeagueStatsTableData.text_cell(str(offset + i + 1), "dim")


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
