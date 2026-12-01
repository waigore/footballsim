class_name WikiFfpClear
extends RefCounted


var club_id := ""
var season := -1

var _sheet: ConfirmSheet = null
var _screen = null
var _vp := Vector2.ZERO


func bind(sheet: ConfirmSheet, host: Control) -> void:
	_sheet = sheet
	_screen = host
	_sheet.confirmed.connect(_answer)
	_sheet.cancelled.connect(_cancel)


func is_open() -> bool:
	return club_id != ""


func ask(club: String, next_season: int) -> void:
	if club == "":
		return
	club_id = club
	season = next_season
	_show()


func clear() -> void:
	club_id = ""
	season = -1
	_vp = Vector2.ZERO
	if _sheet != null:
		_sheet.close()


func hit(p: Vector2) -> String:
	if _sheet == null:
		return ""
	match _sheet.button_at(p):
		"confirm":
			return "ffp_clear_yes"
		"cancel":
			return "ffp_clear_no"
	return ""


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
	if not is_open() or _sheet == null or _screen == null:
		return
	var vp: Vector2 = _screen.design_vp()
	if vp == _vp:
		return
	_show()


func _show() -> void:
	if _sheet == null or _screen == null:
		return
	_vp = _screen.design_vp()
	_sheet.open("CLEAR PENDING DEDUCTION?", "This voids the booked points. Embargo stays "
		+ "until the books pass.", "CLEAR", "CANCEL", _vp, _screen.touch)
	_sheet.move_to_front()


func _answer() -> void:
	answer(_screen)


func _cancel() -> void:
	cancel(_screen)
