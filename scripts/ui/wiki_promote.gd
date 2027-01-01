class_name WikiPromote
extends RefCounted

const ACTION_AUTHORITY := {
	"promote_no": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"promote_yes": {"category": "manager", "scope": "player_club", "sim_entry": ["AcademyPromotion.promote"], "god_coupled": true},
}



var player_id := ""

var _flow := ConfirmFlow.new()


func bind(sheet: ConfirmSheet, host: Control) -> void:
	_flow.bind(sheet, host, _answer, _cancel)


func is_open() -> bool:
	return player_id != ""


func ask(target: String) -> void:
	if target == "":
		return
	var verdict := AcademyPromotion.can_promote(target, "god")
	if not bool(verdict.get("ok", false)):
		return
	player_id = target
	_flow.paint("PROMOTE TO SENIOR SQUAD?", _body(target), "PROMOTE")


func clear() -> void:
	player_id = ""
	_flow.close()


func hit(p: Vector2) -> String:
	return _flow.hit(p, "promote_yes", "promote_no")


func answer(screen: Control) -> void:
	var target := player_id
	clear()
	if target != "":
		var day := ""
		var season_obj = screen.get("season") if screen != null else null
		if season_obj != null and season_obj.save != null:
			day = season_obj.save.current_date()
		AcademyPromotion.promote(target, day, "god")
	if screen != null:
		screen.call("refresh")


func cancel(screen: Control) -> void:
	clear()
	if screen != null:
		screen.call("refresh")


func sync() -> void:
	_flow.resync(is_open(), "PROMOTE TO SENIOR SQUAD?", _body(player_id), "PROMOTE")


func _body(target: String) -> String:
	var facts := DevelopmentView.player_facts(target)
	if facts.is_empty():
		return "This moves him into the senior squad."
	var player := WikiModel.repo().player(target)
	var club_id := str(player.get("club_id", ""))
	var club := WikiModel.repo().club(club_id)
	var club_name := str(club.get("name", club_id)).to_upper()
	var under := MarketLists.under_21(target)
	var cap := MarketLists.slots(PLRepository.competition_of(club_id))
	var impact := "Uses 1 of %d senior slots." % cap
	if under:
		impact = "U21-exempt — uses 0 of %d senior slots." % cap
	return "%s (%d, OVR %d) moves from the Academy to %s senior squad. %s" % [
		str(player.get("name", "")), int(player.get("age", 0)), int(player.get("ovr", 0)),
		club_name, impact]


func _answer() -> void:
	answer(_flow.host())


func _cancel() -> void:
	cancel(_flow.host())
