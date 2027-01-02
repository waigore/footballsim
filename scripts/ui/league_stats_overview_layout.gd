class_name LeagueStatsOverviewLayout
extends RefCounted


const BANNER := "PRE-SEASON · NO MATCHES PLAYED YET — SHOWING LIVE SQUAD, VALUE & FINANCE LEADERS"
const EMPTY_NOTE := "NO DATA IN THIS SCOPE YET."
const UNAVAILABLE := "NOT AVAILABLE IN THIS SAVE."
const GRID_MIN_W := 460.0
const GRID_MAX_COLS := 3
const GRID_GUTTER := 12.0
const CARD_PAD := 12.0
const CARD_GAP := 8.0
const CARD_RADIUS := 10
const ROW_GAP := 4.0
const BANNER_GAP := 10.0
const DOOR_GAP := 8.0
const DOOR_H := 32.0
const DOOR_MIN_W := 96.0
const DOOR_MAX_W := 148.0
const EYEBROW_SIZE := &"caption"
const TITLE_SIZE := &"subhead"
const NAME_SIZE := &"body"
const SUB_SIZE := &"caption"
const VALUE_SIZE := &"lead"
const SECONDARY_SIZE := &"caption"
const RECORD_TAGS := {"biggest_win": "WIN", "highest_scoring": "HIGH",
	"longest_win_streak": "W-ST", "longest_unbeaten_streak": "UNB",
	"clean_sheet_leader": "GK"}
const META := {
	"top_scorers": {"eyebrow": "SEASON LEADERS", "tab": "players",
		"category": "season_leaders", "sub": "goals", "value": "goals"},
	"in_form_clubs": {"eyebrow": "CLUB PERFORMANCE", "tab": "clubs",
		"category": "table_form", "sub": "form", "value": "form"},
	"transfer_spend": {"eyebrow": "MARKET & FINANCE", "tab": "clubs",
		"category": "finances", "sub": "transfers", "metric": "club.transfer_spend",
		"value": "money"},
	"most_valuable": {"eyebrow": "MARKET & VALUE", "tab": "players",
		"category": "market_value", "sub": "value", "value": "money"},
	"best_youngsters": {"eyebrow": "SQUAD & TALENT", "tab": "players",
		"category": "squad_talent", "sub": "youngsters", "value": "ovr"},
	"best_xi": {"eyebrow": "4-3-3 BEST XI · 11 PLAYERS", "tab": "matchdays",
		"category": "", "sub": "", "sec": "best_xi", "value": "rating"},
	"season_records": {"eyebrow": "CAREER & MATCHDAYS", "tab": "matchdays",
		"category": "", "sub": "", "sec": "records", "value": "record"},
	"career_top_scorers": {"eyebrow": "CAREER & MATCHDAYS", "tab": "players",
		"category": "career", "sub": "goals", "value": "career"},
	"top_rated": {"eyebrow": "SQUAD & TALENT", "tab": "players",
		"category": "squad_talent", "sub": "rated", "value": "ovr"},
	"richest_clubs": {"eyebrow": "FINANCES & TRANSFERS", "tab": "clubs",
		"category": "finances", "sub": "finance", "metric": "club.cash", "value": "money"},
	"highest_wage_bills": {"eyebrow": "FINANCES & TRANSFERS", "tab": "clubs",
		"category": "finances", "sub": "finance", "metric": "club.wage_bill", "value": "money"},
}


static func model(scope: String, scope_id: String) -> Dictionary:
	var index := StatCohortIndex.shared()
	var available := index.available()
	var raw: Dictionary = StatHubOverview.overview(scope, scope_id) if available \
		else {"mode": "preseason", "played_matches": 0, "cards": []}
	var played := int(raw.get("played_matches", 0))
	var out := {"available": available, "mode": str(raw.get("mode", "preseason")),
		"played_matches": played,
		"banner": BANNER if available and played <= 0 else "",
		"status": "PRE-SEASON" if played <= 0 else "%d PLAYED" % played,
		"cards": []}
	for entry in raw.get("cards", []):
		var card := _card(entry as Dictionary)
		if not card.is_empty():
			out["cards"].append(card)
	return out


static func destination(card_id: String) -> Dictionary:
	var meta: Dictionary = META.get(card_id, {})
	if meta.is_empty():
		return {}
	var out := {"tab": str(meta.get("tab", "")),
		"category": str(meta.get("category", "")), "sub": str(meta.get("sub", ""))}
	if meta.has("sec"):
		out["sec"] = str(meta.get("sec", ""))
	return out


static func layout(items: Array, vp: Vector2, top: float, overview: Dictionary,
		touch: bool, names: InterestNames) -> float:
	if not bool(overview.get("available", true)):
		items.append({"id": "", "kind": "note", "label": UNAVAILABLE,
			"rect": Rect2(24.0, top, vp.x - 48.0, _line_h())})
		return top + _line_h() + BANNER_GAP
	var y := _banner(items, vp, top, str(overview.get("banner", "")))
	var grid := ResponsiveGrid.layout(vp, GRID_MIN_W, GRID_MAX_COLS, GRID_GUTTER)
	var cols := int(grid["cols"])
	var col_w := float(grid["cell_w"])
	var x0 := float(grid["x0"])
	var cards: Array = overview.get("cards", [])
	var index := 0
	while index < cards.size():
		var band: Array = cards.slice(index, mini(index + cols, cards.size()))
		var tall := 0.0
		for raw in band:
			tall = maxf(tall, _card_height(raw as Dictionary, touch))
		for slot in range(band.size()):
			var card: Dictionary = band[slot]
			var box := Rect2(x0 + float(slot) * (col_w + GRID_GUTTER), y, col_w, tall)
			_place_card(items, card, box, touch, names)
		y += tall + CARD_GAP
		index += cols
	return y + (BANNER_GAP if y > top else 0.0)


static func _banner(items: Array, vp: Vector2, top: float, text: String) -> float:
	if text == "":
		return top
	var w := vp.x - 48.0
	var font: Font = UiTypography.font(EYEBROW_SIZE)
	var lines := WikiWrap.lines(font, text, EYEBROW_SIZE, w)
	var h := _line_h() * float(lines) + 8.0
	items.append({"id": "", "kind": "note", "label": text, "wrap": true,
		"rect": Rect2(24.0, top, w, h)})
	return top + h + BANNER_GAP


static func _line_h() -> float:
	return ChromeRhythm.box_h(UiTypography.font(EYEBROW_SIZE), EYEBROW_SIZE)


static func _card(entry: Dictionary) -> Dictionary:
	var id := str(entry.get("id", ""))
	var meta: Dictionary = META.get(id, {})
	if meta.is_empty():
		return {}
	var card := {"id": id, "eyebrow": str(meta.get("eyebrow", "")),
		"title": str(entry.get("title", "")), "kind": str(entry.get("kind", "")),
		"rows": [], "total": int(entry.get("total", 0)), "empty": false,
		"view_all": "statscard:view_all:" + id}
	for raw in entry.get("rows", []):
		var row := _row(str(entry.get("kind", "")), raw as Dictionary, meta)
		if not row.is_empty():
			card["rows"].append(row)
	if (card["rows"] as Array).is_empty():
		card["empty"] = true
	return card


static func _row(kind: String, raw: Dictionary, meta: Dictionary) -> Dictionary:
	match kind:
		"club":
			return _club_row(raw, meta)
		"best_xi":
			return _best_xi_row(raw)
		"record":
			return _record_row(raw)
	return _player_row(raw, meta)


static func _player_row(raw: Dictionary, meta: Dictionary) -> Dictionary:
	var pid := str(raw.get("id", ""))
	if pid == "":
		return {}
	var value_key := str(meta.get("value", ""))
	var club_name := str(raw.get("club_name", ""))
	var value := ""
	var secondary := ""
	var sub := club_name
	match value_key:
		"goals":
			value = StatMetricCatalog.format("player.season_goals", float(raw.get("goals", 0)))
			secondary = _assists(raw)
		"career":
			value = StatMetricCatalog.format("player.career_goals", float(raw.get("value", 0)))
			secondary = _assists(raw)
		"money":
			value = StatMetricCatalog.format("player.market_value",
				float(raw.get("market_value", 0.0)))
		_:
			value = "%d" % int(raw.get("ovr", 0))
	if value_key == "ovr":
		sub = _talent_line(raw)
	return {"kind": "player", "id": pid, "door": EntityLabel.player_door(pid),
		"tag": str(int(raw.get("rank", 0))), "name": str(raw.get("name", "")),
		"sub": sub, "value": value, "secondary": secondary,
		"club_id": str(raw.get("club_id", "")), "lines": 2, "starred": false}


static func _assists(raw: Dictionary) -> String:
	var assists := int(raw.get("assists", 0))
	return "%dA" % assists if assists > 0 else ""


static func _talent_line(raw: Dictionary) -> String:
	return "%s · %d · %s" % [str(raw.get("position_group", "")), int(raw.get("age", 0)),
		str(raw.get("club_name", ""))]


static func _club_row(raw: Dictionary, meta: Dictionary) -> Dictionary:
	var cid := str(raw.get("id", ""))
	if cid == "":
		return {}
	var value_key := str(meta.get("value", ""))
	var value := ""
	if value_key == "form":
		value = "%dPT" % int(raw.get("form_points", 0))
	else:
		var metric := str(meta.get("metric", ""))
		var field := metric.get_slice(".", 1)
		value = StatMetricCatalog.format(metric, float(raw.get(field, 0.0)))
	return {"kind": "club", "id": cid, "door": EntityLabel.club_door(cid),
		"tag": str(int(raw.get("rank", 0))), "name": str(raw.get("name", "")),
		"sub": "", "value": value, "secondary": "",
		"club_id": cid, "lines": 1, "starred": false}


static func _best_xi_row(raw: Dictionary) -> Dictionary:
	var pid := str(raw.get("id", ""))
	if pid == "":
		return {}
	return {"kind": "best_xi", "id": pid, "door": EntityLabel.player_door(pid),
		"tag": str(raw.get("slot_family", "")), "name": str(raw.get("name", "")),
		"sub": str(raw.get("club_name", "")), "value": "%.2f" % float(raw.get("score", 0.0)),
		"secondary": "", "club_id": str(raw.get("club_id", "")), "lines": 2,
		"starred": false}


static func _record_row(raw: Dictionary) -> Dictionary:
	var kind := str(raw.get("kind", ""))
	var inner: Dictionary = raw.get("row", {})
	var id := str(inner.get("id", ""))
	var door := ""
	var club_id := str(inner.get("club_id", ""))
	match kind:
		"biggest_win", "highest_scoring":
			var kickoff := str(inner.get("kickoff", ""))
			var date := kickoff.get_slice("T", 0).get_slice(" ", 0)
			door = "statsday:" + date if date != "" else ""
			id = str(inner.get("fixture_id", ""))
		"clean_sheet_leader":
			door = EntityLabel.player_door(id)
		_:
			door = EntityLabel.club_door(id)
			club_id = id
	return {"kind": "record", "id": id, "door": door,
		"tag": str(RECORD_TAGS.get(kind, "REC")), "name": str(raw.get("headline", "")),
		"sub": "", "value": _record_value(kind, inner), "secondary": "",
		"club_id": club_id, "lines": 1, "starred": false}


static func _record_value(kind: String, inner: Dictionary) -> String:
	match kind:
		"biggest_win":
			return "%d" % int(inner.get("margin", 0))
		"highest_scoring":
			return "%dG" % int(inner.get("total_goals", 0))
		"longest_win_streak":
			return "%dW" % int(inner.get("streak", 0))
		"longest_unbeaten_streak":
			return "%dG" % int(inner.get("streak", 0))
		"clean_sheet_leader":
			return "%dCS" % int(inner.get("clean_sheets", 0))
	return ""


static func _row_height(row: Dictionary, touch: bool) -> float:
	var font: Font = UiTypography.font(NAME_SIZE)
	var base := ChromeRhythm.pitch(30.0, font, NAME_SIZE, 6.0)
	if int(row.get("lines", 1)) > 1:
		base = ChromeRhythm.stack_pitch(46.0, 4.0, font, NAME_SIZE, SUB_SIZE, 2.0)
	return maxf(base, UiChrome.tap_h(0.0, touch)) if touch else base


static func _card_height(card: Dictionary, touch: bool) -> float:
	var h := _header_h()
	var rows: Array = card.get("rows", [])
	if rows.is_empty():
		return h + _line_h() + CARD_PAD
	for raw in rows:
		h += _row_height(raw as Dictionary, touch) + ROW_GAP
	h += DOOR_GAP + UiChrome.tap_h(DOOR_H, touch) - ROW_GAP
	return h + CARD_PAD


static func _header_h() -> float:
	var eyebrow := ChromeRhythm.box_h(UiTypography.font(EYEBROW_SIZE), EYEBROW_SIZE)
	var title := ChromeRhythm.box_h(UiTypography.font(TITLE_SIZE), TITLE_SIZE)
	return CARD_PAD + eyebrow + 2.0 + title + 8.0 + 1.0 + 8.0


static func _place_card(items: Array, card: Dictionary, box: Rect2, touch: bool,
		names: InterestNames) -> void:
	items.append({"id": "", "kind": "card", "card": card, "rect": box})
	var x := box.position.x + CARD_PAD
	var w := box.size.x - CARD_PAD * 2.0
	var y := box.position.y + _header_h()
	var rows: Array = card.get("rows", [])
	if rows.is_empty():
		items.append({"id": "", "kind": "note", "label": EMPTY_NOTE,
			"rect": Rect2(x, y, w, _line_h())})
		return
	for raw in rows:
		var row: Dictionary = raw
		var row_h := _row_height(row, touch)
		var rect := Rect2(x, y, w, row_h)
		var door := str(row.get("door", ""))
		items.append({"id": door, "kind": "cardrow", "card": str(card.get("id", "")),
			"row": row, "rect": rect})
		_add_zone(names, rect, row)
		y += row_h + ROW_GAP
	var door_h: float = UiChrome.tap_h(DOOR_H, touch)
	var door_w: float = clampf(UiChrome.text_width(UiTypography.font(&"meta"),
		"VIEW ALL " + ChromeRhythm.PLAY, &"meta") + 24.0, DOOR_MIN_W,
		minf(DOOR_MAX_W, w))
	items.append({"id": str(card.get("view_all", "")), "kind": "door",
		"label": "VIEW ALL " + ChromeRhythm.PLAY, "primary": false,
		"rect": Rect2(x + w - door_w, box.position.y + box.size.y - CARD_PAD - door_h,
			door_w, door_h)})


static func _add_zone(names: InterestNames, rect: Rect2, row: Dictionary) -> void:
	if names == null:
		return
	match str(row.get("kind", "")):
		"player", "best_xi":
			names.add_player(rect, str(row.get("id", "")))
		"club":
			names.add(rect, str(row.get("id", "")))
		_:
			if str(row.get("door", "")).begins_with("player:"):
				names.add_player(rect, str(row.get("id", "")))
			elif str(row.get("door", "")).begins_with("club:"):
				names.add(rect, str(row.get("id", "")))
