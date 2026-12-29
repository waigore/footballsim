class_name LeagueJobsSheet
extends LeagueBoardSheet


func _chrome_title(_view: Dictionary) -> String:
	return "JOBS"


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		touch: bool) -> void:
	var lane := SheetLane.new(vp, start, row_h, GAP)
	_vacancies(items, lane, view, touch)
	_pressure(items, lane, view, touch)
	_shortlists(items, lane, view, touch)
	_news(items, lane, view, "RUMOURS", "rumours",
		"NO RUMOURS · NO SEAT IS MOVING", true)
	_news(items, lane, view, "MOVES", "moves", "NO MOVES YET")
	_contracts(items, lane, view)
	_unemployed(items, lane, view)
	_news(items, lane, view, "OPEN FEED", "feed", "NO MANAGERIAL NEWS YET")


func _vacancies(items: Array, lane: SheetLane, view: Dictionary, touch: bool) -> void:
	lane.caption(items, "VACANCIES")
	var rows: Array = view.get("vacancies", [])
	if rows.is_empty():
		lane.note(items, "NO VACANCIES · EVERY SEAT IS FILLED")
		lane.skip(6.0)
		return
	var grid := ResponsiveGrid.layout(lane.vp)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var btn_h: float = UiChrome.tap_h(28.0, touch)
	var cell_h: float = maxf(lane.row_h, btn_h)
	var y := lane.y
	var row_top := y
	var col := 0
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		if col == 0:
			row_top = y
		var door := "job:" + str(row.get("episode", ""))
		var club := EntityLabel.club(str(row.get("club_id", "")), str(row.get("club_name", "")))
		var box := Rect2(float(xs[col]), y, cell_w, cell_h)
		items.append({"id": door, "kind": "market_row",
			"row": {"headline": "%s · VACANT %dD" % [
				str(club["name"]), int(row.get("days", 0))]},
			"flag": club["flag"], "club": club["id"],
			"right": str(row.get("caretaker", "")), "right_inset": 112.0, "rect": box})
		_club_overlay(items, club, box, 112.0)
		items.append({"id": "jpick:%s" % str(row.get("club_id", "")), "kind": "button",
			"label": "APPOINT…", "primary": false, "rect": _cell_button(box, btn_h)})
		col += 1
		if col >= cols or i == rows.size() - 1:
			y = row_top + cell_h + lane.gap
			col = 0
	lane.y = y
	lane.skip(6.0)


func _pressure(items: Array, lane: SheetLane, view: Dictionary, touch: bool) -> void:
	lane.caption(items, "UNDER PRESSURE")
	var rows: Array = view.get("pressure", [])
	if rows.is_empty():
		lane.note(items, "NO SEATS UNDER PRESSURE · EVERY BOARD IS CALM")
		lane.skip(6.0)
		return
	var shown := mini(rows.size(), 8)
	var grid := ResponsiveGrid.layout(lane.vp)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var y := lane.y
	var row_top := y
	var col := 0
	for i in range(shown):
		var row: Dictionary = rows[i]
		if col == 0:
			row_top = y
		var club := EntityLabel.club(str(row.get("club_id", "")),
			str(row.get("club_name", "")))
		var manager_id := str(row.get("manager_id", ""))
		var manager := str(row.get("manager_name", ""))
		var right := "%s · %s" % [WorldPulseCopy.position_label(
			int(row.get("position", 0)), int(row.get("target", 0))),
			str(row.get("band_label", ""))]
		var box := Rect2(float(xs[col]), y, cell_w, lane.row_h)
		items.append({
			"id": EntityLabel.manager_door(manager_id), "kind": "market_row",
			"row": {"headline": "%s · %s" % [str(club["name"]), manager]},
			"flag": club["flag"], "club": club["id"], "right": right,
			"right_tone": str(row.get("band_tone", "gold")), "rect": box})
		_name_doors(items, club, manager_id, manager, box)
		col += 1
		if col >= cols or i == shown - 1:
			y = row_top + lane.row_h + lane.gap
			col = 0
	lane.y = y
	lane.skip(6.0)


func _shortlists(items: Array, lane: SheetLane, view: Dictionary, touch: bool) -> void:
	lane.caption(items, "SHORTLISTS")
	var rows: Array = view.get("shortlists", [])
	if rows.is_empty():
		lane.note(items, "NO SHORTLISTS · NO SEAT IS SEARCHING")
		lane.skip(6.0)
		return
	var grid := ResponsiveGrid.layout(lane.vp)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var btn_h: float = UiChrome.tap_h(28.0, touch)
	var cell_h: float = maxf(lane.row_h, btn_h)
	var y := lane.y
	var row_top := y
	var col := 0
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		if col == 0:
			row_top = y
		var door := "job:" + str(row.get("episode", ""))
		var club := EntityLabel.club(str(row.get("club_id", "")), str(row.get("club_name", "")))
		var manager := str(row.get("manager_name", ""))
		var box := Rect2(float(xs[col]), y, cell_w, cell_h)
		items.append({"id": door, "kind": "market_row",
			"row": {"headline": "%s · %s · FIT %d%%" % [str(club["name"]), manager,
				int(round(float(row.get("fit", 0.0)) * 100.0))]},
			"flag": club["flag"], "club": club["id"], "manager": manager,
			"right": "", "right_inset": 112.0, "rect": box})
		_name_doors(items, club, str(row.get("manager_id", "")), manager, box, 112.0)
		items.append({"id": "jappoint:%s:%s" % [str(row.get("club_id", "")),
			str(row.get("manager_id", ""))], "kind": "button", "label": "APPOINT",
			"primary": false, "rect": _cell_button(box, btn_h)})
		col += 1
		if col >= cols or i == rows.size() - 1:
			y = row_top + cell_h + lane.gap
			col = 0
	lane.y = y
	lane.skip(6.0)


func _news(items: Array, lane: SheetLane, view: Dictionary, caption: String, key: String,
		empty: String, appoint := false) -> void:
	var touch := bool(view.get("touch", false))
	lane.caption(items, caption)
	var rows: Array = view.get(key, [])
	if rows.is_empty():
		lane.note(items, empty)
		lane.skip(6.0)
		return
	var grid := ResponsiveGrid.layout(lane.vp)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var btn_h: float = UiChrome.tap_h(28.0, touch)
	var cell_h: float = maxf(lane.row_h, btn_h)
	var y := lane.y
	var row_top := y
	var col := 0
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		if col == 0:
			row_top = y
		var door := _rumour_appoint(row) if appoint else ""
		var box := Rect2(float(xs[col]), y, cell_w, cell_h)
		items.append({"id": "jobnews:" + str(row.get("id", "")),
			"kind": "market_row", "row": {"headline": str(row.get("headline", ""))},
			"right": str(row.get("kind", "")).to_upper(),
			"right_inset": 120.0 if door != "" else 0.0, "rect": box})
		if door != "":
			items.append({"id": door, "kind": "button", "label": "APPOINT",
				"primary": false, "rect": _cell_button(box, btn_h)})
		col += 1
		if col >= cols or i == rows.size() - 1:
			y = row_top + cell_h + lane.gap
			col = 0
	lane.y = y
	lane.skip(6.0)


func _contracts(items: Array, lane: SheetLane, view: Dictionary) -> void:
	lane.caption(items, "CONTRACTS")
	var rows: Array = view.get("contracts", [])
	if rows.is_empty():
		lane.note(items, "NO CONTRACTS ON FILE")
		lane.skip(6.0)
		return
	var grid := ResponsiveGrid.layout(lane.vp)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var y := lane.y
	var row_top := y
	var col := 0
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		if col == 0:
			row_top = y
		var club := EntityLabel.club(str(row.get("club_id", "")), str(row.get("club_name", "")))
		var manager := str(row.get("manager_name", ""))
		var box := Rect2(float(xs[col]), y, cell_w, lane.row_h)
		items.append({"id": "jobman:" + str(row.get("manager_id", "")),
			"kind": "market_row",
			"row": {"headline": "%s · %s" % [str(club["name"]), manager]},
			"flag": club["flag"], "club": club["id"],
			"right": "EXPIRES %s" % str(row.get("expires_on", "")), "rect": box})
		_name_doors(items, club, str(row.get("manager_id", "")), manager, box)
		col += 1
		if col >= cols or i == rows.size() - 1:
			y = row_top + lane.row_h + lane.gap
			col = 0
	lane.y = y
	lane.skip(6.0)


func _unemployed(items: Array, lane: SheetLane, view: Dictionary) -> void:
	lane.caption(items, "UNEMPLOYED")
	var rows: Array = view.get("unemployed", [])
	if rows.is_empty():
		lane.note(items, "NO MANAGER IS OUT OF WORK")
		lane.skip(6.0)
		return
	var grid := ResponsiveGrid.layout(lane.vp)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var y := lane.y
	var row_top := y
	var col := 0
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		if col == 0:
			row_top = y
		var box := Rect2(float(xs[col]), y, cell_w, lane.row_h)
		items.append({"id": "jobman:" + str(row.get("manager_id", "")), "kind": "market_row",
			"row": {"headline": str(row.get("name", ""))},
			"right": str(row.get("line", "")), "rect": box})
		col += 1
		if col >= cols or i == rows.size() - 1:
			y = row_top + lane.row_h + lane.gap
			col = 0
	lane.y = y
	lane.skip(6.0)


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


static func _cell_button(box: Rect2, btn_h: float) -> Rect2:
	return Rect2(box.end.x - 104.0, box.position.y + maxf((box.size.y - btn_h) * 0.5, 0.0),
		104.0, btn_h)


static func _club_overlay(items: Array, club: Dictionary, rect: Rect2,
		reserve: float = ChromeRhythm.INSET_X) -> void:
	if str(club.get("id", "")) == "":
		return
	var lead: float = 8.0 + (EntityLabel.icon_size(rect.size.y).x + 6.0
		if club.get("flag") != null else 0.0)
	var start: float = rect.position.x + lead
	var room: float = rect.end.x - reserve - start
	if room <= 0.0:
		return
	var width: float = InterestNames.width(UiTheme.bold(), str(club.get("name", "")), 11) + 6.0
	items.append({"id": str(club["id"]), "kind": "",
		"rect": Rect2(start, rect.position.y, minf(maxf(width, 14.0), room), rect.size.y)})


static func _name_doors(items: Array, club: Dictionary, manager_id: String, manager: String,
		rect: Rect2, reserve: float = ChromeRhythm.INSET_X) -> void:
	_club_overlay(items, club, rect, reserve)
	var lead: float = 8.0 + (EntityLabel.icon_size(rect.size.y).x + 6.0
		if club.get("flag") != null else 0.0)
	var club_w: float = InterestNames.width(UiTheme.bold(), str(club.get("name", "")), 11)
	var sep: float = InterestNames.width(UiTheme.bold(), " · ", 11)
	var start: float = rect.position.x + lead + club_w + sep
	var room: float = rect.end.x - reserve - start
	if room <= 0.0:
		return
	var manager_w: float = InterestNames.width(UiTheme.bold(), manager, 11) + 6.0
	items.append({"id": "manager:" + manager_id, "kind": "",
		"rect": Rect2(start, rect.position.y, minf(maxf(manager_w, 14.0), room),
			rect.size.y)})
