class_name LeagueSeasonDoors
extends RefCounted


static var ROUTES := {
	LeagueHubFilters.ALL_CHIP: func(screen: Object, rest: String) -> bool:
		if screen.mode != screen.MODE_HUB:
			return false
		var filter: Dictionary = screen.state.hub_filter
		filter["league"] = "" if str(filter.get("league", "")) == rest else rest
		screen.state.hub_scroll = 0.0
		screen.refresh()
		return true,
	LeagueHubFilters.INTEREST_CHIP: func(screen: Object, _rest: String) -> bool:
		if screen.mode != screen.MODE_HUB:
			return false
		var current: Dictionary = screen.state.hub_filter
		current["interest"] = not bool(current.get("interest", false))
		screen.state.hub_scroll = 0.0
		screen.refresh()
		return true,
	"toggle:": func(screen: Object, rest: String) -> bool:
		toggle_fixture(screen, rest)
		screen.refresh()
		return true,
	"fixture:": func(screen: Object, rest: String) -> bool:
		press_fixture(screen, rest)
		return true,
	"day:": func(screen: Object, rest: String) -> bool:
		screen.state.advance_notice = ""
		LeagueCalendar.pick(screen, rest)
		return true,
	"cal:": func(screen: Object, rest: String) -> bool:
		screen.state.advance_notice = ""
		LeagueCalendar.set_filter(screen, rest)
		return true,
	"month:": func(screen: Object, rest: String) -> bool:
		screen.state.advance_notice = ""
		LeagueCalendar.shift(screen, int(rest))
		return true,
	"statsday:": func(screen: Object, rest: String) -> bool:
		open_day(screen, rest)
		screen.refresh()
		return true,
	"suggest": func(screen: Object, _rest: String) -> bool:
		if screen.season == null:
			return false
		var outcome: Dictionary = LeaguePlanner.arm(screen.season)
		var ids: Array = outcome.get("ids", [])
		var armed := int(outcome.get("armed", 0))
		screen.set_meta("suggest_date", str(screen.season.save.current_date()))
		screen.set_meta("suggest_notice",
			("%d WATCHES SUGGESTED · CONTINUE OPENS THE NEXT WATCH" % ids.size())
			if armed > 0 else "ALL TOP PICKS ALREADY ON WATCH")
		screen.refresh()
		return true,
}


static func press(screen: Object, id: String) -> bool:
	if ROUTES.has(id):
		return bool((ROUTES[id] as Callable).call(screen, ""))
	for token in ROUTES:
		var key := str(token)
		if key.ends_with(":") and id.begins_with(key):
			return bool((ROUTES[token] as Callable).call(screen, id.substr(key.length())))
	return false


static func advance_to_date(screen: Object) -> void:
	if screen.season == null or screen.season.save == null or screen.season.finishing:
		screen.refresh()
		return
	var target := str(screen.state.day)
	var current := str(screen.season.save.current_date())
	if target == "" or current == "" or target <= current:
		screen.refresh()
		return
	screen.state.advance_target = target
	LeagueBusy.next(screen, LeagueBusy.ADVANCE, func() -> LeagueBusyJob:
		screen.set("busy_finish",
			func(finished: LeagueBusyJob) -> void: finish_advance(screen, finished, current))
		return LeagueSeasonAdvance.to_date(screen.season, target))


static func finish_advance(screen: Object, job: LeagueBusyJob, from: String = "") -> void:
	var target := str(screen.state.advance_target)
	screen.state.advance_target = ""
	var result: Dictionary = job.result if job.result is Dictionary else {}
	if bool(result.get("complete", false)):
		LeagueDoors.go(screen, screen.MODE_PODIUM)
		screen.state.month = LeagueMonth.state_month(screen.season, screen.state.month)
		screen.refresh()
		return
	var end := str(result.get("date", target))
	var stopped := bool(result.get("stopped", false))
	LeagueCalendar.open(screen)
	if stopped:
		screen.state.advance_notice = "STOPPED AT %s" % FixtureCalendar.day_label(end)
	else:
		screen.state.advance_notice = "ADVANCED TO %s" % FixtureCalendar.day_label(target)
	var played: Array = settled_between(screen.season, from, end)
	if not played.is_empty():
		screen.pages.show_roundup(played)
		return
	screen.refresh()


static func settled_between(season: LeagueSeason, from: String, end: String) -> Array:
	var out: Array = []
	if season == null or from == "" or end == "" or end <= from:
		return out
	var date := from
	var guard := 0
	while date < end and guard < 400:
		for fx in season.record.fixtures.on(date):
			if str(fx["status"]) == "played":
				out.append(season.report(str(fx["id"])))
		date = FixtureCalendar.add_days(date, 1)
		guard += 1
	return out


static func continue_day(screen) -> LeagueBusyJob:
	if screen.mode == "interest_news" and screen.season != null:
		LeagueInterestEvent.mark_viewed(screen.season.save,
			screen.season.save.current_date())
	if screen.season == null or screen.season.finishing:
		screen.refresh()
		return null
	if LeagueInterest.active(screen.season.save):
		return continue_auto(screen)
	if screen.mode == screen.MODE_REPORT:
		leave_results(screen)
		return null
	var job: LeagueBusyJob = LeagueSeasonAdvance.begin(screen.season)
	if job == null:
		screen.refresh()
		return null
	screen.set("busy_finish", func(finished: LeagueBusyJob) -> void: finish_continue(screen, finished))
	return job


static func continue_auto(screen: Object) -> LeagueBusyJob:
	screen.state.advance_notice = ""
	if screen.mode == screen.MODE_HUB:
		var played := _watched_today(screen.season)
		if not played.is_empty():
			screen.pages.show_roundup(played)
			return null
	screen.set_meta("busy_stop_ok", true)
	var job: LeagueBusyJob = LeagueSeasonAdvance.auto(screen.season, true)
	if job == null:
		screen.set_meta("busy_stop_ok", false)
		screen.refresh()
		return null
	screen.set("busy_finish", func(finished: LeagueBusyJob) -> void: finish_auto(screen, finished))
	return job


static func _watched_today(season: LeagueSeason) -> Array:
	var out: Array = []
	if season == null or season.save == null:
		return out
	for fx in season.record.fixtures.on(season.save.current_date()):
		if int((fx as Dictionary).get("watched", 0)) != 1:
			continue
		if str((fx as Dictionary).get("status", "")) != "played":
			return []
		out.append(season.report(str(fx["id"])))
	return out


static func finish_auto(screen: Object, job: LeagueBusyJob) -> void:
	var result: Dictionary = job.result if job.result is Dictionary else {}
	screen.set_meta("busy_stop_ok", false)
	var stop := str(result.get("stop", ""))
	if bool(result.get("complete", false)) or stop == "podium":
		LeagueDoors.go(screen, screen.MODE_PODIUM)
		screen.state.month = LeagueMonth.state_month(screen.season, screen.state.month)
		screen.refresh()
		return
	if stop == "news":
		if screen.poses.of("interest_news") != null:
			LeagueDoors.go(screen, "interest_news")
		screen.state.month = LeagueMonth.state_month(screen.season, screen.state.month)
		screen.refresh()
		return
	var pending: Array = result.get("pending", [])
	if not pending.is_empty() and bool(result.get("play", false)):
		var watch: Dictionary = screen.season.start_watch(str(_held(pending)["id"]))
		if not watch.is_empty():
			request_watch(screen, watch)
			return
	if stop == "stopped":
		var landed := str(result.get("end", result.get("date", "")))
		screen.state.advance_notice = "STOPPED AT %s" % FixtureCalendar.day_label(landed)
	screen.state.month = LeagueMonth.state_month(screen.season, screen.state.month)
	screen.refresh()


static func finish_continue(screen: Object, job: LeagueBusyJob) -> void:
	var result: Dictionary = job.result if job.result is Dictionary else {}
	var played: Array = result.get("played", [])
	if str(result.get("status", "")) == "complete" or bool(result.get("complete", false)):
		LeagueDoors.go(screen, screen.MODE_PODIUM)
		screen.state.month = LeagueMonth.state_month(screen.season, screen.state.month)
		screen.refresh()
		return
	var pending: Array = result.get("pending", [])
	if not pending.is_empty():
		var watch: Dictionary = screen.season.start_watch(str(_held(pending)["id"]))
		if not watch.is_empty():
			request_watch(screen, watch)
			return
	if not played.is_empty():
		screen.pages.show_roundup(played)
		return
	screen.state.month = LeagueMonth.state_month(screen.season, screen.state.month)
	screen.refresh()


static func _held(pending: Array) -> Dictionary:
	for fx in pending:
		if int((fx as Dictionary).get("watched", 0)) == 1:
			return fx
	return pending[0]


static func leave_results(screen: LeagueScreen) -> void:
	var entry: Dictionary = screen.nav.pop()
	if entry.is_empty():
		screen.mode = screen.MODE_HUB
	else:
		LeagueNavStack.restore(screen, entry)
	if screen.season != null:


		screen.state.month = LeagueMonth.state_month(screen.season, screen.state.month)
	screen.refresh()


static func request_watch(screen, watch: Dictionary) -> void:
	if bool(watch.get("short", false)):
		screen.pages.show_report(str(watch["fixture_id"]))
		return
	screen.match_requested.emit(str(watch["home"]), str(watch["away"]), str(watch["fixture_id"]))


static func toggle_fixture(screen, fixture_id: String) -> void:
	if screen.season == null:
		return
	if screen.season.finishing and fixture_id == screen.season.watching_fixture:
		resume_watch(screen, fixture_id)
		return
	var fx: Dictionary = screen.season.record.fixtures.one(fixture_id)
	if fx.is_empty() or str(fx["status"]) == "played":
		return
	if int(fx["watched"]) == 1:
		var sides := followed_sides(screen.season, fx)
		var input = screen.get("input")
		var confirm: LeagueWatchConfirm = null
		if input != null:
			confirm = input.watch_confirm as LeagueWatchConfirm
		if not sides.is_empty() and confirm != null:
			confirm.ask(screen, fx, sides)
			return
		screen.season.set_watch(fixture_id, false)
		return
	screen.season.set_watch(fixture_id, true)


static func followed_sides(season: LeagueSeason, fx: Dictionary) -> Array:
	var out: Array = []
	if season == null or season.save == null:
		return out
	var sides := [["home", "home_abbr", "home_name"], ["away", "away_abbr", "away_name"]]
	for pair in sides:
		var cid := str(fx.get(str(pair[0]) + "_club_id", ""))
		if cid == "" or not LeagueInterest.follows(season.save, cid):
			continue
		out.append({"id": cid, "abbr": str(fx.get(str(pair[1]), "")),
			"name": str(fx.get(str(pair[2]), "")),
			"watch": LeagueInterest.watch_pref(season.save, cid)})
	return out


static func resume_watch(screen: Object, fixture_id: String) -> void:
	if screen.season == null or not screen.season.finishing:
		return
	if fixture_id != screen.season.watching_fixture:
		return
	if screen.body != null and screen.body.host != null and screen.body.host.watch != null:
		screen.body.host.watch.resume()


static func press_fixture(screen, fixture_id: String) -> void:
	if screen.season == null:
		return
	var fx: Dictionary = screen.season.record.fixtures.one(fixture_id)
	if fx.is_empty():
		return
	if str(fx["status"]) == "played":
		screen.pages.show_report(fixture_id)
	elif screen.season.finishing and fixture_id == screen.season.watching_fixture:
		resume_watch(screen, fixture_id)
	elif int(fx["watched"]) == 1:
		var watch: Dictionary = screen.season.start_watch(fixture_id)
		if not watch.is_empty():
			request_watch(screen, watch)
	else:
		toggle_fixture(screen, fixture_id)


static func open_day(screen, date: String) -> void:
	if screen.season == null:
		return
	var rows: Array = []
	for fx in screen.season.record.fixtures.on(date):
		if str(fx["status"]) == "played":
			rows.append(screen.season.report(str(fx["id"])))
	LeagueDoors.go(screen, screen.MODE_REPORT)
	screen.state.roundup = rows
	LeagueReportActions.reset(screen)
	screen.state.report = {}
	screen.state.report_back = screen.MODE_STATS


static func set_interest(screen, club_id: String, follow: bool) -> bool:
	if screen.season == null or club_id == "":
		return false
	if not screen.season.set_interest(club_id, follow):
		return false
	if follow:
		screen.state.interest_query = ""
	return true


static func seek_interest(screen: Object) -> bool:
	if screen == null or screen.season == null or screen.season.save == null:
		return false
	if screen.season.finishing or LeagueBusy.busy(screen):
		return false
	var save: LeagueSave = screen.season.save
	if not LeagueInterest.active(save):
		return false
	var date := str(save.current_date())
	if not LeagueInterestEvent.unviewed(save, date).is_empty():
		return false
	if not LeagueSeasonAdvance._attention(screen.season, date).is_empty():
		return false
	return LeagueBusy.next(screen, LeagueBusy.CONTINUE,
		func() -> LeagueBusyJob: return continue_day(screen))


static func set_player_interest(screen: Object, player_id: String, star: bool) -> bool:
	if screen.season == null or player_id == "":
		return false
	if not screen.season.set_player_interest(player_id, star):
		return false
	if star:
		screen.state.player_interest_query = ""
	return true
