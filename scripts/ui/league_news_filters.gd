class_name LeagueNewsFilters
extends RefCounted


const LENSES := ["world", "following"]
const CATEGORIES := ["", "transfers", "competitions", "managers", "players"]
const DEFAULT := {"lens": "world", "category": "", "competition_id": "", "club_id": "",
	"player_id": "", "pick": "", "query": ""}


static func reset(state: LeagueUiState) -> void:
	state.news_filter = DEFAULT.duplicate(true)


static func filter_of(state: LeagueUiState) -> Dictionary:
	if not (state.news_filter is Dictionary) or (state.news_filter as Dictionary).is_empty():
		reset(state)
	return state.news_filter


static func has_entity(filter: Dictionary) -> bool:
	return str(filter.get("competition_id", "")) != "" or str(filter.get("club_id", "")) != "" \
		or str(filter.get("player_id", "")) != ""
