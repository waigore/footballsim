class_name StatHubOverview
extends RefCounted


static func overview(scope: String, scope_id: String) -> Dictionary:
	var bounds := StatHubReads.resolve(scope, scope_id)
	var eff: String = bounds[0]
	var sid: String = bounds[1]
	if not StatHubReads.valid_scope(eff, sid):
		return {"mode": "preseason", "scope": "", "scope_id": "",
			"played_matches": 0, "cards": []}
	var store := StatHubStore.shared()
	store.sync()
	var key := "overview|%s|%s" % [eff, sid]
	var found: Variant = store.cached(key, func() -> Dictionary:
		return _build(store, eff, sid))
	return found if found is Dictionary else {"mode": "preseason", "scope": eff,
		"scope_id": sid, "played_matches": 0, "cards": []}


static func _build(store: StatHubStore, eff: String, scope_id: String) -> Dictionary:
	var played := store._played_matches(eff, scope_id)
	var mode := "season" if played > 0 else "preseason"
	var cards := _season_cards(store, eff, scope_id) if mode == "season" \
		else _preseason_cards(store, eff, scope_id)
	return {"mode": mode, "scope": eff, "scope_id": scope_id,
		"played_matches": played, "cards": cards}


static func _season_cards(store: StatHubStore, eff: String, scope_id: String) -> Array:
	var cards: Array = []
	cards.append(_card("top_scorers", "TOP SCORERS", "players.season.goals",
		StatHubPlayers.season_leaders(eff, scope_id, "goals", 1), 5, "player"))
	cards.append(_card("in_form_clubs", "IN-FORM CLUBS", "clubs.table.form",
		StatHubClubs.table(eff, scope_id, 1, "form"), 5, "club"))
	cards.append(_season_transfer_card(eff, scope_id))
	cards.append(_card("best_youngsters", "BEST YOUNGSTERS (U21)", "players.youngsters",
		StatHubTalent.youngsters(eff, scope_id, 1), 5, "player"))
	cards.append(_best_xi_card(eff, scope_id))
	cards.append(_records_card(store, eff, scope_id))
	return cards


static func _preseason_cards(_store: StatHubStore, eff: String,
		scope_id: String) -> Array:
	var cards: Array = []
	cards.append(_card("top_rated", "TOP RATED PLAYERS", "players.rated",
		StatHubTalent.rated(eff, scope_id, "", 1), 5, "player"))
	cards.append(_card("most_valuable", "MOST VALUABLE PLAYERS", "players.market.value",
		StatHubTalent.market(eff, scope_id, "value", 1), 5, "player"))
	cards.append(_card("best_youngsters", "BEST YOUNGSTERS (U21)", "players.youngsters",
		StatHubTalent.youngsters(eff, scope_id, 1), 5, "player"))
	cards.append(_card("richest_clubs", "RICHEST CLUBS", "clubs.finances.cash",
		StatHubClubs.finances(eff, scope_id, "cash", 1), 5, "club"))
	cards.append(_preseason_transfer_card(eff, scope_id))
	cards.append(_best_xi_card(eff, scope_id))
	return cards


static func _season_transfer_card(eff: String, scope_id: String) -> Dictionary:
	var spend := StatHubClubs.finances(eff, scope_id, "transfer_spend", 1)
	if _has_positive(spend, "transfer_spend"):
		return _card("transfer_spend", "TRANSFER SPEND", "clubs.finances.transfer_spend",
			spend, 5, "club")
	return _card("most_valuable", "MOST VALUABLE PLAYERS", "players.market.value",
		StatHubTalent.market(eff, scope_id, "value", 1), 5, "player")


static func _preseason_transfer_card(eff: String, scope_id: String) -> Dictionary:
	var spend := StatHubClubs.finances(eff, scope_id, "transfer_spend", 1)
	if _has_positive(spend, "transfer_spend"):
		return _card("transfer_spend", "TRANSFER SPEND", "clubs.finances.transfer_spend",
			spend, 5, "club")
	return _card("highest_wage_bills", "HIGHEST WAGE BILLS", "clubs.finances.wage_bill",
		StatHubClubs.finances(eff, scope_id, "wage_bill", 1), 5, "club")


static func _has_positive(slice: Dictionary, field: String) -> bool:
	var rows: Array = slice.get("rows", [])
	if rows.is_empty():
		return false
	return float((rows[0] as Dictionary).get(field, 0.0)) > 0.0


static func _best_xi_card(eff: String, scope_id: String) -> Dictionary:
	var xi := StatHubBestXI.best_xi(eff, scope_id)
	var rows: Array = (xi.get("rows", []) as Array).duplicate()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a["score"]) != float(b["score"]):
			return float(a["score"]) > float(b["score"])
		return StatHubReads.compare_name(a, b) < 0
	)
	var mode := str(xi.get("mode", "preseason"))
	var title := "SEASON BEST XI" if mode == "season" else "PRE-SEASON BEST XI"
	var top: Array = rows.slice(0, mini(5, rows.size()))
	return {"id": "best_xi", "title": title, "query": "best_xi", "kind": "best_xi",
		"rows": top, "total": int(xi.get("total", rows.size()))}


static func _records_card(_store: StatHubStore, eff: String, scope_id: String) -> Dictionary:
	var wins := StatHubRecords.biggest_wins(eff, scope_id, 1)
	var scoring := StatHubRecords.highest_scoring(eff, scope_id, 1)
	var win_run := StatHubRecords.longest_streaks(eff, scope_id, "win", 1)
	var unbeaten_run := StatHubRecords.longest_streaks(eff, scope_id, "unbeaten", 1)
	var keepers := StatHubPlayers.season_leaders(eff, scope_id, "clean_sheets", 1)
	var has_match := _first(wins).size() > 0 or _first(scoring).size() > 0 \
		or _first(win_run).size() > 0 or _first(unbeaten_run).size() > 0
	if not has_match:
		return _card("career_top_scorers", "CAREER TOP SCORERS",
			"players.career.goals",
			StatHubPlayers.career_leaders(eff, scope_id, "goals", 1), 5, "player")
	var rows: Array = []
	_push_highlight(rows, "biggest_win", "BIGGEST WIN", _match_row(_first(wins)))
	var score_row := _match_row(_first(scoring))
	_push_highlight(rows, "highest_scoring", "HIGHEST SCORING", score_row)
	var win_row := _first(win_run)
	if not win_row.is_empty():
		rows.append({"kind": "longest_win_streak", "label": "LONGEST WIN STREAK",
			"headline": "%s · %d wins" % [str(win_row.get("abbr", win_row.get("name", ""))),
				int(win_row.get("streak", 0))], "row": win_row})
	var unbeaten_row := _first(unbeaten_run)
	if not unbeaten_row.is_empty():
		rows.append({"kind": "longest_unbeaten_streak", "label": "LONGEST UNBEATEN STREAK",
			"headline": "%s · %d unbeaten" % [
				str(unbeaten_row.get("abbr", unbeaten_row.get("name", ""))),
				int(unbeaten_row.get("streak", 0))], "row": unbeaten_row})
	var keeper_row := _first(keepers)
	if not keeper_row.is_empty():
		rows.append({"kind": "clean_sheet_leader", "label": "GOALKEEPER CLEAN SHEETS",
			"headline": "%s · %d clean sheets" % [str(keeper_row.get("name", "")),
				int(keeper_row.get("clean_sheets", 0))], "row": keeper_row})
	return {"id": "season_records", "title": "SEASON RECORDS & STREAKS",
		"query": "records", "kind": "record", "rows": rows.slice(0, mini(5, rows.size())),
		"total": rows.size()}


static func _first(slice: Dictionary) -> Dictionary:
	var rows: Array = slice.get("rows", [])
	if rows.is_empty():
		return {}
	return rows[0]


static func _match_row(row: Dictionary) -> Dictionary:
	if row.is_empty():
		return {}
	return {"kind": "match", "label": "",
		"headline": "%s %d-%d %s" % [str(row.get("home_abbr", "")),
			int(row.get("home_goals", 0)), int(row.get("away_goals", 0)),
			str(row.get("away_abbr", ""))], "row": row}


static func _push_highlight(rows: Array, kind: String, label: String,
		row: Dictionary) -> void:
	if row.is_empty():
		return
	row["kind"] = kind
	row["label"] = label
	rows.append(row)


static func _card(id: String, title: String, query: String, slice: Dictionary,
		limit: int, kind: String) -> Dictionary:
	var source: Array = slice.get("rows", [])
	var rows: Array = source.slice(0, mini(limit, source.size()))
	return {"id": id, "title": title, "query": query, "kind": kind,
		"rows": rows, "total": int(slice.get("total", source.size()))}
