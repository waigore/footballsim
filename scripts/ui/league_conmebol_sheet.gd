class_name LeagueConmebolSheet
extends RefCounted


const HEADER := LeagueChrome.HEADER
const CARD_H := 78.0
const CARD_TOUCH_H := 86.0
const CARD_GAP := 8.0
const CAPTION_H := 22.0
const ROW_H := 22.0
const ROW_TOUCH_H := 44.0

var hints := DateHints.new()
var names := InterestNames.new()
var body := LeagueEuropeBody.new()
var stage_board := EuropeStageBoard.new()
var stage_open := false


static func card_h(touch: bool) -> float:
	return CARD_TOUCH_H if touch else CARD_H


static func row_h(touch: bool) -> float:
	var base_h: float = ROW_TOUCH_H if touch else ROW_H
	return maxf(base_h, ChromeRhythm.box_h(UiTypography.font(EuropeChromeParts.TABLE_NAME_SIZE),
		EuropeChromeParts.TABLE_NAME_SIZE) + 4.0)


func hub_layout(vp: Vector2, view: Dictionary) -> Array:
	stage_open = false
	return LeagueContinentalHub.layout(vp, view, "conmebol:comp:",
		"THIS SAVE DOES NOT RUN THE CONMEBOL COMPETITIONS",
		"No CONMEBOL fixture is due today — CONTINUE moves the clock.")


func stage_layout(vp: Vector2, view: Dictionary) -> Array:
	stage_open = true
	var touch := bool(view.get("touch", false))
	var items: Array = []
	var width := vp.x - 48.0
	var y := HEADER + 12.0
	if bool(view.get("fast_notice", false)):
		items.append({"id": "", "kind": "note",
			"label": LeagueColumns.fit_name(LeagueTableChrome.fast_notice(vp),
				UiTheme.medium(), 10, width),
			"rect": Rect2(24.0, y, width, 18.0)})
		y += 24.0
	var comp := str(view.get("comp", ""))
	var tabs: Array = view.get("tabs", [])
	var half := (width - 12.0) * 0.5
	var tab_h: float = UiChrome.tap_h(28.0, touch)
	for i in range(tabs.size()):
		var tab: Dictionary = tabs[i]
		items.append({"id": "conmebol:tab:" + str(tab.get("id", "")), "kind": "chip",
			"label": str(tab.get("label", "")), "selected": str(tab.get("id", "")) == "groups",
			"rect": Rect2(24.0 + float(i) * (half + 12.0), y, half, tab_h)})
	y += tab_h + 8.0
	if comp != "":
		items.append({"id": "rules:competition:" + comp, "kind": "chip",
			"label": "QUALIFICATION",
			"rect": Rect2(24.0, y, minf(width, 320.0), UiChrome.tap_h(28.0, touch))})
		y += UiChrome.tap_h(28.0, touch) + 8.0
	var groups: Array = view.get("groups", [])
	for group in groups:
		items.append({"id": "", "kind": "caption",
			"label": "GROUP " + str(group.get("id", "")),
			"rect": Rect2(24.0, y, width, 16.0)})
		y += CAPTION_H
		var rows: Array = group.get("rows", [])
		var step: float = row_h(touch)
		if not rows.is_empty():
			items.append({"id": "", "kind": "eu_head", "sticky": true,
				"table_end": y + 20.0 + float(rows.size()) * step,
				"rect": Rect2(24.0, y, width, 18.0)})
			y += 20.0
		for row in rows:
			items.append({"id": EntityLabel.club_door(str((row as Dictionary).get("club_id", ""))),
				"kind": "eu_row", "row": row,
				"rect": Rect2(24.0, y, width, step)})
			y += step
		y += 8.0
	if groups.is_empty():
		items.append({"id": "", "kind": "note",
			"label": "THE " + _upper(comp) + " GROUP STAGE IS NOT DRAWN YET",
			"rect": Rect2(24.0, y, width, 18.0)})
	items.append(LeagueExtra.back_item(touch))
	stage_board.view = view
	stage_board.names = names
	names.clear()
	stage_board.size = vp
	stage_board.settle(items)
	return items


func europe_layer() -> Control:
	return body


func conmebol_layer() -> Control:
	return stage_board if stage_open else body


func stage_layer() -> Control:
	return stage_board


func settle(items: Array, vp: Vector2) -> void:
	names.clear()
	if stage_open:
		stage_board.size = Vector2(vp.x, maxf(vp.y, 1.0))
		stage_board.settle(items)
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
	var caption: String = "CONMEBOL NIGHTS" if day == "" else day + " · CONMEBOL NIGHTS"
	var band: Dictionary = LeagueExtra.header(c, vp, fonts, "CONMEBOL", caption, right, true, touch)
	_band_hint(band, hints_out, fonts, str(view.get("date", "")))


func draw_stage_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		hints_out: DateHints) -> void:
	var touch := bool(view.get("touch", false))
	var caption := str(view.get("stage", ""))
	if str(view.get("detail", "full")) == "fast":
		caption = "FAST SIM  ·  " + caption
	var band: Dictionary = LeagueExtra.header(c, vp, fonts, _upper(str(view.get("comp", ""))),
		caption, 96.0, true, touch)
	_band_hint(band, hints_out, fonts, "")

# gd-tools: no cover end


func _band_hint(band: Dictionary, hints_out: DateHints, fonts: Dictionary, date: String) -> void:
	if date == "" or str(band.get("caption", "")) == "":
		return
	var rect: Rect2 = band["caption_rect"]
	hints_out.add(Rect2(rect.position.x, 24.0, DateHints.width(fonts["bold"],
		FixtureCalendar.day_label(date), 10), 14.0), date)


static func _upper(competition_id: String) -> String:
	if competition_id == "":
		return "CONMEBOL"
	return str(PLRepository.shared().competition(competition_id).get("short_name",
		competition_id))
