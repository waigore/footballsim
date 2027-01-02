class_name LeagueInterestDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"inews:club:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"inews:filter:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"interest:alert:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"interest:alertreset:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"interest:alerts:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"interest:auto": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"interest:news": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"interest:watchall:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:add:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:alert:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:alertreset:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:alerts:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:auto": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:back": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:league:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:picker": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:picker:close": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:remove:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:search": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:skip": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:start": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:tab:pick": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"setup:tab:selected": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static func press(screen: Object, id: String) -> bool:
	if id.begins_with("setup:"):
		return _setup(screen, id)
	if id == "interest:auto" or id.begins_with("interest:watchall:") \
			or id.begins_with("interest:alerts:") \
			or id.begins_with("interest:alertreset:") or id.begins_with("interest:alert:"):
		return _alerts(screen, id)
	if id == "interest:news":
		return LeagueNewsDoors.open_hub(screen, {"lens": "following"})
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
			LeaguePicker.close(setup)
			screen.refresh()
			return true
		var confirm := LeagueSetupSheet.confirm_of(screen)
		if confirm != null:
			confirm.ask(screen)
		return true
	if id == "setup:picker":
		LeaguePicker.toggle(screen, setup, LeagueSetupView.active_leagues(save).size())
		return true
	if id == "setup:picker:close":
		LeaguePicker.close(setup)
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
		LeaguePicker.close(screen.sheets.setup)
		screen.refresh()
		return true
	if id == "setup:tab:selected":
		screen.sheets.setup.tab = "selected"
		LeaguePicker.close(screen.sheets.setup)
		screen.refresh()
		return true
	if id.begins_with("setup:league:"):
		LeaguePicker.select(screen, screen.sheets.setup, id.substr("setup:league:".length()))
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
	return LeaguePicker.hit(screen, LeagueSetupSheet.sheet_of(screen), p, "setup:")


static func setup_picker_scroll(screen: Object, delta: float) -> void:
	LeaguePicker.scroll(LeagueSetupSheet.sheet_of(screen), delta)


static func setup_picker_key(screen: Object, code: int) -> bool:
	return LeaguePicker.key(screen, LeagueSetupSheet.sheet_of(screen), code)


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
