class_name LeagueContinentalHub
extends RefCounted


const HEADER := LeagueChrome.HEADER
const CAPTION_H := 22.0


static func layout(vp: Vector2, view: Dictionary, prefix: String, empty_label: String,
		quiet_label: String) -> Array:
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
	var card_h: float = LeagueEuropeSheet.card_h(touch)
	for start in range(0, cards.size(), cols):
		var top := y
		for offset in range(cols):
			var index := start + offset
			if index >= cards.size():
				break
			var card: Dictionary = cards[index]
			items.append({"id": prefix + str(card.get("id", "")),
				"kind": "europe_card", "card": card,
				"rect": Rect2(float(xs[offset]), top, cell_w, card_h)})
		y = top + card_h + gutter
	if cards.is_empty():
		items.append({"id": "", "kind": "note", "label": empty_label,
			"rect": Rect2(24.0, y, width, 20.0)})
		y += 28.0
	if bool(view.get("fast_notice", false)):
		items.append({"id": "", "kind": "note",
			"label": LeagueColumns.fit_name(LeagueTableChrome.fast_notice(vp),
				UiTheme.medium(), 10, width),
			"rect": Rect2(24.0, y, width, 18.0)})
		y += 26.0
	items.append({"id": "", "kind": "caption", "label": "TONIGHT",
		"rect": Rect2(24.0, y, width, 16.0)})
	y += CAPTION_H
	items.append({"id": "rules:qualification", "kind": "chip", "label": "QUALIFICATION",
		"rect": Rect2(24.0, y, minf(width, 320.0), LeagueEuropeSheet.chip_h(touch))})
	y += LeagueEuropeSheet.chip_h(touch) + 8.0
	var interest := LeagueInterestMark.set_of(view.get("interests", []))
	var tonight: Array = view.get("tonight", [])
	items.append_array(LeaguePlanSheet.layout(tonight, interest, 24.0, vp.x - 24.0, y, touch, vp))
	if tonight.is_empty() and not cards.is_empty():
		items.append({"id": "", "kind": "note", "label": quiet_label,
			"rect": Rect2(24.0, y, width, 18.0)})
	items.append(LeagueExtra.back_item(touch))
	items.append({"id": "continue", "kind": "button", "label": "CONTINUE",
		"pinned": true, "rect": LeagueExtra.primary_rect(vp, 140.0, touch)})
	return items
