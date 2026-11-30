class_name WikiScreenInput
extends RefCounted


var screen = null


func _init(host: Control) -> void:
	screen = host


func button_at(p: Vector2) -> String:
	for b in screen.buttons:
		if (b["rect"] as Rect2).has_point(p):
			return str(b["id"])
	return ""


func scroll_by(delta: float, dx: float = 0.0) -> void:
	var band: Rect2 = WikiHeader.strip_band(screen.design_vp(), screen.touch)
	if not is_zero_approx(dx) and absf(dx) >= absf(delta) and screen.strip.overflows() \
			and band.has_point(screen.drag_from):
		if screen.strip.scroll_by(dx):
			screen.queue_redraw()
		return
	if screen.body != null:
		screen.body.scroll_by(delta)


func scroll_page(direction: float) -> void:
	if screen.body != null:
		screen.body.scroll_by(direction * screen.body.size.y * 0.9)


func scroll_to(at: float) -> void:
	if screen.body != null:
		screen.body.scroll_to(at)


func click(id: String) -> void:
	if screen.interest.click(id):
		return
	if id == "back":
		screen.back()
	elif id == "close":
		screen.close()
	elif id.begins_with("attrs:"):
		screen.sync.set_attr_view(id.substr(6))
	elif id.begins_with("currency:"):
		screen.sync.set_currency(id.substr(9))
	elif id.begins_with("crumb:"):
		screen.state.truncate_to(int(id.substr(6)))
	elif id.begins_with("interest:"):
		screen.interest_toggled.emit(id.substr(9))
	elif id.begins_with("unlist:"):
		_unlist(screen, id.substr(7))
	elif id.begins_with("page:"):
		var rest := id.substr(5)
		var cut := rest.find(":")
		if cut < 0:
			return
		screen.push(rest.substr(0, cut), rest.substr(cut + 1))


static func _unlist(screen: Object, player_id: String) -> void:
	if player_id == "" or not MarketRegistration.available():
		return
	var player := MarketRegistration.player_of(player_id)
	var club_id := str(player.get("club_id", ""))
	var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
	var out := MarketLists.repair(club_id, player_id, str(club.get("competition_id", "")))
	if bool(out.get("ok", false)):
		screen.state.changed.emit("page")


func tap(p: Vector2) -> bool:
	if screen.body == null:
		return false
	var door: String = screen.body.button_id(p)
	if door != "":
		screen.click(door)
		return true
	var target: Dictionary = screen.body.hit(p)
	if target.is_empty():
		return false
	screen.push(str(target.get("page", "")), str(target.get("id", "")))
	return true


func key(code: int) -> bool:
	if screen.interest.is_open() and (code == KEY_ESCAPE or code == KEY_BACKSPACE):
		screen.interest.close()
		screen.queue_redraw()
		return true
	if code == KEY_ESCAPE or code == KEY_BACKSPACE or code == KEY_LEFT:
		screen.back()
	elif code == KEY_UP or code == KEY_W:
		scroll_by(-120.0)
	elif code == KEY_DOWN or code == KEY_S:
		scroll_by(120.0)
	elif code == KEY_PAGEUP:
		scroll_page(-1.0)
	elif code == KEY_PAGEDOWN:
		scroll_page(1.0)
	elif code == KEY_HOME:
		scroll_to(0.0)
	elif code == KEY_END:
		scroll_to(INF)
	else:
		return false
	return true
