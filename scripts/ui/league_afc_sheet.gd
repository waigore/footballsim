class_name LeagueAfcSheet
extends RefCounted


const HEADER := LeagueChrome.HEADER

var hints := DateHints.new()
var names := InterestNames.new()
var body := LeagueEuropeBody.new()
var stage_board := EuropeStageBoard.new()
var stage_open := false


func hub_layout(vp: Vector2, view: Dictionary) -> Array:
	stage_open = false
	return LeagueContinentalHub.layout(vp, view, "afc:comp:",
		"THIS SAVE DOES NOT RUN THE AFC CLUB COMPETITIONS",
		"No AFC fixture is due today — CONTINUE moves the clock.")


func stage_layout(vp: Vector2, view: Dictionary) -> Array:
	stage_open = true
	var top := HEADER + 6.0
	var items: Array = []
	if bool(view.get("fast_notice", false)):
		items.append({"id": "", "kind": "note",
			"label": LeagueColumns.fit_name(LeagueTableChrome.fast_notice(vp),
				UiTheme.medium(), 10, vp.x - 48.0),
			"rect": Rect2(24.0, top, vp.x - 48.0, 18.0)})
		top += 24.0
	items.append_array(LeagueAfcStage.layout(vp, view, top))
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
	var caption := str(view.get("stage", ""))
	if str(view.get("detail", "full")) == "fast":
		caption = "FAST SIM  ·  " + caption
	LeagueExtra.header(c, vp, fonts, "AFC · " + str(view.get("short", "")),
		caption, 96.0, true, bool(view.get("touch", false)))

# gd-tools: no cover end
