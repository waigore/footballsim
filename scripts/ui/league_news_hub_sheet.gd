class_name LeagueNewsHubSheet
extends LeagueBoardSheet


const PAD := 24.0
const CHIP_H := 30.0
const CHIP_GAP := 8.0
const CHIP_TOP := 8.0
const CAPTION_H := 18.0
const CAPTION_GAP := 4.0
const SECTION_GAP := 10.0
const NOTE_H := 44.0
const BUTTON_H := 34.0
const CARD_GAP := 8.0
const COL_MIN := 460.0
const COL_MAX := 3
const COL_GUTTER := 12.0
const CONTINUE_W := 140.0
const TRAILING := 24.0


func _init() -> void:
	board = NewsBoard.new()
	names = (board as NewsBoard).names


func _chrome_title(_view: Dictionary) -> String:
	return "NEWS"


func _chrome_meta(view: Dictionary) -> String:
	return str(view.get("caption", ""))


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, _row_h: float,
		touch: bool) -> void:
	items.append({"id": "continue", "kind": "button", "label": "CONTINUE", "primary": true,
		"pinned": true, "rect": LeagueExtra.primary_rect(vp, CONTINUE_W, touch)})
	var usable := vp.x - PAD * 2.0
	var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
	var y := _chips(items, usable, start + CHIP_TOP, _lens_specs(view), chip_h)
	y = _chips(items, usable, y, _category_specs(view), chip_h)
	y = _chips(items, usable, y, _entity_specs(view), chip_h)
	y += SECTION_GAP - CHIP_GAP
	if str(view.get("pick", "")) != "":
		_picker(items, vp, y, view, touch)
		return
	_stories(items, vp, y, usable, view, touch)


func _chips(items: Array, usable: float, top: float, specs: Array, chip_h: float) -> float:
	var x := PAD
	var y := top
	for spec in specs:
		var text := str((spec as Dictionary).get("label", ""))
		var w: float = UiChrome.text_width(UiTheme.bold(), text, ChipPill.SIZE) + 16.0
		if x > PAD and x + w > PAD + usable:
			x = PAD
			y += chip_h + CHIP_GAP
		items.append({"id": str((spec as Dictionary).get("id", "")), "kind": "chip",
			"label": text, "selected": bool((spec as Dictionary).get("selected", false)),
			"rect": Rect2(x, y, w, chip_h)})
		x += w + CHIP_GAP
	return y + chip_h + CHIP_GAP


func _lens_specs(view: Dictionary) -> Array:
	var lens := str(view.get("lens", "world"))
	return [
		{"id": "news:lens:world", "label": "WORLD", "selected": lens == "world"},
		{"id": "news:lens:following", "label": "FOLLOWING", "selected": lens == "following"},
	]


func _category_specs(view: Dictionary) -> Array:
	var category := str(view.get("category", ""))
	return [
		{"id": "news:cat:all", "label": "ALL", "selected": category == ""},
		{"id": "news:cat:transfers", "label": "TRANSFERS", "selected": category == "transfers"},
		{"id": "news:cat:competitions", "label": "COMPETITIONS",
			"selected": category == "competitions"},
		{"id": "news:cat:managers", "label": "MANAGERS", "selected": category == "managers"},
		{"id": "news:cat:players", "label": "PLAYERS", "selected": category == "players"},
	]


func _entity_specs(view: Dictionary) -> Array:
	var pick := str(view.get("pick", ""))
	var competition_id := str(view.get("competition_id", ""))
	var club_id := str(view.get("club_id", ""))
	var player_id := str(view.get("player_id", ""))
	var competition_label := str(view.get("competition_label", "")) if competition_id != "" else "ALL"
	var club_label := str(view.get("club_label", "")) if club_id != "" else "ALL"
	var out: Array = [
		{"id": "news:pick:competition", "label": "COMPETITION: %s ▾" % competition_label,
			"selected": pick == "competition"},
		{"id": "news:pick:club", "label": "CLUB: %s ▾" % club_label,
			"selected": pick == "club"},
	]
	if player_id != "":
		out.append({"id": "news:clear:player",
			"label": "PLAYER: %s ×" % str(view.get("player_label", "")), "selected": false})
	if competition_id != "" or club_id != "" or player_id != "":
		out.append({"id": "news:clear", "label": "CLEAR FILTERS", "selected": false})
	return out


func _caption(items: Array, label: String, usable: float, top: float) -> float:
	items.append({"id": "", "kind": "caption", "label": label,
		"rect": Rect2(PAD, top, usable, CAPTION_H)})
	return top + CAPTION_H + CAPTION_GAP


func _trailing(items: Array, usable: float, top: float) -> void:
	items.append({"id": "", "kind": "caption", "label": "",
		"rect": Rect2(PAD, top, usable, TRAILING)})


func _picker(items: Array, vp: Vector2, top: float, view: Dictionary, touch: bool) -> void:
	var pick := str(view.get("pick", ""))
	var usable := vp.x - PAD * 2.0
	var y := _caption(items, "SELECT COMPETITION" if pick == "competition" else "SELECT CLUB",
		usable, top)
	var field_h: float = UiChrome.tap_h(LeagueExtra.FIELD_H, touch)
	items.append({"id": "news:pick:query", "kind": "field",
		"value": str(view.get("query", "")),
		"hint": "SEARCH COMPETITIONS" if pick == "competition" else "SEARCH CLUBS",
		"rect": Rect2(PAD, y, usable, field_h)})
	y += field_h + SECTION_GAP
	var row_h: float = UiChrome.tap_h(ROW_H, touch)
	var all_label := "ALL COMPETITIONS" if pick == "competition" else "ALL CLUBS"
	items.append({"id": "news:pick:all", "kind": "news_row",
		"row": {"headline": all_label, "date_label": "", "viewed": 1},
		"rect": Rect2(PAD, y, usable, row_h)})
	y += row_h + 2.0
	for option in view.get("picker_options", []) as Array:
		var entry: Dictionary = option as Dictionary
		items.append({"id": "news:pick:item:%s" % str(entry.get("id", "")), "kind": "news_row",
			"row": {"headline": str(entry.get("label", "")), "date_label": "", "viewed": 1},
			"rect": Rect2(PAD, y, usable, row_h)})
		y += row_h + 2.0
	y += SECTION_GAP
	var button_h: float = UiChrome.tap_h(BUTTON_H, touch)
	items.append({"id": "news:pick:close", "kind": "button", "label": "CLOSE",
		"rect": Rect2(vp.x - PAD - CONTINUE_W, y, CONTINUE_W, button_h)})
	_trailing(items, usable, y + button_h)


func _stories(items: Array, vp: Vector2, top: float, usable: float, view: Dictionary,
		touch: bool) -> void:
	var y := top
	var hero: Dictionary = view.get("hero", {}) as Dictionary
	if not hero.is_empty():
		var hero_h: float = NewsHeroCard.measure(usable, "hero",
			hero.get("copy", {}) as Dictionary, touch)
		items.append({"id": "news:open:%d" % int(hero.get("id", 0)), "kind": "news_hero",
			"variant": "hero", "article": hero.get("article", {}),
			"facts": hero.get("facts", {}), "copy": hero.get("copy", {}),
			"unread": bool(hero.get("unread", false)), "touch": touch,
			"rect": Rect2(PAD, y, usable, hero_h)})
		y += hero_h + SECTION_GAP
	var top_cards: Array = view.get("top", []) as Array
	if not top_cards.is_empty():
		y = _caption(items, "TOP STORIES", usable, y)
		y = _cards(items, vp, y, top_cards, touch) + SECTION_GAP
	var latest: Array = view.get("latest", []) as Array
	if not latest.is_empty():
		y = _caption(items, "LATEST", usable, y)
		var row_h: float = UiChrome.tap_h(ROW_H, touch)
		for entry in latest:
			var row: Dictionary = entry as Dictionary
			items.append({"id": "news:open:%d" % int(row.get("id", 0)), "kind": "news_row",
				"row": row, "rect": Rect2(PAD, y, usable, row_h)})
			y += row_h + 2.0
		y += SECTION_GAP
	var empty: Dictionary = view.get("empty", {}) as Dictionary
	if not empty.is_empty():
		var note_h: float = UiChrome.tap_h(NOTE_H, touch)
		items.append({"id": "", "kind": "note", "label": str(empty.get("text", "")),
			"rect": Rect2(PAD, y, usable, note_h)})
		y += note_h + SECTION_GAP
		var button_id := str(empty.get("button_id", ""))
		if button_id != "":
			var button_h: float = UiChrome.tap_h(BUTTON_H, touch)
			items.append({"id": button_id, "kind": "button",
				"label": str(empty.get("button_label", "")),
				"rect": Rect2(PAD, y, 200.0, button_h)})
			y += button_h + SECTION_GAP
	_trailing(items, usable, y)


func _cards(items: Array, vp: Vector2, top: float, cards: Array, touch: bool) -> float:
	var grid := ResponsiveGrid.layout(vp, COL_MIN, COL_MAX, COL_GUTTER)
	var xs: Array = grid.get("xs", []) as Array
	var cols: int = maxi(int(grid.get("cols", 1)), 1)
	var cell_w: float = float(grid.get("cell_w", vp.x - PAD * 2.0))
	var y := top
	var index := 0
	while index < cards.size():
		var row_end := mini(index + cols, cards.size())
		var row_h := 0.0
		for i in range(index, row_end):
			var card: Dictionary = cards[i] as Dictionary
			row_h = maxf(row_h, NewsHeroCard.measure(cell_w, "card",
				card.get("copy", {}) as Dictionary, touch))
		for i in range(index, row_end):
			var card: Dictionary = cards[i] as Dictionary
			var slot := i - index
			var x: float = float(xs[slot]) if slot < xs.size() else PAD
			items.append({"id": "news:open:%d" % int(card.get("id", 0)), "kind": "news_card",
				"variant": "card", "article": card.get("article", {}),
				"facts": card.get("facts", {}), "copy": card.get("copy", {}),
				"unread": bool(card.get("unread", false)), "touch": touch,
				"rect": Rect2(x, y, cell_w, row_h)})
		y += row_h + CARD_GAP
		index = row_end
	return y - CARD_GAP

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	var touch := bool(view.get("touch", false))
	var right: float = LeagueExtra.primary_rect(vp, CONTINUE_W, touch).size.x + 12.0
	LeagueExtra.header(c, vp, fonts, _chrome_title(view), _chrome_meta(view), right, true, touch)

# gd-tools: no cover end
