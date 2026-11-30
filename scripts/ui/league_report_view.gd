class_name LeagueReportView
extends RefCounted


static func build(screen: Object, state: Dictionary) -> Dictionary:
	if not (screen.state.roundup as Array).is_empty():
		return _roundup(screen, state)
	return _card(screen, state)


static func _roundup(screen: Object, state: Dictionary) -> Dictionary:
	var first: Dictionary = screen.state.roundup[0]
	var day := str(first["fixture"]["kickoff"]) if first.has("fixture") else ""
	return {"roundup": screen.state.roundup, "interests": state.get("interests", []),
		"filters": screen.state.report_filter, "market_news": MarketNews.digest(day),
		"day": day, "touch": bool(screen.touch)}


static func _card(screen: Object, state: Dictionary) -> Dictionary:
	var card: Dictionary = screen.state.report
	return {
		"fixture": card.get("fixture", {}), "events": card.get("events", []),
		"highlights": card.get("highlights", []),
		"day": str((card.get("fixture", {}) as Dictionary).get("kickoff", "")),
		"interests": state.get("interests", []), "touch": bool(screen.touch),
		"clip_loading": bool(screen.clip_loading),
	}
