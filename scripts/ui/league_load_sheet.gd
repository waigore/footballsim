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


func load_layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = []
	var saves: Array = view.get("saves", [])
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
			"rect": row, "save": save})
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
