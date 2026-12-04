class_name SearchHold
extends RefCounted


static func club_at(screen: LeagueScreen, point: Vector2) -> String:
	if screen == null or screen.search_layer == null:
		return ""
	if not screen.search.list_open():
		return ""
	var index: int = screen.search_layer.row_index_at(point)
	if index < 0:
		return ""
	var rows: Array = screen.search.state.rows
	if index >= rows.size():
		return ""
	var hit: Dictionary = rows[index]
	if str(hit.get("type", "")) != EntitySearch.CLUB:
		return ""
	return str(hit.get("id", ""))
