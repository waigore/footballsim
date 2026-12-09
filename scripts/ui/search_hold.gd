class_name SearchHold
extends RefCounted


static func club_at(screen: LeagueScreen, point: Vector2) -> String:
	var found := entity_at(screen, point)
	return str(found.get("id", "")) if str(found.get("kind", "")) == EntitySearch.CLUB else ""


static func entity_at(screen: LeagueScreen, point: Vector2) -> Dictionary:
	if screen == null or screen.search_layer == null:
		return {}
	if not screen.search.list_open():
		return {}
	var index: int = screen.search_layer.row_index_at(point)
	if index < 0:
		return {}
	var rows: Array = screen.search.state.rows
	if index >= rows.size():
		return {}
	var hit: Dictionary = rows[index]
	var kind := str(hit.get("type", ""))
	if kind != EntitySearch.CLUB and kind != EntitySearch.PLAYER:
		return {}
	return {"kind": kind, "id": str(hit.get("id", ""))}
