class_name LeagueSearchPick
extends RefCounted


const PAGES := {
	EntitySearch.CLUB: WikiModel.TEAM,
	EntitySearch.PLAYER: WikiModel.PLAYER,
	EntitySearch.MANAGER: WikiModel.MANAGER,
	EntitySearch.LEAGUE: WikiModel.LEAGUE,
	EntitySearch.CUP: WikiModel.CUP,
}


static func page_of(hit: Dictionary) -> String:
	return str(PAGES.get(str(hit.get("type", "")), ""))


static func open(screen: LeagueScreen, hit: Dictionary) -> bool:
	var id := str(hit.get("id", ""))
	var page := page_of(hit)
	if page == "" or id == "" or not WikiModel.has_page(page, id):
		return false
	screen.entity_requested.emit(page, id)
	return true
