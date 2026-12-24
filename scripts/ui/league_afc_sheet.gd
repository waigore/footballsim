class_name LeagueAfcSheet
extends RefCounted


const HEADER := LeagueChrome.HEADER
const CARD_GAP := 8.0
const CAPTION_H := 22.0

var hints := DateHints.new()
var names := InterestNames.new()
var body := LeagueEuropeBody.new()
var stage_board := EuropeStageBoard.new()
var stage_open := false


func hub_layout(vp: Vector2, view: Dictionary) -> Array:
	stage_open = false
	var touch := bool(view.get("touch", false))
	var items: Array = []
	var width := vp.x - 48.0
	var y := HEADER + 12.0
	var cards: Array = view.get("cards", [])
	for card in cards:
		items.append({"id": "afc:comp:" + str(card.get("id", "")),
			"kind": "europe_card", "card": card,
			"rect": Rect2(24.0, y, width, LeagueConmebolSheet.card_h(touch))})
		y += LeagueConmebolSheet.card_h(touch) + CARD_GAP
	if cards.is_empty():
		items.append({"id": "", "kind": "note",
			"label": "THIS SAVE DOES NOT RUN THE AFC CLUB COMPETITIONS",
			"rect": Rect2(24.0, y, width, 20.0)})
		y += 28.0
	items.append({"id": "", "kind": "caption", "label": "TONIGHT",
		"rect": Rect2(24.0, y, width, 16.0)})
	y += CAPTION_H
	items.append({"id": "rules:qualification", "kind": "chip", "label": "QUALIFICATION",
		"rect": Rect2(24.0, y, minf(width, 320.0), UiChrome.tap_h(28.0, touch))})
	y += UiChrome.tap_h(28.0, touch) + 8.0
	var interest := LeagueInterestMark.set_of(view.get("interests", []))
	var tonight: Array = view.get("tonight", [])
	items.append_array(LeaguePlanSheet.layout(tonight, interest, 24.0, vp.x - 24.0, y, touch, vp))
	if tonight.is_empty() and not cards.is_empty():
		items.append({"id": "", "kind": "note",
			"label": "No AFC fixture is due today — CONTINUE moves the clock.",
			"rect": Rect2(24.0, y, width, 18.0)})
	items.append(LeagueExtra.back_item(touch))
	items.append({"id": "continue", "kind": "button", "label": "CONTINUE", "primary": true,
		"pinned": true, "rect": LeagueExtra.primary_rect(vp, 140.0, touch)})
	return items


func stage_layout(vp: Vector2, view: Dictionary) -> Array:
	stage_open = true
	var items := LeagueAfcStage.layout(vp, view, HEADER + 6.0)
	items.append(LeagueExtra.back_item(bool(view.get("touch", false))))
	stage_board.view = view
	stage_board.names = names
	names.clear()
	stage_board.size = vp
	stage_board.settle(items)
	return items


func afc_layer() -> Control:
	return stage_board if stage_open else body


func settle(items: Array, vp: Vector2) -> void:
	names.clear()
	if stage_open:
		return
	body.size = Vector2(vp.x, maxf(vp.y, 1.0))
	body.settle(items, vp)
	for zone in body.name_zones():
		names.add(zone["rect"] as Rect2, str(zone["club_id"]))

# gd-tools: no cover start


func draw_hub_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		hints_out: DateHints) -> void:
	var touch := bool(view.get("touch", false))
	var right: float = LeagueExtra.primary_rect(vp, 140.0, touch).size.x + 12.0
	var day := str(view.get("day", ""))
	var caption: String = "AFC NIGHTS" if day == "" else day + " · AFC NIGHTS"
	var band: Dictionary = LeagueExtra.header(c, vp, fonts, "AFC", caption, right, true, touch)
	var date := str(view.get("date", ""))
	if date == "" or str(band.get("caption", "")) == "":
		return
	var rect: Rect2 = band["caption_rect"]
	hints_out.add(Rect2(rect.position.x, 24.0, DateHints.width(fonts["bold"],
		FixtureCalendar.day_label(date), 10), 14.0), date)


func draw_stage_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints_out: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, "AFC · " + str(view.get("short", "")),
		str(view.get("stage", "")), 96.0, true, bool(view.get("touch", false)))

# gd-tools: no cover end
