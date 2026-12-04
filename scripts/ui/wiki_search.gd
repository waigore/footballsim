class_name WikiSearch
extends RefCounted


static func right(screen: WikiScreen) -> float:
	if screen.touch:
		return 68.0 + 12.0
	var top: Dictionary = screen.current()
	if WikiInterest.target(top, screen.season) == "":
		return 0.0
	return WikiInterest.W + WikiInterest.GAP + 12.0


static func pick(screen: WikiScreen, hit: Dictionary) -> bool:
	var page := LeagueSearchPick.page_of(hit)
	var id := str(hit.get("id", ""))
	if page == "" or id == "" or not WikiModel.has_page(page, id):
		return false
	screen.push(page, id)
	return true
