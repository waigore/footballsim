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
	var results: Array = view.get("results", [])
	for player in results:
		lane.row(items, {"id": "pint:add:" + str(player["id"]), "kind": "player_result",
			"player": player})
	if not results.is_empty():
		lane.skip(8.0)
	lane.row(items, {"id": "", "kind": "caption", "label": "YOUR PLAYERS"},
		InterestBoard.caption_h(), InterestBoard.BAND_GAP)
	var players: Array = view.get("players", [])
	if players.is_empty():
		lane.row(items, {"id": "", "kind": "note", "label": empty_note(touch)},
			InterestBoard.note_h(), InterestBoard.BAND_GAP)
	var player_h: float = UiChrome.tap_h(InterestRows.player_height(ROW_H_PLAYER), touch)
	var name_size: int = InterestRows.player_sizes().x
	for player in players:
		var box := lane.row(items, {"id": EntityLabel.player_door(str(player["id"])),
			"kind": "player", "player": player}, player_h)
		var head := "%s · %s · %s" % [str(player.get("name", "")),
			str(player.get("pos", "")), str(player.get("ovr", ""))]
		names.add_player(InterestNames.lead(box, UiTheme.bold(), head,
			name_size, InterestRows.NAME_INSET), str(player["id"]))
		items.append({"id": "pint:remove:" + str(player["id"]), "kind": "remove",
			"rect": remove_rect(box, player_h, touch)})
	items.append_array(_pager(items, lane, view, touch))
	return items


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
