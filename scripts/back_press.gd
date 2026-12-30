class_name BackPress
extends RefCounted


const GUARD_MS := 300


static func allowed(previous_ms: int, now_ms: int) -> bool:
	return now_ms - previous_ms >= GUARD_MS


static func escape() -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	return event


static func sheet_open(game: Variant) -> bool:
	if game.prematch != null and game.prematch.is_open():
		return true
	if game.wiki_host != null and game.wiki_host.is_showing():
		return true
	if bool(game.select_open):
		return true
	return game.menus != null and game.menus.active()


static func advancing(game: Variant) -> bool:
	if game.menus == null:
		return false
	var league = game.menus.get("league")
	if league == null:
		return false
	var screen = league.get("screen")
	if not LeagueBusy.busy(screen):
		return false
	var door := str(screen.get("busy_door"))
	return door == LeagueBusy.ADVANCE \
		or (door == LeagueBusy.CONTINUE and bool(screen.get_meta("busy_stop_ok", false)))


static func press(game: Variant) -> String:
	if advancing(game):
		return "advance"
	if sheet_open(game):
		game.input.handle(escape())
		return "sheet"
	if game.replay != null:
		game._skip()
		return "clip"
	game.menus.open_menu()
	return "menu"
