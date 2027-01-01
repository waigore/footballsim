class_name LeaguePodiumSheet
extends RefCounted


const HEADER := LeagueChrome.HEADER
const BAR_H := LeagueChrome.BAR_H

var hints := DateHints.new()

var names: InterestNames = null

var body := LeaguePodiumBody.new()


func layout(vp: Vector2, view: Dictionary) -> Array:
	hints.clear()
	var summary: Dictionary = view.get("summary", {})
	var continental: Array = view.get("continental", [])
	var touch := bool(view.get("touch", false))
	var items: Array = []
	var height := _build(summary, continental, ResponsiveGrid.usable_width(vp),
		view.get("player_interests", []), touch)
	if names != null:
		names.clear()
		for zone in body.player_zones:
			var rect: Rect2 = zone["rect"]
			names.add_player(Rect2(rect.position + Vector2(0.0, HEADER), rect.size),
				str(zone["player_id"]))
	items.append({"id": "", "kind": "extent",
		"rect": Rect2(24.0, HEADER + LeaguePodiumBody.TOP_PAD, vp.x - 48.0, height)})
	var zones: Array = []
	for zone in body.club_zones:
		var rect: Rect2 = zone["rect"]
		zones.append({"club_id": zone["club_id"],
			"rect": Rect2(rect.position + Vector2(0.0, HEADER), rect.size)})
	items.append_array(EntityLabel.club_doors(zones))
	items.append(LeagueExtra.back_item(touch))
	var safe: float = DisplayCaps.safe_bottom(vp)
	var floor_y: float = ChromeRhythm.usable_bottom(vp, safe)
	if bool(view.get("bar_shown", true)):
		floor_y = StatusBarLayout.bar_rect(vp, safe, UiTheme.medium()).position.y \
			- ChromeRhythm.CLEAR
	var bar_h := bar_height(touch)
	var bar_top := floor_y - bar_h
	items.append({"id": "table", "kind": "button", "label": "TABLE", "primary": false, "pinned": true,
		"rect": Rect2(24.0, bar_top, 104.0, bar_h)})
	items.append({"id": "menu", "kind": "button", "label": "MAIN MENU", "primary": false, "pinned": true,
		"rect": Rect2(24.0 + 116.0, bar_top, 148.0, bar_h)})
	var new_x := 24.0 + 116.0 + 148.0 + 12.0
	if vp.x - 24.0 - 160.0 > new_x:
		new_x = vp.x - 24.0 - 160.0
	items.append({"id": "season:new", "kind": "button", "label": "NEW SEASON", "primary": true,
		"pinned": true,
		"rect": Rect2(new_x, bar_top, 160.0, bar_h)})
	return items


static func bar_height(touch: bool = false) -> float:
	return UiChrome.tap_h(BAR_H - 14.0, touch)


func frame_height(view: Dictionary, vp: Vector2 = Vector2(1280.0, 900.0)) -> float:
	var summary: Dictionary = view.get("summary", {})
	var continental: Array = view.get("continental", [])
	var scratch := LeaguePodiumBody.new()
	var height := _build_on(scratch, summary, continental, ResponsiveGrid.usable_width(vp),
		view.get("player_interests", []), bool(view.get("touch", false)))
	scratch.free()
	return height


func _build(summary: Dictionary, continental: Array, width: float,
		stars: Array = [], touch: bool = false) -> float:
	return _build_on(body, summary, continental, width, stars, touch)


func _build_on(target: LeaguePodiumBody, summary: Dictionary, continental: Array,
		width: float, stars: Array = [], touch: bool = false) -> float:
	var rows: Array = []
	for section in sections(summary):
		var copy: Dictionary = (section as Dictionary).duplicate()
		copy["player_interests"] = stars
		rows.append(copy)
	return target.build(summary, rows, LeaguePodiumModel.cups_lines(summary),
		continental, width, touch)


static func sections(summary: Dictionary) -> Array:
	return LeaguePodiumModel.sections(summary)


static func cups_of(summary: Dictionary) -> Array:
	return LeaguePodiumModel.cups_of(summary)


static func cups_height(summary: Dictionary) -> float:
	return LeaguePodiumModel.cups_height(summary)


static func promotion_rows(section: Dictionary) -> Dictionary:
	return LeaguePodiumModel.promotion_rows(section)


static func cups_lines(summary: Dictionary) -> Array:
	return LeaguePodiumModel.cups_lines(summary)

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	var caption := str(view.get("name", ""))
	if str(view.get("season", "")) != "":
		caption += "  ·  " + str(view.get("season", ""))
	LeagueExtra.header(c, vp, fonts, "SEASON COMPLETE", caption, 0.0, true,
		bool(view.get("touch", false)))

# gd-tools: no cover end
