class_name LeagueLoadSheet
extends RefCounted


const LOAD_W := 620.0
const LOAD_WIDE := 1120.0


var hints := DateHints.new()

var board := StartBoard.new()


static func load_width(vp: Vector2) -> float:
	return LeagueStartSheet.capped_width(vp, LOAD_W, LOAD_WIDE)


static func status_label(status: String) -> String:
	var token := status.strip_edges()
	if token == "in_progress":
		return "IN PROGRESS"
	if token == "complete":
		return "COMPLETE"
	return token.replace("_", " ").to_upper()


static func league_badges(csv: String, uefa: String = "off") -> String:
	var ids: Array = []
	for cid in csv.split(",", false):
		if cid != "":
			ids.append(str(cid))
	if uefa == "on":
		for cid in LeagueUefa.IDS:
			ids.append(str(cid))
	if ids.is_empty():
		return "PL"
	return "+".join(PackedStringArray(ids))


static func stamp_epoch(stamp: String, fallback: int) -> int:
	var token := stamp.strip_edges()
	if token.length() < 19:
		return fallback
	var at := int(Time.get_unix_time_from_datetime_string(token))
	return at if at > 0 else fallback


static func ago_label(modified: int, now: int) -> String:
	if modified <= 0 or now <= modified:
		return "JUST NOW"
	var age := now - modified
	if age < 60:
		return "JUST NOW"
	if age < 3600:
		return "%dM AGO" % int(age / 60.0)
	if age < 86400:
		return "%dH AGO" % int(age / 3600.0)
	if age < 604800:
		return "%dD AGO" % int(age / 86400.0)
	return ""


func load_layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = []
	var saves: Array = view.get("saves", [])
	var open := LeagueSave.current
	var current := str(view.get("current", ""))
	if current == "" and open != null:
		current = open.slug
	var now := int(Time.get_unix_time_from_system())
	var w := load_width(vp)
	var y := LeagueStartSheet.HEADER + 26.0
	var row_h: float = UiChrome.tap_h(40.0, touch)
	var del_h: float = UiChrome.tap_h(32.0, touch)
	var del_w: float = UiChrome.tap_h(40.0, touch)
	var del_x: float = w - 16.0 - del_w if touch else w - 84.0

	for i in range(saves.size()):
		var save: Dictionary = saves[i]
		var row := Rect2(24.0, y, w, row_h)
		items.append({"id": "open:" + str(save["slug"]), "kind": "save_row",
			"rect": row, "save": save,
			"played": ago_label(stamp_epoch(str(save.get("saved_at", "")),
				int(save.get("modified", 0))), now),
			"current": str(save["slug"]) == current})
		items.append({"id": "delete:" + str(save["slug"]), "kind": "delete",
			"rect": Rect2(24.0 + del_x, row.position.y + (row_h - del_h) * 0.5, del_w, del_h),
			"slug": str(save["slug"])})
		y += row_h + 6.0
	items.append(LeagueExtra.back_item(touch))
	board.view = view
	board.hints = hints
	board.extras = [] if not saves.is_empty() else [{"label":
		"No saves yet — start a New League from the menu.",
		"rect": Rect2(24.0, LeagueStartSheet.HEADER + 26.0, w, 18.0)}]
	board.settle(items, false)
	return items


func start_layer() -> Control:
	return board

# gd-tools: no cover start

func draw_load_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	if c is LeagueChromeView:
		for child in (c as LeagueChromeView).get_children():
			if child is ColorRect and (child as ColorRect).size.is_equal_approx(vp):
				(child as ColorRect).color = Color(0.008, 0.014, 0.018, 1.0)
				break
	LeagueExtra.header(c, vp, fonts, "LOAD LEAGUE", "NAMED SEASONS", 0.0, true,
		bool(view.get("touch", false)), false)

# gd-tools: no cover end
