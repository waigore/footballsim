class_name LeaguePlayerInterestSheet
extends InterestSheet


const ROW_H_PLAYER := 62.0
const PAGE_H := 30.0


static func empty_note(touch: bool) -> String:
	return "No players yet — search above, star a player page, or long-press a " \
		+ "player name anywhere." if touch \
		else "No players yet — search above, star a player page, or hold a player " \
		+ "name anywhere."


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	live = str(view.get("focus", "")) == LeagueFieldFocus.PLAYER_INTEREST
	names.clear()
	var items: Array = row_lane(vp, view, "player_interest:search", "SEARCH PLAYERS")
	var row_h: float = 48.0 if touch else ROW_H
	var lane := SheetLane.new(vp, HEADER + 10.0, row_h, GAP)
	lane.skip(field_h(touch) + 8.0)
	var grid := ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W, ResponsiveGrid.MAX_COLS,
		ResponsiveGrid.GUTTER)
	var gap := float(grid["gutter"])
	var results: Array = view.get("results", [])
	if not results.is_empty():
		_results_grid(items, lane, results, grid, row_h, gap)
		lane.skip(8.0)
	lane.row(items, {"id": "", "kind": "caption", "label": "YOUR PLAYERS"},
		InterestBoard.caption_h(), InterestBoard.BAND_GAP)
	var players: Array = view.get("players", [])
	if players.is_empty():
		lane.row(items, {"id": "", "kind": "note", "label": empty_note(touch)},
			InterestBoard.note_h(), InterestBoard.BAND_GAP)
	var player_h: float = UiChrome.tap_h(InterestRows.player_height(ROW_H_PLAYER), touch)
	if not players.is_empty():
		_players_grid(items, lane, players, grid, player_h, gap, touch)
	items.append_array(_pager(items, lane, view, touch))
	return items


func _results_grid(items: Array, lane: SheetLane, results: Array, grid: Dictionary,
		row_h: float, gap: float) -> void:
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var y := lane.y
	var row_top := y
	var col := 0
	var tallest := 0.0
	for i in range(results.size()):
		var player: Dictionary = results[i]
		if col == 0:
			row_top = y
		var box := Rect2(float(xs[col]), y, cell_w, row_h)
		items.append({"id": "pint:add:" + str(player["id"]), "kind": "player_result",
			"player": player, "rect": box})
		tallest = maxf(tallest, row_h)
		col += 1
		if col >= cols or i == results.size() - 1:
			y = row_top + tallest + gap
			col = 0
			tallest = 0.0
	lane.y = y


func _players_grid(items: Array, lane: SheetLane, players: Array, grid: Dictionary,
		player_h: float, gap: float, touch: bool) -> void:
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var name_size: int = InterestRows.player_sizes().x
	var y := lane.y
	var row_top := y
	var col := 0
	var tallest := 0.0
	for i in range(players.size()):
		var player: Dictionary = players[i]
		if col == 0:
			row_top = y
		var box := Rect2(float(xs[col]), y, cell_w, player_h)
		items.append({"id": EntityLabel.player_door(str(player["id"])), "kind": "player",
			"player": player, "rect": box})
		var head := "%s · %s · %s" % [str(player.get("name", "")),
			str(player.get("pos", "")), str(player.get("ovr", ""))]
		var name_box := Rect2(box.position,
			Vector2(maxf(box.size.x - REMOVE_INSET, 0.0), box.size.y))
		names.add_player(InterestNames.lead(name_box, UiTheme.bold(), head,
			name_size, InterestRows.NAME_INSET), str(player["id"]))
		items.append({"id": "pint:remove:" + str(player["id"]), "kind": "remove",
			"rect": remove_rect(box, player_h, touch)})
		tallest = maxf(tallest, player_h)
		col += 1
		if col >= cols or i == players.size() - 1:
			y = row_top + tallest + gap
			col = 0
			tallest = 0.0
	lane.y = y


func _pager(items: Array, lane: SheetLane, view: Dictionary, touch: bool) -> Array:
	var pages := int(view.get("pages", 1))
	if pages <= 1:
		return []
	var page := int(view.get("page", 0))
	var band_h: float = maxf(UiChrome.tap_h(PAGE_H, touch), InterestBoard.caption_h())
	var band := lane.rect(band_h)
	lane.skip(band_h + GAP)
	var door_w: float = UiChrome.tap_h(88.0, touch)
	var out: Array = []
	out.append({"id": "pint:page:prev" if page > 0 else "", "kind": "button",
		"label": "< PREV", "rect": Rect2(band.position.x, band.position.y, door_w, band_h),
		"disabled": page <= 0})
	out.append({"id": "pint:page:next" if page < pages - 1 else "", "kind": "button",
		"label": "NEXT >", "rect": Rect2(band.end.x - door_w, band.position.y, door_w, band_h),
		"disabled": page >= pages - 1})
	out.append({"id": "", "kind": "caption",
		"label": "PAGE %d / %d" % [page + 1, pages],
		"rect": Rect2(band.position.x + door_w + 8.0, band.position.y,
			maxf(band.size.x - door_w * 2.0 - 16.0, 60.0), band_h)})
	return out

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	chrome_header(c, vp, fonts, view, "PLAYERS OF INTEREST",
		"%d STARRED" % int(view.get("total", 0)))

# gd-tools: no cover end
