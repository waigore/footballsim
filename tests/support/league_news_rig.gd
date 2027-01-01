class_name TestLeagueNewsRig
extends RefCounted


const MODE_HUB := LeagueModes.MODE_HUB
const MODE_NEWS_HUB := LeagueModes.MODE_NEWS_HUB
const MODE_NEWS_ARTICLE := LeagueModes.MODE_NEWS_ARTICLE


static func screen(parent: Node, season: Variant, mode: String) -> Variant:
	var out := LeagueScreen.new()
	parent.add_child(out)
	out.season = season
	out.mode = mode
	return out


static func typed(screen: Variant, code: int, text: String) -> bool:
	return LeagueDoors._typed(screen, code, text)


static func can_back(screen: Variant) -> bool:
	return LeagueDoors.can_back(screen)


static func back(screen: Variant) -> void:
	LeagueDoors.back(screen)

