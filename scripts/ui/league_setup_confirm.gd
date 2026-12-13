class_name LeagueSetupConfirm
extends RefCounted


var open := false
var save_name := ""

var _sheet: ConfirmSheet = null
var _screen = null
var _vp := Vector2.ZERO


func is_open() -> bool:
	return open


func ask(screen: Object) -> void:
	_screen = screen
	open = true
	save_name = ""
	if screen != null and screen.season != null:
		save_name = screen.season.save.name()
	_show()


func clear() -> void:
	open = false
	save_name = ""
	_vp = Vector2.ZERO
	if _sheet != null:
		_sheet.close()


func answer(screen: Object) -> void:
	var target = screen
	clear()
	_abandon(target)


static func _abandon(screen: Object) -> void:
	if screen == null or screen.season == null or screen.season.save == null:
		return
	var slug: String = str(screen.season.save.slug)
	screen.season.close()
	LeagueSeason.active = null
	LeagueSaveCatalog.remove(slug)
	screen.season = null
	screen.nav.clear()
	screen.mode = "wizard"
	screen.refresh()


func cancel(screen: Object) -> void:
	clear()
	if screen != null:
		screen.refresh()


func hit(p: Vector2) -> String:
	if _sheet == null:
		return ""
	match _sheet.button_at(p):
		"confirm":
			return "setup_yes"
		"cancel":
			return "setup_no"
	return ""


func sync() -> void:
	if not open or _sheet == null or _screen == null:
		return
	var vp: Vector2 = _screen.design_vp()
	if vp == _vp:
		return
	_show()


func rect_for(id: String) -> Rect2:
	if _sheet == null:
		return Rect2()
	return _sheet.rect_for("confirm" if id == "yes" else "cancel")


func _open_sheet() -> ConfirmSheet:
	if _sheet != null:
		return _sheet
	var host := _screen as Control
	if host == null:
		return null
	_sheet = ConfirmSheet.new()
	_sheet.name = "SetupAbandonConfirm"
	host.add_child(_sheet)
	_sheet.confirmed.connect(_answer)
	_sheet.cancelled.connect(_cancel)
	return _sheet


func _show() -> void:
	if _screen == null:
		return
	var sheet := _open_sheet()
	if sheet == null:
		return
	_vp = _screen.design_vp()
	sheet.open("ABANDON NEW SAVE?", "%s will be deleted and you will return to New League."
		% save_name, "ABANDON", "CANCEL", _vp, _screen.touch)
	sheet.move_to_front()


func _answer() -> void:
	if _screen != null:
		answer(_screen)


func _cancel() -> void:
	if _screen != null:
		cancel(_screen)
