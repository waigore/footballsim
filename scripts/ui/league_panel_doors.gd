class_name LeaguePanelDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"interest:add:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"interest:remove:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"nav:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"panel": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"panel:close": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"pint:add:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"pint:page:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"pint:remove:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"stats:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"stats:podium": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"stats:reports": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"tbl:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static var ROUTES := {
	"panel": func(screen: Object, _rest: String) -> bool:
		LeagueNewsBadge.sync(screen)
		screen.panel.open()
		screen.overlay.queue_redraw()
		return true,
	"panel:close": func(screen: Object, _rest: String) -> bool:
		screen.panel.close()
		screen.overlay.queue_redraw()
		return true,
	"nav:": func(screen: Object, rest: String) -> bool:
		nav(screen, rest)
		return true,
	"stats:": func(screen: Object, rest: String) -> bool:
		stats(screen, "stats:" + rest)
		return true,
	"tbl:": func(screen: Object, rest: String) -> bool:
		var full := "tbl:" + rest
		if screen.season != null and screen.sheets.book.table.press(full, screen.season.save):
			screen.refresh()
		return true,
	"interest:add:": _interest.bind(true),
	"interest:remove:": _interest.bind(false),
	"pint:add:": _player_interest.bind(true),
	"pint:remove:": _player_interest.bind(false),
	"pint:page:": _player_page,
}


static func press(screen: Object, id: String) -> bool:
	return DoorRoutes.press(ROUTES, screen, id)


static func _player_interest(screen: Object, player_id: String, star: bool) -> bool:
	if LeagueSeasonDoors.set_player_interest(screen, player_id, star):
		LeagueNewsBadge.sync(screen)
		screen.refresh()
	return true


static func _player_page(screen: Object, step: String) -> bool:
	var page := int(screen.state.player_interest_page)
	if step == "prev":
		page = maxi(page - 1, 0)
	elif step == "next":
		page += 1
	screen.state.player_interest_page = page
	screen.refresh()
	return true


static func _interest(screen: Object, club_id: String, follow: bool) -> bool:
	if LeagueSeasonDoors.set_interest(screen, club_id, follow):
		LeagueNewsBadge.sync(screen)
		screen.refresh()
	return true


static func nav(screen, pose: String) -> void:
	screen.panel.close()
	if LeagueCupDoors.nav(screen, pose):
		return
	if pose == "system":
		LeagueSystemActions.open(screen)
		return
	if pose == "news" or pose == "news_hub":
		LeagueNewsDoors.open_hub(screen, {})
		return
	if pose == "interest":
		screen.state.interest_query = ""
		LeagueDoors.go(screen, LeagueScreen.MODE_INTEREST)
	elif pose == "player_interest":
		screen.state.player_interest_query = ""
		screen.state.player_interest_page = 0
		LeagueDoors.go(screen, LeagueScreen.MODE_PLAYER_INTEREST)
	elif pose == "fixtures":
		LeagueDoors.go(screen, LeagueScreen.MODE_HUB)
	elif pose == "pulse":
		LeagueDoors.go(screen, LeagueScreen.MODE_PULSE)
	elif pose == "europe":
		LeagueEuropeActions.open(screen)
		return
	elif pose == "conmebol":
		LeagueConmebolActions.open(screen)
		return
	elif pose == "afc":
		LeagueAfcActions.open(screen)
		return
	elif pose == "table":
		LeagueDoors.go(screen, LeagueScreen.MODE_TABLE)
		attach_table(screen)
	elif pose == "calendar":
		LeagueDoors.go(screen, LeagueScreen.MODE_CALENDAR)
		LeagueCalendar.open(screen)
		return
	elif pose == "stats":
		LeagueDoors.go(screen, LeagueScreen.MODE_STATS)
	elif pose == "transfers":
		LeagueDoors.go(screen, LeagueScreen.MODE_TRANSFERS)
	elif pose == "jobs":
		LeagueDoors.go(screen, LeagueScreen.MODE_JOBS)
	screen.refresh()


static func stats(screen, id: String) -> void:
	if id == "stats:reports":
		LeagueDoors.go(screen, LeagueScreen.MODE_STATS)
	elif id == "stats:podium":
		LeagueDoors.go(screen, LeagueScreen.MODE_PODIUM)
	screen.refresh()


static func attach_table(screen) -> void:
	screen.sheets.book.table.attach(screen.season.save if screen.season != null else null)
