class_name LeagueJobsSheet
extends LeagueBoardSheet


func _chrome_title(_view: Dictionary) -> String:
	return "JOBS"


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		touch: bool) -> void:
	var y := start
	y = _vacancies(items, view, vp, y, row_h, touch)
	y = _shortlists(items, view, vp, y, row_h, touch)
	y = _news(items, view, vp, y, row_h, "RUMOURS", "rumours",
		"NO RUMOURS · NO SEAT IS MOVING", true)
	y = _news(items, view, vp, y, row_h, "MOVES", "moves", "NO MOVES YET")
	y = _contracts(items, view, vp, y, row_h)
	y = _unemployed(items, view, vp, y, row_h)
	_news(items, view, vp, y, row_h, "OPEN FEED", "feed", "NO MANAGERIAL NEWS YET")


func _vacancies(items: Array, view: Dictionary, vp: Vector2, y_in: float,
		row_h: float, touch: bool) -> float:
	var y := y_in
	items.append({"id": "", "kind": "caption", "label": "VACANCIES",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var rows: Array = view.get("vacancies", [])
	if rows.is_empty():
		items.append({"id": "", "kind": "note",
			"label": "NO VACANCIES · EVERY SEAT IS FILLED",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		y += 26.0
	for item in rows:
		var row: Dictionary = item
		var door := "job:" + str(row.get("episode", ""))
		var club := EntityLabel.club(str(row.get("club_id", "")), str(row.get("club_name", "")))
		var rect := Rect2(24.0, y, vp.x - 48.0, row_h)
		items.append({"id": door, "kind": "market_row",
			"row": {"headline": "%s · VACANT %dD" % [
				str(club["name"]), int(row.get("days", 0))]},
			"flag": club["flag"], "club": club["id"],
			"right": str(row.get("caretaker", "")), "right_inset": 112.0,
			"rect": rect})
		_club_overlay(items, club, rect)
		items.append({"id": "jpick:%s" % str(row.get("club_id", "")), "kind": "button",
			"label": "APPOINT…", "primary": false,
			"rect": Rect2(vp.x - 24.0 - 104.0, y + 3.0, 104.0,
				UiChrome.tap_h(28.0, touch))})
		y += row_h + GAP
	return y + 6.0


func _shortlists(items: Array, view: Dictionary, vp: Vector2, y_in: float,
		row_h: float, touch: bool) -> float:
	var y := y_in
	items.append({"id": "", "kind": "caption", "label": "SHORTLISTS",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var rows: Array = view.get("shortlists", [])
	if rows.is_empty():
		items.append({"id": "", "kind": "note",
			"label": "NO SHORTLISTS · NO SEAT IS SEARCHING",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		y += 26.0
	for item in rows:
		var row: Dictionary = item
		var door := "job:" + str(row.get("episode", ""))
		var club := EntityLabel.club(str(row.get("club_id", "")), str(row.get("club_name", "")))
		var manager := str(row.get("manager_name", ""))
		var rect := Rect2(24.0, y, vp.x - 48.0, row_h)
		items.append({"id": door, "kind": "market_row",
			"row": {"headline": "%s · %s · FIT %d%%" % [str(club["name"]), manager,
				int(round(float(row.get("fit", 0.0)) * 100.0))]},
			"flag": club["flag"], "club": club["id"], "manager": manager,
			"right": "", "rect": rect})
		_name_doors(items, club, str(row.get("manager_id", "")), manager, rect)
		items.append({"id": "jappoint:%s:%s" % [str(row.get("club_id", "")),
			str(row.get("manager_id", ""))], "kind": "button", "label": "APPOINT",
			"primary": false, "rect": Rect2(vp.x - 24.0 - 104.0, y + 3.0, 104.0,
				UiChrome.tap_h(28.0, touch))})
		y += row_h + GAP
	return y + 6.0


func _news(items: Array, view: Dictionary, vp: Vector2, y_in: float, row_h: float,
		caption: String, key: String, empty: String, appoint := false) -> float:
	var touch := bool(view.get("touch", false))
	var y := y_in
	items.append({"id": "", "kind": "caption", "label": caption,
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var rows: Array = view.get(key, [])
	if rows.is_empty():
		items.append({"id": "", "kind": "note", "label": empty,
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		y += 26.0
	for item in rows:
		var row: Dictionary = item
		var door := _rumour_appoint(row) if appoint else ""
		items.append({"id": "jobnews:" + str(row.get("id", "")), "kind": "market_row",
			"row": {"headline": str(row.get("headline", ""))},
			"right": str(row.get("kind", "")).to_upper(),
			"right_inset": 120.0 if door != "" else 0.0,
			"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		if door != "":
			items.append({"id": door, "kind": "button", "label": "APPOINT",
				"primary": false, "rect": Rect2(vp.x - 24.0 - 104.0, y + 3.0, 104.0,
					UiChrome.tap_h(28.0, touch))})
		y += row_h + GAP
	return y + 6.0


static func _rumour_appoint(row: Dictionary) -> String:
	if not bool(row.get("vacant", false)):
		return ""
	if [JobNews.SACK, JobNews.RESIGN, JobNews.MUTUAL, JobNews.REVIEW,
			JobNews.EXPIRE].has(str(row.get("kind", ""))):
		var club_id := str(row.get("club_id", ""))
		var manager_id := str(row.get("manager_id", ""))
		if club_id != "" and manager_id != "":
			return "jappoint:%s:%s" % [club_id, manager_id]
	return ""


func _contracts(items: Array, view: Dictionary, vp: Vector2, y_in: float,
		row_h: float) -> float:
	var y := y_in
	items.append({"id": "", "kind": "caption", "label": "CONTRACTS",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var rows: Array = view.get("contracts", [])
	if rows.is_empty():
		items.append({"id": "", "kind": "note", "label": "NO CONTRACTS ON FILE",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		y += 26.0
	for item in rows:
		var row: Dictionary = item
		var club := EntityLabel.club(str(row.get("club_id", "")), str(row.get("club_name", "")))
		var manager := str(row.get("manager_name", ""))
		var rect := Rect2(24.0, y, vp.x - 48.0, row_h)
		items.append({"id": "jobman:" + str(row.get("manager_id", "")), "kind": "market_row",
			"row": {"headline": "%s · %s" % [str(club["name"]), manager]},
			"flag": club["flag"], "club": club["id"],
			"right": "EXPIRES %s" % str(row.get("expires_on", "")), "rect": rect})
		_name_doors(items, club, str(row.get("manager_id", "")), manager, rect)
		y += row_h + GAP
	return y + 6.0


static func _club_overlay(items: Array, club: Dictionary, rect: Rect2) -> void:
	if str(club.get("id", "")) == "":
		return
	var lead: float = 8.0 + (EntityLabel.icon_size(rect.size.y).x + 6.0
		if club.get("flag") != null else 0.0)
	var width: float = InterestNames.width(UiTheme.bold(), str(club.get("name", "")), 11) + 6.0
	items.append({"id": str(club["id"]), "kind": "",
		"rect": Rect2(rect.position.x + lead, rect.position.y,
			minf(maxf(width, 14.0), rect.size.x * 0.6), rect.size.y)})


static func _name_doors(items: Array, club: Dictionary, manager_id: String, manager: String,
		rect: Rect2) -> void:
	_club_overlay(items, club, rect)
	var lead: float = 8.0 + (EntityLabel.icon_size(rect.size.y).x + 6.0
		if club.get("flag") != null else 0.0)
	var club_w: float = InterestNames.width(UiTheme.bold(), str(club.get("name", "")), 11)
	var sep: float = InterestNames.width(UiTheme.bold(), " · ", 11)
	var manager_w: float = InterestNames.width(UiTheme.bold(), manager, 11) + 6.0
	items.append({"id": "manager:" + manager_id, "kind": "",
		"rect": Rect2(rect.position.x + lead + club_w + sep, rect.position.y,
			minf(maxf(manager_w, 14.0), rect.size.x * 0.5), rect.size.y)})


func _unemployed(items: Array, view: Dictionary, vp: Vector2, y_in: float,
		row_h: float) -> float:
	var y := y_in
	items.append({"id": "", "kind": "caption", "label": "UNEMPLOYED",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var rows: Array = view.get("unemployed", [])
	if rows.is_empty():
		items.append({"id": "", "kind": "note", "label": "NO MANAGER IS OUT OF WORK",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		y += 26.0
	for item in rows:
		var row: Dictionary = item
		items.append({"id": "jobman:" + str(row.get("manager_id", "")), "kind": "market_row",
			"row": {"headline": str(row.get("name", ""))},
			"right": str(row.get("line", "")),
			"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		y += row_h + GAP
	return y + 6.0
