class_name LeagueResult
extends RefCounted


var host = null
var port: HudPort = null
var menu_port: MenuPort = null
var match_port: MatchPort = null

var holding := false

func _init(owner) -> void:
	host = owner
	port = HudPort.new(owner.game)
	menu_port = MenuPort.new(owner.game)
	match_port = MatchPort.new(owner.game)


func take(report: Dictionary) -> bool:
	if not _viewer_on(report):
		return false
	holding = true
	port.set_hud_visible(true)
	match_port.hold_result(true)


	match_port.quiet()
	return true


func input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		dismiss()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
			dismiss()
	return true


func dismiss() -> void:
	if not holding:
		return
	holding = false
	match_port.hold_result(false)
	reveal()


func reveal() -> void:
	if host == null or host.layer == null or host.screen == null:
		return
	port.set_paused(true)
	port.set_hud_visible(false)
	if not menu_port.shell_active():
		host.layer.visible = true
	host.screen.pages.open_season(host.season)
	host.screen.refresh()


func clear() -> void:
	if not holding:
		return
	holding = false
	if host != null:
		match_port.hold_result(false)


func _viewer_on(report: Dictionary) -> bool:
	if host.is_open() or not port.alive() or match_port.engine() == null:
		return false
	if not port.hud_visible():
		return false
	if menu_port.shell_active():
		return false
	var fx: Dictionary = report.get("fixture", {})
	return str(fx.get("home_club_id", "")) == match_port.home_id() \
		and str(fx.get("away_club_id", "")) == match_port.away_id() \
		and str(match_port.engine().phase) == "full_time"
