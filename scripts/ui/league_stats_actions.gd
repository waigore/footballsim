class_name LeagueStatsActions
extends RefCounted


static func press(screen, id: String) -> bool:
	if id.begins_with("statsleague:"):
		screen.state.stats_filter["league"] = id.substr(12)
		screen.refresh()
		return true
	if id.begins_with("statsmonth:"):
		_shift_month(screen, int(id.substr(11)))
		return true
	if id.begins_with("statsstat:"):
		screen.state.stats_filter["stat"] = id.substr(10)
		screen.refresh()
		return true
	if id == "statsteam":
		screen.refresh()
		return true
	return false


static func _shift_month(screen: Object, delta: int) -> void:
	var base := str(screen.state.stats_filter.get("month", ""))
	if base == "":
		var date := str(screen.season.state().get("date", "")) if screen.season != null else ""
		base = date.substr(0, 7)
	if base != "":
		screen.state.stats_filter["month"] = LeagueMonth.shift(base, delta)
	screen.refresh()
