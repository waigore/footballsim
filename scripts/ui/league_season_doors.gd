class_name LeagueSeasonDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"cal:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"day:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"fixture:": {"category": "all", "scope": "world", "sim_entry": ["LeagueSeasonWatch.start"], "god_coupled": false},
	"hubinterest": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"hubleague:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"hubscope:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"month:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statsday:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"suggest": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"toggle:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static var ROUTES := {
	LeagueHubFilters.ALL_CHIP: func(screen: Object, rest: String) -> bool:
		if screen.mode != screen.MODE_HUB:
			return false
		LeagueHubFilters.select_league(screen.state, _save(screen), rest)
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
	LeagueHubFilters.SCOPE_CHIP: func(screen: Object, rest: String) -> bool:
		if screen.mode != screen.MODE_HUB:
			return false
		LeagueHubFilters.select_scope(screen.state, _save(screen), rest)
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
	return DoorRoutes.press(ROUTES, screen, id)


static func _save(screen: Object) -> Object:
	var raw: Variant = screen.get("season")
	if not (raw is Object):
		return null
	var held: Variant = (raw as Object).get("save")
	return held if held is Object else null


static func advance_to_date(screen: Object) -> void:
	LeagueSeasonAdvanceFlow.advance_to_date(screen)


static func continue_day(screen: Object) -> LeagueBusyJob:
	return LeagueSeasonAdvanceFlow.continue_day(screen)


static func finish_auto(screen: Object, job: LeagueBusyJob) -> void:
	LeagueSeasonAdvanceFlow.finish_auto(screen, job)


static func _watched_today(season: LeagueSeason) -> Array:
	return LeagueSeasonAdvanceFlow._watched_today(season)


static func _held(pending: Array) -> Dictionary:
	return LeagueSeasonAdvanceFlow._held(pending)


static func seek_interest(screen: Object) -> bool:
	return LeagueSeasonAdvanceFlow.seek_interest(screen)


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
			LeagueSeasonAdvanceFlow.request_watch(screen, watch)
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


static func set_player_interest(screen: Object, player_id: String, star: bool) -> bool:
	if screen.season == null or player_id == "":
		return false
	if not screen.season.set_player_interest(player_id, star):
		return false
	if star:
		screen.state.player_interest_query = ""
	return true
