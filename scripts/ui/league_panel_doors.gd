class_name LeaguePanelDoors
extends RefCounted


static func press(screen: Object, id: String) -> bool:
	if id == "panel":
		screen.panel.open()
		screen.overlay.queue_redraw()
		return true
	if id == "panel:close":
		screen.panel.close()
		screen.overlay.queue_redraw()
		return true
	if id.begins_with("nav:"):
		nav(screen, id.substr(4))
		return true
	if id.begins_with("stats:"):
		stats(screen, id)
		return true
	if id.begins_with("tbl:"):
		if screen.season != null and screen.sheets.book.table.press(id, screen.season.save):
			screen.refresh()
		return true
	if id.begins_with("interest:add:"):
		return _interest(screen, id.substr(13), true)
	if id.begins_with("interest:remove:"):
		return _interest(screen, id.substr(16), false)
	if id.begins_with("pint:add:"):
		return _player_interest(screen, id.substr(9), true)
	if id.begins_with("pint:remove:"):
		return _player_interest(screen, id.substr(12), false)
	if id.begins_with("pint:page:"):
		return _player_page(screen, id.substr(10))
	return false


static func _player_interest(screen: Object, player_id: String, star: bool) -> bool:
	if LeagueSeasonDoors.set_player_interest(screen, player_id, star):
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
		screen.refresh()
	return true


static func nav(screen, pose: String) -> void:
	screen.panel.close()
	if screen.mode == LeagueScreen.MODE_INTEREST_NEWS and screen.season != null:
		LeagueInterestEvent.mark_viewed(screen.season.save,
			screen.season.save.current_date())
	if LeagueCupDoors.nav(screen, pose):
		return
	if pose == "system":
		LeagueSystemActions.open(screen)
		return
	if pose == "interest":
		screen.state.interest_query = ""
		LeagueDoors.go(screen, LeagueScreen.MODE_INTEREST)
	elif pose == "interest_news":
		LeagueDoors.go(screen, LeagueScreen.MODE_INTEREST_NEWS)
	elif pose == "player_interest":
		screen.state.player_interest_query = ""
		screen.state.player_interest_page = 0
		LeagueDoors.go(screen, LeagueScreen.MODE_PLAYER_INTEREST)
	elif pose == "fixtures":
		LeagueDoors.go(screen, LeagueScreen.MODE_HUB)
	elif pose == "europe":
		LeagueEuropeActions.open(screen)
		return
	elif pose == "conmebol":
		LeagueConmebolActions.open(screen)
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
