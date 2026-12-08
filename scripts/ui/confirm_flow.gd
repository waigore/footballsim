class_name ConfirmFlow
extends RefCounted


var _sheet: ConfirmSheet = null
var _host = null
var _vp := Vector2.ZERO
var _on_yes: Callable = Callable()
var _on_no: Callable = Callable()


func bind(sheet: ConfirmSheet, host: Control, on_yes: Callable, on_no: Callable) -> void:
	_sheet = sheet
	_host = host
	_on_yes = on_yes
	_on_no = on_no
	_sheet.confirmed.connect(_fire_yes)
	_sheet.cancelled.connect(_fire_no)


func host():
	return _host


func close() -> void:
	_vp = Vector2.ZERO
	if _sheet != null:
		_sheet.close()


func hit(p: Vector2, yes_id: String, no_id: String) -> String:
	if _sheet == null:
		return ""
	match _sheet.button_at(p):
		"confirm":
			return yes_id
		"cancel":
			return no_id
	return ""


func resync(open: bool, title: String, body: String, ok: String) -> void:
	if not open or _sheet == null or _host == null:
		return
	var vp: Vector2 = _host.design_vp()
	if vp == _vp:
		return
	paint(title, body, ok)


func paint(title: String, body: String, ok: String) -> void:
	if _sheet == null or _host == null:
		return
	_vp = _host.design_vp()
	_sheet.open(title, body, ok, "CANCEL", _vp, bool(_host.touch))
	_sheet.move_to_front()


func _fire_yes() -> void:
	if _on_yes.is_valid():
		_on_yes.call()


func _fire_no() -> void:
	if _on_no.is_valid():
		_on_no.call()
