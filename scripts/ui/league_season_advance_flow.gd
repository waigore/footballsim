class_name LeagueSeasonAdvanceFlow
extends RefCounted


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
	LeagueMarketNotice.clear(screen)
	LeagueNewsFilters.sync(screen)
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


static func continue_day(screen: Object) -> LeagueBusyJob:
	if screen.mode == "interest_news" and screen.season != null:
		LeagueInterestEvent.mark_viewed(screen.season.save,
			screen.season.save.current_date())
	if screen.mode == LeagueScreen.MODE_NEWS_HUB and screen.season != null:
		NewsQuery.mark_followed_viewed(screen.season.save,
			screen.season.save.current_date())
		LeagueInterestEvent.mark_viewed(screen.season.save,
			screen.season.save.current_date())
		LeagueNewsFilters.sync(screen)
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
	LeagueMarketNotice.clear(screen)
	LeagueNewsFilters.sync(screen)
	var result: Dictionary = job.result if job.result is Dictionary else {}
	screen.set_meta("busy_stop_ok", false)
	var stop := str(result.get("stop", ""))
	if bool(result.get("complete", false)) or stop == "podium":
		LeagueDoors.go(screen, screen.MODE_PODIUM)
		screen.state.month = LeagueMonth.state_month(screen.season, screen.state.month)
		screen.refresh()
		return
	if stop == "news":
		if screen.poses.of(LeagueScreen.MODE_NEWS_HUB) != null:
			LeagueNewsDoors.open_hub(screen, {"lens": "following"})
		elif screen.poses.of("interest_news") != null:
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
	screen.pages.land_hub()


static func finish_continue(screen: Object, job: LeagueBusyJob) -> void:
	LeagueMarketNotice.clear(screen)
	LeagueNewsFilters.sync(screen)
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


static func request_watch(screen: Object, watch: Dictionary) -> void:
	if bool(watch.get("short", false)):
		screen.pages.show_report(str(watch["fixture_id"]))
		return
	screen.match_requested.emit(str(watch["home"]), str(watch["away"]), str(watch["fixture_id"]))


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
