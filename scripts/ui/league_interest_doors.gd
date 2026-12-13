class_name LeagueInterestDoors
extends RefCounted


static func press(screen: Object, id: String) -> bool:
	if id == "interest:news":
		LeagueDoors.go(screen, "interest_news")
		screen.refresh()
		return true
	if id.begins_with("inews:filter:") or id.begins_with("inews:club:"):
		return _news(screen, id)
	return false


static func _news(screen: Object, id: String) -> bool:
	if screen.mode != "interest_news":
		return false
	if id.begins_with("inews:filter:"):
		var group := id.substr("inews:filter:".length())
		screen.set_meta("inews_filter", "" if group == "all" else group)
	else:
		screen.set_meta("inews_club", id.substr("inews:club:".length()))
	screen.refresh()
	return true
