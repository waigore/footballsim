class_name LeagueLoadSheet
extends RefCounted


const DELETE_ALL_W := 160.0
const BANNER_LINE := 20.0


var hints := DateHints.new()

var board := StartBoard.new()


static func load_width(vp: Vector2) -> float:
	return maxf(vp.x - 48.0, 1.0)


static func delete_all_label(vp: Vector2, touch: bool) -> String:
	if touch and vp.x < LeagueExtra.TOUCH_TIGHT_W:
		return "DELETE ALL"
	return "DELETE ALL SAVES"


static func header_right(vp: Vector2, touch: bool, has_saves: bool) -> float:
	if not has_saves:
		return 0.0
	return LeagueExtra.primary_right(vp, DELETE_ALL_W, touch)


static func delete_all_item(vp: Vector2, touch: bool) -> Dictionary:
	return {"id": "delete:all", "kind": "button", "label": delete_all_label(vp, touch),
		"pinned": true, "danger": true,
		"rect": LeagueExtra.primary_rect(vp, DELETE_ALL_W, touch)}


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


static func banner_lines(error: String) -> Array:
	var out: Array = []
	if error == "":
		return out
	var head := error.split(": ", true, 1)
	out.append("! " + str(head[0]) + (":" if head.size() > 1 else ""))
	if head.size() < 2:
		return out
	for part in str(head[1]).split("; ", false):
		var bits := str(part).split(" (", true, 1)
		out.append("   " + str(bits[0]))
		if bits.size() > 1:
			out.append("   (" + str(bits[1]))
	return out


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
	var banner := banner_lines(str(view.get("error", "")))
	var y := LeagueStartSheet.HEADER + 26.0
	var extras: Array = []
	for line in banner:
		extras.append({"label": str(line), "tone": "danger", "rect": Rect2(24.0, y, w, BANNER_LINE)})
		y += BANNER_LINE
	if not banner.is_empty():
		y += 18.0
	var row_h: float = StartSaveRows.row_height(touch)
	var grid := ResponsiveGrid.layout(vp)
	var cols: int = int(grid["cols"])
	var cell_w: float = float(grid["cell_w"])
	var gutter: float = float(grid["gutter"])
	var x0: float = float(grid["x0"])
	var base_y := y
	for i in range(saves.size()):
		var save: Dictionary = saves[i]
		var ax: float = ResponsiveGrid.cell_x(i, cols, cell_w, gutter, x0)
		var ay: float = base_y + float(int(i / float(cols))) * (row_h + StartSaveRows.ROW_GAP)
		var row := Rect2(ax, ay, cell_w, row_h)
		var delete := StartSaveRows.delete_rect(row, touch)
		items.append({"id": "open:" + str(save["slug"]), "kind": "save_row",
			"rect": row, "save": save, "delete_rect": delete,
			"played": ago_label(stamp_epoch(str(save.get("saved_at", "")),
				int(save.get("modified", 0))), now),
			"current": str(save["slug"]) == current})
		items.append({"id": "delete:" + str(save["slug"]), "kind": "delete",
			"rect": delete, "slug": str(save["slug"])})
	var lines := int(ceil(float(saves.size()) / float(maxi(cols, 1))))
	if lines == 0:
		y = base_y
	else:
		y = base_y + float(lines) * (row_h + StartSaveRows.ROW_GAP)
	if not saves.is_empty():
		items.append(delete_all_item(vp, touch))
	items.append(LeagueExtra.back_item(touch))
	board.view = view
	board.hints = hints
	if saves.is_empty():
		extras.append({"label": "No saves yet — start a New League from the menu.",
			"rect": Rect2(24.0, y, w, 18.0)})
	board.extras = extras
	board.settle(LeagueWizardNations.scrolling(items), false)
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
	var touch := bool(view.get("touch", false))
	var saves: Array = view.get("saves", [])
	var right := header_right(vp, touch, not saves.is_empty())
	LeagueExtra.header(c, vp, fonts, "LOAD LEAGUE", "NAMED SEASONS", right, true, touch, false)

# gd-tools: no cover end
