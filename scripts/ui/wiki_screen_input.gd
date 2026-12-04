class_name WikiScreenInput
extends RefCounted


var screen = null


func _init(host: Control) -> void:
	screen = host


func button_at(p: Vector2) -> String:
	if screen.ffp_clear != null and screen.ffp_clear.is_open():
		return screen.ffp_clear.hit(p)
	if layer() != null and layer().owns(p):
		var found: String = layer().button_at(p)
		return found if found != "" else "search:outside"
	for b in screen.buttons:
		if (b["rect"] as Rect2).has_point(p):
			return str(b["id"])
	if search_open():
		return "search:outside"
	return ""


func layer() -> SearchOverlay:
	if screen == null or not ("search_layer" in screen):
		return null
	var found = screen.search_layer
	return found as SearchOverlay if found is SearchOverlay else null


func field() -> SearchFocus:
	if screen == null or not ("search" in screen):
		return null
	var found = screen.search
	return found as SearchFocus if found is SearchFocus else null


func search_open() -> bool:
	var own := field()
	return own != null and own.list_open()


func scroll_by(delta: float, dx: float = 0.0) -> void:
	if screen.ffp_clear != null and screen.ffp_clear.is_open():
		return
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
	if screen.ffp_clear != null and screen.ffp_clear.is_open():
		input_clear(id)
		return
	var own := field()
	if own != null and own.handles(id):
		own.press(id)
		screen.queue_redraw()
		return
	if screen.interest.click(id):
		return
	if id == "back":
		screen.back()
	elif id == "close":
		screen.close()
	elif id.begins_with("ffp_clear:"):
		_ask_clear(screen, id.substr(10))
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
	elif id.begins_with("relist:"):
		_relist(screen, id.substr(7))
	elif id.begins_with("release:"):
		_release(screen, id.substr(8))
	elif id.begins_with("page:"):
		var rest := id.substr(5)
		var cut := rest.find(":")
		if cut < 0:
			return
		screen.push(rest.substr(0, cut), rest.substr(cut + 1))


static func _ask_clear(screen: Object, club_id: String) -> void:
	if club_id == "" or screen.ffp_clear == null:
		return
	var season := 0
	if LeagueSave.current != null:
		season = LeagueSave.current.season_index()
	screen.ffp_clear.ask(club_id, season + 1)


func input_clear(id: String) -> void:
	match id:
		"ffp_clear_yes":
			screen.ffp_clear.answer(screen)
		"ffp_clear_no":
			screen.ffp_clear.cancel(screen)


static func _unlist(screen: Object, tail: String) -> void:
	if tail == "" or not MarketRegistration.available():
		return
	var parts := tail.split(":", true, 1)
	var player_id := str(parts[0])
	var competition_id := str(parts[1]) if parts.size() > 1 else ""
	var player := MarketRegistration.player_of(player_id)
	var club_id := str(player.get("club_id", ""))
	if competition_id == "":
		competition_id = str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
			[club_id]).get("competition_id", ""))
	var out := MarketRepair.shed(club_id, player_id, competition_id, _today())
	if bool(out.get("ok", false)):
		screen.state.changed.emit("page")


static func _relist(screen: Object, tail: String) -> void:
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
		competition_id = str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
			[club_id]).get("competition_id", ""))
	if MarketRepair.relist(club_id, competition_id, _today()) > 0:
		screen.state.changed.emit("page")


static func _release(screen: Object, player_id: String) -> void:
	if player_id == "" or not MarketRegistration.available():
		return
	var player := MarketRegistration.player_of(player_id)
	var club_id := str(player.get("club_id", ""))
	if club_id == "":
		return
	var competition_id := str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
		[club_id]).get("competition_id", ""))
	var out := MarketRepairRelease.release(club_id, player_id, competition_id, _today())
	if bool(out.get("ok", false)):
		screen.state.changed.emit("page")


static func _today() -> String:
	if LeagueSave.current != null:
		return LeagueSave.current.current_date()
	return ""


func tap(p: Vector2) -> bool:
	if screen.ffp_clear != null and screen.ffp_clear.is_open():
		return false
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
	if screen.ffp_clear != null and screen.ffp_clear.is_open():
		match code:
			KEY_ENTER, KEY_KP_ENTER:
				screen.ffp_clear.answer(screen)
			KEY_ESCAPE, KEY_BACKSPACE:
				screen.ffp_clear.cancel(screen)
		return true
	if screen.interest.is_open() and (code == KEY_ESCAPE or code == KEY_BACKSPACE):
		screen.interest.close()
		screen.queue_redraw()
		return true
	if edge(code):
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


func shortcut(event: InputEventKey) -> bool:
	if screen.ffp_clear != null and screen.ffp_clear.is_open():
		return false
	var own := field()
	if own == null or not own.available():
		return false
	if not SearchFocus.wants_focus(event.keycode, modifiers(event), false):
		return false
	own.focus()
	screen.queue_redraw()
	return true


static func modifiers(event: InputEventKey) -> int:
	var mods := 0
	if event.ctrl_pressed:
		mods |= KEY_MASK_CTRL
	if event.meta_pressed:
		mods |= KEY_MASK_META
	return mods


func text_key(code: int, unicode: int) -> bool:
	if screen.ffp_clear != null and screen.ffp_clear.is_open():
		return false
	var own := field()
	if own == null or not own.focused or not own.field_shown():
		return false
	if unicode > 0:
		var typed: bool = own.unicode(unicode)
		screen.queue_redraw()
		return typed
	if code == KEY_BACKSPACE:
		var cut: bool = own.code(KEY_BACKSPACE)
		screen.queue_redraw()
		return cut
	return false


func edge(code: int) -> bool:
	var own := field()
	if own == null:
		return false
	if own.focused and own.field_shown():
		if own.ladder(code):
			screen.queue_redraw()
			return true
		if own.key(code):
			screen.queue_redraw()
			return true
		if code in own.field_keys():
			return true
		return false
	if own.ladder(code):
		screen.queue_redraw()
		return true
	return false
