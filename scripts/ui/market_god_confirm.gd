class_name MarketGodConfirm
extends RefCounted


var verb := ""
var rest := ""
var title := ""
var body := ""
var ok := ""

var _sheet: ConfirmSheet = null
var _screen = null
var _vp := Vector2.ZERO


func bind(sheet: ConfirmSheet, host: Control) -> void:
	_sheet = sheet
	_screen = host
	_sheet.confirmed.connect(_answer)
	_sheet.cancelled.connect(_cancel)


func is_open() -> bool:
	return verb != ""


func ask(next_verb: String, next_rest: String, next_title: String, next_body: String,
		next_ok: String) -> void:
	verb = next_verb
	rest = next_rest
	title = next_title
	body = next_body
	ok = next_ok
	_show()


func clear() -> void:
	verb = ""
	rest = ""
	title = ""
	body = ""
	ok = ""
	_vp = Vector2.ZERO
	if _sheet != null:
		_sheet.close()


func hit(p: Vector2) -> String:
	if _sheet == null:
		return ""
	match _sheet.button_at(p):
		"confirm":
			return "market_yes"
		"cancel":
			return "market_no"
	return ""


func answer(screen) -> void:
	var target := verb
	var tail := rest
	clear()
	if target != "":
		LeagueMarketDoors.god(screen, "%s:%s" % [target, tail])
	elif screen != null:
		screen.refresh()


func cancel(screen) -> void:
	clear()
	if screen != null:
		screen.refresh()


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
	_sheet.open(title, body, ok, "CANCEL", _vp, bool(_screen.touch))
	_sheet.move_to_front()


func _answer() -> void:
	answer(_screen)


func _cancel() -> void:
	cancel(_screen)
