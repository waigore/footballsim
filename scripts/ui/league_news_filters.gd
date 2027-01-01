class_name LeagueNewsFilters
extends RefCounted


const DEFAULT := {"lens": "world", "category": "", "competition_id": "", "club_id": "",
	"player_id": "", "pick": "", "query": ""}
const CATEGORIES := ["all", "transfers", "competitions", "managers", "players"]
const CAP := 99


static func reset(state: Object) -> void:
	(state as LeagueUiState).news_filter = DEFAULT.duplicate(true)


static func merge(state: Object, filter: Dictionary) -> void:
	var out: Dictionary = DEFAULT.duplicate(true)
	for key in out.keys():
		if not filter.has(key):
			continue
		var value := str(filter.get(key, ""))
		if key == "lens":
			out[key] = "following" if value == "following" else "world"
		elif key == "category":
			out[key] = "" if value == "all" else value
		elif value != "":
			out[key] = value
	(state as LeagueUiState).news_filter = out


static func category_of(filter: Dictionary) -> String:
	var category := str(filter.get("category", ""))
	return category if CATEGORIES.has(category) and category != "all" else ""


static func has_entity(filter: Dictionary) -> bool:
	return str(filter.get("competition_id", "")) != "" \
		or str(filter.get("club_id", "")) != "" or str(filter.get("player_id", "")) != ""


static func entity_of(filter: Dictionary) -> Dictionary:
	var competition_id := str(filter.get("competition_id", ""))
	if competition_id != "":
		return {"kind": "competition", "id": competition_id}
	var club_id := str(filter.get("club_id", ""))
	if club_id != "":
		return {"kind": "club", "id": club_id}
	var player_id := str(filter.get("player_id", ""))
	if player_id != "":
		return {"kind": "player", "id": player_id}
	return {"kind": "", "id": ""}


static func sync(screen: Object) -> void:
	var save: LeagueSave = null
	if screen.season != null:
		save = screen.season.save
	screen.state.news_unread = NewsQuery.unread_followed_count(save) if save != null else 0
	apply(screen)


static func apply(screen: Object) -> void:
	var panel: Variant = screen.get("panel")
	if panel != null:
		panel.news_unread = int(screen.state.news_unread)
	if screen.get("overlay") != null:
		screen.overlay.queue_redraw()


static func text(count: int) -> String:
	if count <= 0:
		return ""
	if count > CAP:
		return "99+"
	return str(count)
