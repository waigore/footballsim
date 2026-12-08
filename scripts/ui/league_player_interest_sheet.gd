class_name LeaguePlayerInterestSheet
extends RefCounted


const HEADER := LeagueExtra.HEADER
const ROW_H := LeagueExtra.ROW_H
const GAP := LeagueExtra.GAP
const FIELD_H := LeagueExtra.FIELD_H
const ROW_H_PLAYER := 62.0
const PAGE_H := 30.0

var cache := {}

var hints := DateHints.new()

var strip := LeaguePlayerBoard.new()

var live := false


static func empty_note(touch: bool) -> String:
	return "No players yet — search above, star a player page, or long-press a " \
		+ "player name anywhere." if touch \
		else "No players yet — search above, star a player page, or hold a player " \
		+ "name anywhere."


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	live = str(view.get("focus", "")) == LeagueFieldFocus.PLAYER_INTEREST
	var items: Array = []
	items.append(LeagueExtra.back_item(touch))
	var row_h: float = 48.0 if touch else ROW_H
	var lane := SheetLane.new(vp, HEADER + 10.0, row_h, GAP)
	lane.row(items, {"id": "player_interest:search", "kind": "field",
		"value": str(view.get("query", ""))}, FIELD_H, 8.0)
	var results: Array = view.get("results", [])
	for player in results:
		lane.row(items, {"id": "pint:add:" + str(player["id"]), "kind": "result",
			"player": player})
	if not results.is_empty():
		lane.skip(8.0)
	lane.caption(items, "YOUR PLAYERS")
	var players: Array = view.get("players", [])
	if players.is_empty():
		items.append({"id": "", "kind": "note", "label": empty_note(touch),
			"rect": lane.rect(24.0)})
	var door_h: float = UiChrome.tap_h(ROW_H - 8.0, touch)
	var player_h: float = UiChrome.tap_h(ROW_H_PLAYER, touch)
	var detail_h := 0.0
	for player in players:
		var box := lane.row(items, {"id": EntityLabel.player_door(str(player["id"])),
			"kind": "row", "player": player}, player_h)
		items.append({"id": "pint:remove:" + str(player["id"]), "kind": "remove",
			"rect": Rect2(box.end.x - 96.0, box.position.y + (player_h - door_h) * 0.5,
				88.0, door_h)})
		detail_h = box.size.y
	items.append_array(_pager(items, lane, view, touch))
	return items


func _pager(items: Array, lane: SheetLane, view: Dictionary, touch: bool) -> Array:
	var pages := int(view.get("pages", 1))
	if pages <= 1:
		return []
	var page := int(view.get("page", 0))
	var band_h: float = UiChrome.tap_h(PAGE_H, touch)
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


func settle(items: Array, vp: Vector2) -> void:
	strip.size = Vector2(vp.x, maxf(vp.y, 1.0))
	strip.settle(items, live)

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, "PLAYERS OF INTEREST",
		"%d STARRED" % int(view.get("total", 0)),
		0.0, true, bool(view.get("touch", false)))

# gd-tools: no cover end
