class_name WikiDoors
extends RefCounted


static func press(screen: Object, id: String) -> bool:
	if id == "":
		return false
	var promote_flow = screen.get("promote")
	if promote_flow != null and promote_flow.is_open():
		answer_promote(screen, id)
		return true
	if screen.ffp_clear != null and screen.ffp_clear.is_open():
		answer_clear(screen, id)
		return true
	if screen.interest.click(id):
		return true
	if id == "back":
		screen.back()
	elif id == "close":
		screen.close()
	elif id.begins_with("ffp_clear:"):
		ask_clear(screen, id.substr(10))
	elif id.begins_with("attrs:"):
		screen.sync.set_attr_view(id.substr(6))
	elif id.begins_with("dev_view:"):
		screen.sync.set_dev_view(id.substr(9))
	elif id.begins_with("promote:"):
		ask_promote(screen, id.substr(8))
	elif id.begins_with("currency:"):
		screen.sync.set_currency(id.substr(9))
	elif id.begins_with("crumb:"):
		screen.state.truncate_to(int(id.substr(6)))
	elif id.begins_with("interest:"):
		screen.interest_toggled.emit(id.substr(9))
	elif id.begins_with("pstar:"):
		screen.player_interest_toggled.emit(id.substr(6))
	elif id.begins_with("unlist:"):
		unlist(screen, id.substr(7))
	elif id.begins_with("relist:"):
		relist(screen, id.substr(7))
	elif id.begins_with("release:"):
		release(screen, id.substr(8))
	elif id.begins_with("page:"):
		return push_page(screen, id.substr(5))
	else:
		return false
	return true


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


static func today() -> String:
	if LeagueSave.current != null:
		return LeagueSave.current.current_date()
	return ""
