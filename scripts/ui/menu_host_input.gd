class_name MenuHostInput
extends RefCounted


var host: MenuHost = null


func _init(owner: MenuHost) -> void:
	host = owner


func restack() -> void:
	var layer = host.layer
	var shell = host.shell
	if layer == null or shell == null:
		return
	layer.layer = MenuHost.CONFIRM_LAYER if shell.screen == AppShell.SCREEN_CONFIRM \
		else MenuHost.SHEET_LAYER


func hide_chrome() -> void:
	host.port.set_hud_visible(false)
	host.port.set_select_visible(false)


func sync(frame: Transform2D, scale: float, touch: bool) -> void:
	var shell = host.shell
	if shell == null:
		return
	if host.league != null:
		host.league.sync(frame, scale, touch)
	host.layer.transform = frame
	shell.ui_scale = scale
	shell.touch = touch
	shell.nav.relayout()
	shell.queue_redraw()


func handle(event: InputEvent, screen_point: Vector2) -> bool:
	if not host.active():
		return false
	var shell = host.shell
	var design_point: Vector2 = screen_point / maxf(shell.ui_scale, 0.001)
	if shell != null and shell.screen == AppShell.SCREEN_CONFIRM:
		if event is InputEventMouse:
			shell.handle_input(event, design_point)
		elif event is InputEventKey:
			shell.handle_input(event, Vector2.ZERO)
		return true
	if host.league_active() or host.league_holding():
		return host.league.handle_input(event, design_point)
	if event is InputEventMouse or event is InputEventPanGesture:
		shell.handle_input(event, design_point)
	elif event is InputEventKey:
		shell.handle_input(event, Vector2.ZERO)
	return true
