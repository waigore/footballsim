class_name WikiFfpClear
extends RefCounted

const ACTION_AUTHORITY := {
	"ffp_clear_no": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"ffp_clear_yes": {"category": "god", "scope": "world", "sim_entry": ["MarketFFPSanctions.clear_pending"], "god_coupled": false},
}



var club_id := ""
var season := -1

var _flow := ConfirmFlow.new()


func bind(sheet: ConfirmSheet, host: Control) -> void:
	_flow.bind(sheet, host, _answer, _cancel)


func is_open() -> bool:
	return club_id != ""


func ask(club: String, next_season: int) -> void:
	if club == "":
		return
	club_id = club
	season = next_season
	_flow.paint("CLEAR PENDING DEDUCTION?", "This voids the booked points. Embargo stays "
		+ "until the books pass.", "CLEAR")


func clear() -> void:
	club_id = ""
	season = -1
	_flow.close()


func hit(p: Vector2) -> String:
	return _flow.hit(p, "ffp_clear_yes", "ffp_clear_no")


func answer(screen: Control) -> void:
	var club := club_id
	var target := season
	clear()
	if club != "" and screen != null:
		var season_obj = screen.get("season")
		if season_obj != null and season_obj.save != null:
			MarketFFPSanctions.clear_pending(club, target, season_obj.save.current_date())
	if screen != null:
		screen.call("refresh")


func cancel(screen: Control) -> void:
	clear()
	if screen != null:
		screen.call("refresh")


func sync() -> void:
	_flow.resync(is_open(), "CLEAR PENDING DEDUCTION?", "This voids the booked points. Embargo stays "
		+ "until the books pass.", "CLEAR")


func _answer() -> void:
	answer(_flow.host())


func _cancel() -> void:
	cancel(_flow.host())
