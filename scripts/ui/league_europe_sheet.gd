class_name LeagueEuropeSheet
extends RefCounted


const HEADER := LeagueChrome.HEADER
const CARD_H := 78.0
const CARD_TOUCH_H := 86.0
const CAPTION_H := 22.0
const CHIP_H := 28.0

var cache := {}
var hints := DateHints.new()
var names := InterestNames.new()
var body := LeagueEuropeBody.new()


static func card_h(touch: bool) -> float:
	var height: float = EuropeCard.card_height(CARD_H)
	if touch:
		height = maxf(height, CARD_TOUCH_H)
	return height


static func chip_h(touch: bool) -> float:
	return UiChrome.tap_h(maxf(CHIP_H,
		ceilf(ChromeRhythm.box_h(UiTheme.bold(), &"label")) + 8.0), touch)


static func _fast_item(vp: Vector2, width: float, y: float) -> Dictionary:
	return {"id": "", "kind": "note",
		"label": LeagueColumns.fit_name(LeagueTableChrome.fast_notice(vp),
			UiTypography.font(&"caption"), &"caption", width),
		"rect": Rect2(24.0, y, width, 18.0)}


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = []
	var width := vp.x - 48.0
	var grid := ResponsiveGrid.layout(vp)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var gutter := float(grid["gutter"])
	var y := HEADER + 12.0
	var cards: Array = view.get("cards", [])
	var card_h: float = card_h(touch)
	for start in range(0, cards.size(), cols):
		var top := y
		for offset in range(cols):
			var index := start + offset
			if index >= cards.size():
				break
			var card: Dictionary = cards[index]
			items.append({"id": "europe:comp:" + str(card.get("id", "")),
				"kind": "europe_card", "card": card,
				"rect": Rect2(float(xs[offset]), top, cell_w, card_h)})
		y = top + card_h + gutter
	if cards.is_empty():
		items.append({"id": "", "kind": "note",
			"label": "THIS SAVE DOES NOT RUN THE UEFA CLUB COMPETITIONS",
			"rect": Rect2(24.0, y, width, 20.0)})
		y += 28.0
	if bool(view.get("fast_notice", false)):
		items.append(_fast_item(vp, width, y))
		y += 26.0
	var carried: Array = view.get("carried", [])
	if not carried.is_empty():
		var names: Array = []
		for iso in carried:
			names.append(str(iso))
		items.append({"id": "", "kind": "note",
			"label": "CARRIED OVER · " + " · ".join(PackedStringArray(names)),
			"rect": Rect2(24.0, y, width, 18.0)})
		y += 26.0
	var draws: Array = view.get("draws", [])
	if not draws.is_empty():
		items.append({"id": "", "kind": "caption", "label": "DRAW CEREMONY",
			"rect": Rect2(24.0, y, width, 16.0)})
		y += CAPTION_H
		var chip_h: float = chip_h(touch)
		for start in range(0, draws.size(), cols):
			var top := y
			for offset in range(cols):
				var index := start + offset
				if index >= draws.size():
					break
				var draw: Dictionary = draws[index]
				items.append({"id": "europe:draw:%s:%s" % [str(draw.get("competition", "")),
					str(draw.get("round", ""))], "kind": "draw_chip",
					"label": str(draw.get("label", "")),
					"rect": Rect2(float(xs[offset]), top, cell_w, chip_h)})
			y = top + chip_h + gutter
		var more := int(view.get("draws_more", 0))
		if more > 0:
			items.append({"id": "", "kind": "note",
				"label": "%d MORE DRAW%s WAITING" % [more, "" if more == 1 else "S"],
				"rect": Rect2(24.0, y, width, 18.0)})
			y += 24.0
	items.append({"id": "", "kind": "caption", "label": "TONIGHT",
		"rect": Rect2(24.0, y, width, 16.0)})
	y += CAPTION_H
	items.append({"id": "rules:qualification", "kind": "chip", "label": "QUALIFICATION",
		"rect": Rect2(24.0, y, minf(width, 320.0), chip_h(touch))})
	y += chip_h(touch) + 8.0
	var interest := LeagueInterestMark.set_of(view.get("interests", []))
	var tonight: Array = view.get("tonight", [])
	items.append_array(LeaguePlanSheet.layout(tonight, interest, 24.0, vp.x - 24.0, y, touch, vp))
	if tonight.is_empty() and not cards.is_empty():
		items.append({"id": "", "kind": "note",
			"label": "No UEFA fixture is due today — CONTINUE moves the clock.",
			"rect": Rect2(24.0, y, width, 18.0)})
	items.append(LeagueExtra.back_item(touch))
	items.append({"id": "continue", "kind": "button", "label": "CONTINUE",
		"pinned": true, "rect": LeagueExtra.primary_rect(vp, 140.0, touch)})
	return items


func europe_layer() -> Control:
	return body


func settle(items: Array, vp: Vector2) -> void:
	names.clear()
	body.size = Vector2(vp.x, maxf(vp.y, 1.0))
	body.settle(items, vp)
	for zone in body.name_zones():
		names.add(zone["rect"] as Rect2, str(zone["club_id"]))

# gd-tools: no cover start


func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		hints_out: DateHints) -> void:
	var touch := bool(view.get("touch", false))
	var right: float = LeagueExtra.primary_rect(vp, 140.0, touch).size.x + 12.0
	var day := str(view.get("day", ""))
	var caption: String = "CONTINENTAL NIGHTS" if day == "" else day + " · UEFA NIGHTS"
	var band: Dictionary = LeagueExtra.header(c, vp, fonts, "EUROPE", caption, right, true, touch)
	var date := str(view.get("date", ""))
	if date != "" and str(band.get("caption", "")) != "":
		var rect: Rect2 = band["caption_rect"]
		hints_out.add(Rect2(rect.position.x, 24.0, DateHints.width(fonts["bold"],
			FixtureCalendar.day_label(date), 10), 14.0), date)

# gd-tools: no cover end
