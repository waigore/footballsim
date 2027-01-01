class_name LeagueNewsHubSheet
extends LeagueBoardSheet


const CHIP_H := 30.0
const CHIP_GAP := 8.0
const CHIP_ROW_GAP := 6.0
const CHIP_TOP := 8.0
const CAPTION_H := 18.0
const SECTION_GAP := 10.0
const NOTE_H := 44.0
const TRAILING := 24.0
const CARD_MIN_W := 460.0
const CARD_COLS := 3
const CARD_GUTTER := 12.0
const CARD_CAP := 8
const LATEST_CAP := 12
const TAIL_LIMIT := 20
const PICKER_ROW_H := 34.0
const PICKER_FIELD_H := 38.0

var news_board := NewsBoard.new()
var screen: Object = null


func body_board() -> Control:
	return news_board


func settle(items: Array, vp: Vector2) -> void:
	news_board.screen = screen
	news_board.settle(items, vp)


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		touch: bool) -> void:
	news_board.touch = touch
	items.append({"id": "continue", "kind": "button", "label": "CONTINUE", "primary": true,
		"pinned": true, "rect": LeagueExtra.primary_rect(vp, 140.0, touch)})
	var y := start
	var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
	for chips in _chip_rows(view):
		y = _chip_row(items, chips, vp, y, chip_h) + CHIP_TOP
	y += SECTION_GAP - CHIP_TOP
	if str(view.get("pick", "")) != "":
		_picker(items, vp, view, y, row_h, touch)
		return
	if bool(view.get("empty", false)):
		_empty(items, vp, view, y, row_h)
		return
	_stories(items, vp, view, y, row_h, touch)


func _empty(items: Array, vp: Vector2, view: Dictionary, y: float, row_h: float) -> void:
	var width := maxf(vp.x - SheetLane.MARGIN * 2.0, 1.0)
	items.append({"id": "", "kind": "note", "label": str(view.get("empty_note", "")),
		"rect": Rect2(SheetLane.MARGIN, y, width, NOTE_H)})
	var id := str(view.get("empty_button", ""))
	if id == "":
		return
	var label := "TEAMS OF INTEREST" if id == "nav:interest" else "CLEAR FILTERS"
	items.append({"id": id, "kind": "button", "label": label,
		"rect": Rect2(SheetLane.MARGIN, y + NOTE_H + 8.0, minf(240.0, width), row_h)})


func _chip_rows(view: Dictionary) -> Array:
	var lens := str(view.get("lens", "world"))
	var category := str(view.get("category", ""))
	var pick := str(view.get("pick", ""))
	var lens_row: Array = [
		{"id": "news:lens:world", "label": "WORLD", "selected": lens != "following"},
		{"id": "news:lens:following", "label": "FOLLOWING", "selected": lens == "following"}]
	var category_row: Array = []
	for pair in LeagueNewsHubView.CATEGORY_CHIPS:
		var key := str(pair[0])
		category_row.append({"id": "news:cat:" + (key if key != "" else "all"),
			"label": str(pair[1]), "selected": category == key})
	var competition_label := str(view.get("competition_label", ""))
	var club_label := str(view.get("club_label", ""))
	var player_id := str(view.get("player_id", ""))
	var entity_row: Array = [
		{"id": "news:pick:competition",
			"label": "COMPETITION: %s" % (competition_label if competition_label != ""
				else "ALL"),
			"selected": pick == "competition"},
		{"id": "news:pick:club",
			"label": "CLUB: %s" % (club_label if club_label != "" else "ALL"),
			"selected": pick == "club"}]
	if player_id != "":
		entity_row.append({"id": "news:clear:player",
			"label": "PLAYER: %s" % str(view.get("player_label", ""))})
	if LeagueNewsFilters.has_entity((view.get("filter", {}) as Dictionary)):
		entity_row.append({"id": "news:clear", "label": "CLEAR FILTERS"})
	return [lens_row, category_row, entity_row]


func _chip_row(items: Array, chips: Array, vp: Vector2, y: float, chip_h: float) -> float:
	var left := SheetLane.MARGIN
	var right: float = vp.x - SheetLane.MARGIN
	var x := left
	var bold := UiTheme.bold()
	for raw in chips:
		var chip: Dictionary = raw
		var label := str(chip.get("label", ""))
		var w: float = ChromeRhythm.plate_w(label, bold, EuropeChromeParts.CHIP_SIZE, 56.0)
		w = minf(w, right - left)
		if x > left and x + w > right:
			x = left
			y += chip_h + CHIP_ROW_GAP
		items.append({"id": str(chip.get("id", "")), "kind": "chip", "label": label,
			"selected": bool(chip.get("selected", false)),
			"rect": Rect2(x, y, w, chip_h)})
		x += w + CHIP_GAP
	return y + chip_h


func _picker(items: Array, vp: Vector2, view: Dictionary, y: float, row_h: float,
		touch: bool) -> void:
	var pick := str(view.get("pick", ""))
	var competition := pick == "competition"
	var lane := SheetLane.new(vp, y, row_h, 4.0)
	lane.caption(items, "SELECT COMPETITION" if competition else "SELECT CLUB")
	lane.row(items, {"id": "news:pick:all", "kind": "news_row",
		"row": {"headline": "ALL COMPETITIONS" if competition else "ALL CLUBS", "date_label": ""}},
		row_h, 4.0)
	var field_h: float = UiChrome.tap_h(PICKER_FIELD_H, touch)
	var hint := "SEARCH COMPETITIONS" if competition else "SEARCH CLUBS"
	lane.row(items, {"id": "news:pick:query", "kind": "field",
		"value": str(view.get("query", "")), "hint": hint, "placeholder": hint}, field_h, 6.0)
	var options: Array = view.get("picker_options", [])
	if options.is_empty():
		lane.note(items, "NO MATCHES.", 24.0, 4.0)
	for raw in options:
		var option: Dictionary = raw
		lane.row(items, {"id": "news:pick:item:" + str(option.get("id", "")),
			"kind": "news_row",
			"row": {"headline": str(option.get("label", "")), "date_label": ""}}, row_h, 4.0)
	lane.row(items, {"id": "news:pick:close", "kind": "button", "label": "CLOSE"},
		row_h, 8.0)
	lane.skip(TRAILING)


func _stories(items: Array, vp: Vector2, view: Dictionary, y: float, row_h: float,
		touch: bool) -> void:
	var lane := SheetLane.new(vp, y, row_h, LeagueExtra.GAP)
	var hero: Dictionary = view.get("hero", {})
	if not hero.is_empty():
		var copy: Dictionary = hero.get("copy", {})
		var box := lane.rect(NewsHeroCard.measure(lane.width(), "hero", copy, touch))
		items.append(_card_item(hero, "news_hero", "hero", box))
		lane.skip(box.size.y + SECTION_GAP)
	var top: Array = view.get("top", [])
	if not top.is_empty():
		lane.caption(items, "TOP STORIES")
		_grid(items, lane, top, touch)
		lane.skip(SECTION_GAP)
	var latest: Array = view.get("latest", [])
	if not latest.is_empty():
		lane.caption(items, "LATEST")
		var shown := 0
		for raw in latest:
			if shown >= TAIL_LIMIT:
				break
			lane.row(items, _row_for(raw as Dictionary), row_h, 4.0)
			shown += 1
	lane.skip(TRAILING)


func _grid(items: Array, lane: SheetLane, entries: Array, touch: bool) -> void:
	var grid: Dictionary = ResponsiveGrid.layout(lane.vp, CARD_MIN_W, CARD_COLS, CARD_GUTTER)
	var cols := maxi(int(grid.get("cols", 1)), 1)
	var cell_w := float(grid.get("cell_w", lane.width()))
	var xs: Array = grid.get("xs", [SheetLane.MARGIN])
	var capped: Array = entries.slice(0, CARD_CAP)
	var index := 0
	while index < capped.size():
		var row_entries: Array = capped.slice(index, mini(index + cols, capped.size()))
		var heights: Array = []
		var tallest := 0.0
		for raw in row_entries:
			var copy: Dictionary = (raw as Dictionary).get("copy", {})
			var h: float = NewsHeroCard.measure(cell_w, "card", copy, touch)
			heights.append(h)
			tallest = maxf(tallest, h)
		for col in range(row_entries.size()):
			var x := float(xs[col]) if col < xs.size() else lane.vp.x * 0.5
			var box := Rect2(x, lane.y, cell_w, float(heights[col]))
			items.append(_card_item(row_entries[col] as Dictionary, "news_card", "card", box))
		lane.skip(tallest + CARD_GUTTER)
		index += cols


func _card_item(entry: Dictionary, kind: String, variant: String, box: Rect2) -> Dictionary:
	var article: Dictionary = entry.get("article", {})
	return {"id": "news:open:%d" % int(article.get("id", 0)), "kind": kind,
		"variant": variant, "entry": entry, "rect": box}


func _row_for(entry: Dictionary) -> Dictionary:
	var article: Dictionary = entry.get("article", {})
	var copy: Dictionary = entry.get("copy", {})
	return {"id": "news:open:%d" % int(article.get("id", 0)), "kind": "news_row",
		"row": {"headline": str(copy.get("headline", "")),
			"date_label": FixtureCalendar.day_label(str(article.get("date", ""))),
			"new": bool(entry.get("unread", false))}}


func _chrome_title(_view: Dictionary) -> String:
	return "NEWS"


func _chrome_meta(view: Dictionary) -> String:
	return str(view.get("caption", ""))

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	var touch := bool(view.get("touch", false))
	LeagueExtra.header(c, vp, fonts, _chrome_title(view), _chrome_meta(view),
		LeagueExtra.primary_right(vp, 140.0, touch), true, touch)

# gd-tools: no cover end
