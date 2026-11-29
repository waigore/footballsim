class_name LeagueDelete
extends RefCounted


const NAME_MAX := 28

var slug := ""
var name := ""

var _sheet: ConfirmSheet = null
var _screen = null
var _vp := Vector2.ZERO

func bind(sheet: ConfirmSheet, host: Control) -> void:
	_sheet = sheet
	_screen = host
	_sheet.confirmed.connect(_answer)
	_sheet.cancelled.connect(_cancel)


func is_open() -> bool:
	return slug != ""


func ask_from(saves: Array, target: String) -> void:
	var label := target
	for row in saves:
		if str(row.get("slug", "")) == target:
			label = str(row.get("name", target))
			break
	slug = target
	name = label
	_show()

func clear() -> void:
	slug = ""
	name = ""
	_vp = Vector2.ZERO
	if _sheet != null:
		_sheet.close()


func answer(screen) -> void:
	var target := slug
	clear()
	if target != "":
		LeagueSaveDoors.delete_save(screen, target)
	else:
		screen.refresh()


func cancel(screen) -> void:
	clear()
	screen.refresh()


func hit(p: Vector2) -> String:
	if _sheet == null:
		return ""
	match _sheet.button_at(p):
		"confirm":
			return "delete_yes"
		"cancel":
			return "delete_no"
	return ""


func sync() -> void:
	if not is_open() or _sheet == null or _screen == null:
		return
	var vp: Vector2 = _screen.design_vp()
	if vp == _vp:
		return
	_show()


func rect_for(id: String) -> Rect2:
	if _sheet == null:
		return Rect2()
	return _sheet.rect_for("confirm" if id == "yes" else "cancel")


func _show() -> void:
	if _sheet == null or _screen == null:
		return
	_vp = _screen.design_vp()
	_sheet.open("DELETE SAVE?", "%s is deleted for good." % _label(), "DELETE", "CANCEL",
		_vp, _screen.touch)
	_sheet.move_to_front()


func _label() -> String:
	if name.length() > NAME_MAX:
		return name.substr(0, NAME_MAX - 3) + "..."
	return name


func _answer() -> void:
	if _screen != null:
		answer(_screen)


func _cancel() -> void:
	if _screen != null:
		cancel(_screen)
