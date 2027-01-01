class_name WikiDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"attrs:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"back": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"bar:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"close": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"crumb:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"dev_examples:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"dev_view:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"ffp_clear:": {"category": "god", "scope": "world", "sim_entry": ["MarketFFPSanctions.clear_pending"], "god_coupled": false},
	"interest:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"jump:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"marquee:": {"category": "manager", "scope": "club", "sim_entry": ["MarketSalaryCap.pin"], "god_coupled": false},
	"news": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"page:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"promote:": {"category": "manager", "scope": "player_club", "sim_entry": ["AcademyPromotion.promote"], "god_coupled": true},
	"pstar:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"radar:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"radar_pick:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"release:": {"category": "manager", "scope": "player_club", "sim_entry": ["MarketRepairRelease.release"], "god_coupled": false},
	"relist:": {"category": "manager", "scope": "player_club", "sim_entry": ["MarketRepair.relist"], "god_coupled": false},
	"squadcols:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"squadpick:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"stathub:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"statscope:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"tab:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"unlist:": {"category": "manager", "scope": "player_club", "sim_entry": ["MarketRepair.shed"], "god_coupled": false},
	"wikisort:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static var ROUTES := {
	"news": func(screen: Object, _rest: String) -> bool:
		return news(screen),
	"back": func(screen: Object, _rest: String) -> bool:
		screen.back()
		return true,
	"close": func(screen: Object, _rest: String) -> bool:
		screen.close()
		return true,
	"ffp_clear:": func(screen: Object, rest: String) -> bool:
		ask_clear(screen, rest)
		return true,
	"attrs:": func(screen: Object, rest: String) -> bool:
		screen.sync.set_attr_view(rest)
		return true,
	"radar:": func(screen: Object, rest: String) -> bool:
		return screen.sync.set_radar(rest),
	"radar_pick:": func(screen: Object, rest: String) -> bool:
		if screen.radar_picker == null:
			return false
		return screen.radar_picker.press(screen, rest),
	"bar:": func(screen: Object, rest: String) -> bool:
		return screen.sync.set_bar(rest),
	"statscope:": func(screen: Object, rest: String) -> bool:
		return WikiStatBlock.set_scope(screen, rest),
	"stathub:": func(screen: Object, rest: String) -> bool:
		return WikiStatBlock.request_hub(screen, rest),
	"dev_view:": func(screen: Object, rest: String) -> bool:
		screen.sync.set_dev_view(rest)
		return true,
	"dev_examples:": func(screen: Object, rest: String) -> bool:
		return dev_examples(screen, rest),
	"promote:": func(screen: Object, rest: String) -> bool:
		ask_promote(screen, rest)
		return true,
	"crumb:": func(screen: Object, rest: String) -> bool:
		screen.state.truncate_to(int(rest))
		return true,
	"interest:": func(screen: Object, rest: String) -> bool:
		screen.interest_toggled.emit(rest)
		return true,
	"pstar:": func(screen: Object, rest: String) -> bool:
		screen.player_interest_toggled.emit(rest)
		return true,
	"unlist:": func(screen: Object, rest: String) -> bool:
		unlist(screen, rest)
		return true,
	"relist:": func(screen: Object, rest: String) -> bool:
		relist(screen, rest)
		return true,
	"release:": func(screen: Object, rest: String) -> bool:
		release(screen, rest)
		return true,
	"marquee:": func(screen: Object, rest: String) -> bool:
		marquee(screen, rest)
		return true,
	"page:": func(screen: Object, rest: String) -> bool:
		return push_page(screen, rest),
	"squadpick:": func(screen: Object, rest: String) -> bool:
		return picker(screen, rest),
	"squadcols:": func(screen: Object, rest: String) -> bool:
		return open_picker(screen, rest),
	"tab:": func(screen: Object, rest: String) -> bool:
		return screen.sync.set_tab(rest),
	"jump:": func(screen: Object, rest: String) -> bool:
		return jump(screen, rest),
	"wikisort:": func(screen: Object, rest: String) -> bool:
		return screen.sync.set_table_sort(rest),
}


static func news(screen: Object) -> bool:
	if not bool(screen.get("news_available")):
		return false
	var top: Dictionary = screen.current()
	var page := str(top.get("page", ""))
	var id := str(top.get("id", ""))
	var kind := ""
	if page == WikiModel.TEAM:
		kind = "club"
	elif page == WikiModel.PLAYER:
		kind = "player"
	elif page == WikiModel.LEAGUE or page == WikiModel.CUP:
		kind = "competition"
		if page == WikiModel.LEAGUE and id == "":
			id = PLCompetitions.default_id()
	if kind == "" or id == "":
		return false
	screen.news_requested.emit(kind, id)
	return true


static func press(screen: Object, id: String) -> bool:
	if id == "" or screen == null:
		return false
	if _intercept(screen, id):
		return true
	return DoorRoutes.press(ROUTES, screen, id)


static func _intercept(screen: Object, id: String) -> bool:
	if WikiScreenFlows.is_open(screen, WikiScreenFlows.DEV_EXAMPLES):
		return not id.begins_with("dev_examples:")
	if WikiScreenFlows.is_open(screen, WikiScreenFlows.RADAR_PICKER):
		return not id.begins_with("radar_pick:")
	if WikiScreenFlows.is_open(screen, WikiScreenFlows.PROMOTE):
		answer_promote(screen, id)
		return true
	if WikiScreenFlows.is_open(screen, WikiScreenFlows.FFP_CLEAR):
		answer_clear(screen, id)
		return true
	return screen.interest.click(id)


static func dev_examples(screen: Object, rest: String) -> bool:
	var sheet = screen.get("dev_examples")
	if sheet == null:
		return false
	if rest == "open":
		return sheet.open(screen)
	if rest == "close" or rest == "outside":
		sheet.close()
		return true
	return false


static func open_picker(screen: Object, rest: String) -> bool:
	if rest != "open":
		return false
	var flow = screen.get("picker")
	if flow == null:
		return false
	flow.open(screen)
	screen.queue_redraw()
	return true


static func picker(screen: Object, rest: String) -> bool:
	if rest == "":
		return false
	var flow = screen.get("picker")
	if flow == null:
		return false
	if rest == "close" or rest == "outside":
		flow.close()
		screen.queue_redraw()
		return true
	if rest.begins_with("preset:"):
		flow.press_preset(screen, rest.substr(7))
		return true
	if rest.begins_with("col:"):
		flow.press_column(screen, rest.substr(4))
		return true
	return false


static func jump(screen: Object, rest: String) -> bool:
	if rest == "":
		return false
	var flow = screen.get("jump")
	if flow == null:
		return false
	if rest == "open":
		if not flow.open(screen):
			return false
		screen.queue_redraw()
		return true
	if rest == "close" or rest == "outside":
		flow.close(screen)
		return true
	if rest.is_valid_int():
		return flow.jump_to(screen, int(rest))
	return false


static func push_page(screen: Object, rest: String) -> bool:
	var cut := rest.find(":")
	if cut < 0:
		return false
	screen.push(rest.substr(0, cut), rest.substr(cut + 1))
	return true


static func ask_promote(screen: Object, player_id: String) -> void:
	var flow = screen.get("promote")
	if player_id == "" or flow == null:
		return
	flow.ask(player_id)


static func answer_promote(screen: Object, id: String) -> void:
	var flow = screen.get("promote")
	if flow == null:
		return
	match id:
		"promote_yes":
			flow.answer(screen)
		"promote_no":
			flow.cancel(screen)


static func ask_clear(screen: Object, club_id: String) -> void:
	if club_id == "" or screen.ffp_clear == null:
		return
	var season := 0
	if LeagueSave.current != null:
		season = LeagueSave.current.season_index()
	screen.ffp_clear.ask(club_id, season + 1)


static func answer_clear(screen: Object, id: String) -> void:
	match id:
		"ffp_clear_yes":
			screen.ffp_clear.answer(screen)
		"ffp_clear_no":
			screen.ffp_clear.cancel(screen)


static func unlist(screen: Object, tail: String) -> void:
	if tail == "" or not MarketRegistration.available():
		return
	var parts := tail.split(":", true, 1)
	var player_id := str(parts[0])
	var competition_id := str(parts[1]) if parts.size() > 1 else ""
	var player := MarketRegistration.player_of(player_id)
	var club_id := str(player.get("club_id", ""))
	if competition_id == "":
		competition_id = PLRepository.competition_of(club_id)
	var out := MarketRepair.shed(club_id, player_id, competition_id, today())
	if bool(out.get("ok", false)):
		screen.state.changed.emit("page")


static func relist(screen: Object, tail: String) -> void:
	if tail == "" or not MarketRegistration.available():
		return
	var parts := tail.split(":", true, 1)
	var player_id := str(parts[0])
	var competition_id := str(parts[1]) if parts.size() > 1 else ""
	var player := MarketRegistration.player_of(player_id)
	var club_id := str(player.get("club_id", ""))
	if club_id == "":
		return
	if competition_id == "":
		competition_id = PLRepository.competition_of(club_id)
	if MarketRepair.relist(club_id, competition_id, today()) > 0:
		screen.state.changed.emit("page")


static func release(screen: Object, player_id: String) -> void:
	if player_id == "" or not MarketRegistration.available():
		return
	var player := MarketRegistration.player_of(player_id)
	var club_id := str(player.get("club_id", ""))
	if club_id == "":
		return
	var competition_id := PLRepository.competition_of(club_id)
	var out := MarketRepairRelease.release(club_id, player_id, competition_id, today())
	if bool(out.get("ok", false)):
		screen.state.changed.emit("page")


static func marquee(screen: Object, tail: String) -> void:
	var parts := tail.split(":", true, 1)
	if parts.size() < 2 or str(parts[1]) == "":
		return
	if MarketSalaryCap.pin(str(parts[0]), str(parts[1])):
		screen.state.changed.emit("page")


static func today() -> String:
	if LeagueSave.current != null:
		return LeagueSave.current.current_date()
	return ""
