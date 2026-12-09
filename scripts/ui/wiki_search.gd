class_name WikiSearch
extends RefCounted


static func right(screen: WikiScreen) -> float:
	return lane(screen.current(), screen.season, screen.touch,
		HudLayout.is_compact(screen.design_vp()))


static func lane(top: Dictionary, season: Object, touch: bool, compact: bool) -> float:
	var has := WikiInterest.target(top, season) != ""
	if touch:
		var base := 68.0 + 12.0
		return base + (WikiInterest.width(compact) + WikiInterest.GAP if has else 0.0)
	if not has:
		return 0.0
	return WikiInterest.width(compact) + WikiInterest.GAP + 12.0


static func pick(screen: WikiScreen, hit: Dictionary) -> bool:
	var page := LeagueSearchPick.page_of(hit)
	var id := str(hit.get("id", ""))
	if page == "" or id == "" or not WikiModel.has_page(page, id):
		return false
	screen.push(page, id)
	return true
