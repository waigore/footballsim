class_name LeagueCalendar
extends RefCounted


static func open(screen) -> void:
	screen.state.days_cache = {}
	var season = screen.season
	if season != null:
		for fx in season.record.fixtures.all():
			if not _keep(screen, fx):
				continue
			var date: String = str(fx["kickoff"])
			if not screen.state.days_cache.has(date):
				screen.state.days_cache[date] = {"n": 0, "played": 0, "by_league": {}}
			var info: Dictionary = screen.state.days_cache[date]
			info["n"] = int(info["n"]) + 1
			var cid := str(fx.get("competition_id", ""))
			if not (info["by_league"] as Dictionary).has(cid):
				info["by_league"][cid] = {"n": 0, "played": 0}
			var mine: Dictionary = info["by_league"][cid]
			mine["n"] = int(mine["n"]) + 1
			if str(fx["status"]) == "played":
				info["played"] = int(info["played"]) + 1
				mine["played"] = int(mine["played"]) + 1
		screen.state.month = LeagueMonth.state_month(season, screen.state.month)
	var chosen: String = str(screen.state.month) + "-01"
	if season != null:
		var current: String = str(season.state().get("date", ""))
		if current.begins_with(screen.state.month):
			chosen = current
		else:
			var keys: Array = screen.state.days_cache.keys()
			keys.sort()
			for date in keys:
				if str(date).begins_with(screen.state.month):
					chosen = str(date)
					break
	pick(screen, chosen)


static func set_filter(screen: Object, competition_id: String) -> void:
	if str(screen.state.calendar_filter) == competition_id:
		return
	screen.state.calendar_filter = competition_id
	open(screen)


static func _keep(screen: Object, fx: Dictionary) -> bool:
	var filter := str(screen.state.calendar_filter)
	if filter == Friendlies.FILTER:
		return Friendlies.fixture_is_friendly(fx)
	return filter == "" or str(fx.get("competition_id", "")) == filter


static func shift(screen, delta: int) -> void:
	screen.state.month = LeagueMonth.shift(screen.state.month, delta)
	var keys: Array = screen.state.days_cache.keys()
	keys.sort()
	var chosen: String = str(screen.state.month) + "-01"
	for date in keys:
		if str(date).begins_with(screen.state.month):
			chosen = str(date)
			break
	pick(screen, chosen)


static func pick(screen, date: String) -> void:
	screen.state.day = date
	screen.state.day_fixtures = []
	if screen.season != null:
		for fx in screen.season.record.fixtures.on(date):
			if not _keep(screen, fx):
				continue
			if str(fx["status"]) == "played":
				fx["events"] = screen.season.record.report.events(str(fx["id"]))
			screen.state.day_fixtures.append(fx)
	screen.refresh()
