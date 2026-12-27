class_name LeagueInterestDoors
extends RefCounted


static func press(screen: Object, id: String) -> bool:
	if id.begins_with("setup:"):
		return _setup(screen, id)
	if id == "interest:auto" or id.begins_with("interest:watchall:") \
			or id.begins_with("interest:alerts:") \
			or id.begins_with("interest:alertreset:") or id.begins_with("interest:alert:"):
		return _alerts(screen, id)
	if id == "interest:news":
		LeagueDoors.go(screen, "interest_news")
		screen.refresh()
		return true
	if id.begins_with("inews:filter:") or id.begins_with("inews:club:"):
		return _news(screen, id)
	return false


static func _news(screen: Object, id: String) -> bool:
	if screen.mode != "interest_news":
		return false
	if id.begins_with("inews:filter:"):
		var group := id.substr("inews:filter:".length())
		screen.set_meta("inews_filter", "" if group == "all" else group)
	else:
		screen.set_meta("inews_club", id.substr("inews:club:".length()))
	screen.refresh()
	return true


static func _setup(screen: Object, id: String) -> bool:
	if screen.season == null:
		return false
	var save: LeagueSave = screen.season.save
	var setup: LeagueSetupSheet = screen.sheets.setup
	if id == "setup:back":
		if setup.picker_open:
			setup.picker_open = false
			setup.picker_mark = ""
			screen.refresh()
			return true
		var confirm := LeagueSetupSheet.confirm_of(screen)
		if confirm != null:
			confirm.ask(screen)
		return true
	if id == "setup:picker":
		if LeagueSetupView.active_leagues(save).size() <= 1:
			return true
		setup.picker_open = not setup.picker_open
		setup.picker_mark = setup.league
		screen.refresh()
		return true
	if id == "setup:picker:close":
		setup.picker_open = false
		setup.picker_mark = ""
		screen.refresh()
		return true
	if id == "setup:start" or id == "setup:skip":
		LeagueInterest.set_setup_done(save, true)
		screen.nav.clear()
		screen.state.month = LeagueMonth.state_month(screen.season, screen.state.month)
		screen.mode = LeagueScreen.MODE_HUB
		screen.refresh()
		LeagueSeasonDoors.seek_interest(screen)
		return true
	if id == "setup:auto":
		LeagueInterest.set_auto_advance(save, LeagueInterest.auto_advance(save) != "on")
		screen.refresh()
		return true
	if id == "setup:tab:pick":
		screen.sheets.setup.tab = "pick"
		screen.sheets.setup.picker_open = false
		screen.sheets.setup.picker_mark = ""
		screen.refresh()
		return true
	if id == "setup:tab:selected":
		screen.sheets.setup.tab = "selected"
		screen.sheets.setup.picker_open = false
		screen.sheets.setup.picker_mark = ""
		screen.refresh()
		return true
	if id.begins_with("setup:league:"):
		screen.sheets.setup.league = id.substr("setup:league:".length())
		screen.sheets.setup.picker_open = false
		screen.sheets.setup.picker_mark = ""
		screen.refresh()
		return true
	if id.begins_with("setup:alerts:"):
		var club := id.substr("setup:alerts:".length())
		screen.sheets.setup.alerts = "" if str(screen.sheets.setup.alerts) == club else club
		screen.refresh()
		return true
	if id.begins_with("setup:alertreset:"):
		LeagueInterestAlerts.reset(save, id.substr("setup:alertreset:".length()))
		screen.refresh()
		return true
	if id.begins_with("setup:alert:"):
		return _flip(screen, id, "setup:alert:")
	if id.begins_with("setup:add:"):
		LeagueSeasonDoors.set_interest(screen, id.substr("setup:add:".length()), true)
		screen.refresh()
		return true
	if id.begins_with("setup:remove:"):
		LeagueSeasonDoors.set_interest(screen, id.substr("setup:remove:".length()), false)
		screen.refresh()
		return true
	return id.begins_with("setup:search")


static func _alerts(screen: Object, id: String) -> bool:
	if screen.season == null:
		return false
	if id == "interest:auto":
		LeagueInterest.set_auto_advance(screen.season.save,
			LeagueInterest.auto_advance(screen.season.save) != "on")
		screen.refresh()
		return true
	if id.begins_with("interest:watchall:"):
		LeagueInterest.set_club_watch(screen.season.save,
			id.substr("interest:watchall:".length()), true)
		screen.refresh()
		return true
	if id.begins_with("interest:alerts:"):
		var club := id.substr("interest:alerts:".length())
		screen.sheets.interest.alerts = "" if str(screen.sheets.interest.alerts) == club else club
		screen.refresh()
		return true
	if id.begins_with("interest:alertreset:"):
		LeagueInterestAlerts.reset(screen.season.save,
			id.substr("interest:alertreset:".length()))
		screen.refresh()
		return true
	if id.begins_with("interest:alert:"):
		return _flip(screen, id, "interest:alert:")
	return false


static func setup_picker_hit(screen: Object, p: Vector2) -> String:
	var setup := LeagueSetupSheet.sheet_of(screen)
	var list: FloorList = setup.strip.pick_list() if setup != null else null
	if list == null:
		return ""
	var body = screen.body
	var content: Vector2 = p if body == null else p + Vector2(body.hscroll, body.scroll)
	if list.owns(content):
		var index := list.row_at(content)
		if index >= 0 and list.is_selectable(index):
			return "setup:league:" + list.option_at(index)
		return ""
	var hit: String = screen.body.hit(p) if screen.body != null else ""
	if hit == "setup:picker" or hit.begins_with("setup:tab:"):
		return hit
	return "setup:picker:close"


static func setup_picker_scroll(screen: Object, delta: float) -> void:
	var setup := LeagueSetupSheet.sheet_of(screen)
	var list: FloorList = setup.strip.pick_list() if setup != null else null
	if list != null:
		list.scroll_by(delta)


static func setup_picker_key(screen: Object, code: int) -> bool:
	var setup := LeagueSetupSheet.sheet_of(screen)
	if setup == null:
		return false
	if code == KEY_ESCAPE or code == KEY_BACKSPACE:
		setup.picker_open = false
		setup.picker_mark = ""
		screen.refresh()
		return true
	var list: FloorList = setup.strip.pick_list() if setup.strip != null else null
	if list == null:
		return false
	match code:
		KEY_UP, KEY_W:
			list.move_mark(-1)
			setup.picker_mark = list.option_at(list.mark)
			screen.refresh()
		KEY_DOWN, KEY_S:
			list.move_mark(1)
			setup.picker_mark = list.option_at(list.mark)
			screen.refresh()
		KEY_HOME:
			list.mark_first()
			setup.picker_mark = list.option_at(list.mark)
			screen.refresh()
		KEY_END:
			list.mark_last()
			setup.picker_mark = list.option_at(list.mark)
			screen.refresh()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if list.is_selectable(list.mark):
				setup.league = list.option_at(list.mark)
			setup.picker_open = false
			setup.picker_mark = ""
			screen.refresh()
		_:
			return false
	return true


static func _flip(screen: Object, id: String, prefix: String) -> bool:
	var rest := id.substr(prefix.length())
	var cut := rest.rfind(":")
	if cut <= 0:
		return true
	var club := rest.substr(0, cut)
	var category := LeagueInterestAlerts.category(rest.substr(cut + 1))
	if category.is_empty() or screen.season == null:
		return true
	var mask := LeagueInterestAlerts.mask_for(screen.season.save, club)
	LeagueInterestAlerts.set_mask(screen.season.save, club,
		LeagueInterestAlerts.flip(mask, int(category["bit"])))
	screen.refresh()
	return true
