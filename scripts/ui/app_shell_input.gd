class_name AppShellInput
extends RefCounted

const ACTION_AUTHORITY := {
	"back": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"cancel": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"confirm": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"currency:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"custom_clubs": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"custom_competitions": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"hud": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"load_league": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"minus": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"mode:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"new_league": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"plus": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"quit": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"resume": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"resume_season": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"settings": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"start": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"track": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



var shell = null

func _init(host: Control) -> void:
	shell = host


func shelf() -> CustomClubsFlow:
	if shell.screen == AppShell.SCREEN_CLUBS:
		return shell.clubs_flow
	if shell.screen == AppShell.SCREEN_COMPETITIONS:
		return shell.comps_flow
	return null


func editor() -> CustomClubWizardFlow:
	if shell.screen == AppShell.SCREEN_CLUB_EDIT:
		return shell.wizard_flow
	if shell.screen == AppShell.SCREEN_COMP_EDIT:
		return shell.comps_flow.editor
	return null


func button_at(p: Vector2) -> String:
	var vp: Vector2 = shell.design_vp()
	if shell.screen == AppShell.SCREEN_MENU:
		return shell.menu.button_at(p, vp)
	if shell.screen == AppShell.SCREEN_SETTINGS:
		return shell.settings.button_at(p)
	if shell.screen == AppShell.SCREEN_CONFIRM:
		return shell.confirm.button_at(p)
	if shelf() != null:
		return shelf().view.button_at(p)
	if editor() != null:
		return editor().wizard.button_at(p)
	return ""


func click(p: Vector2) -> bool:
	if shell.screen == AppShell.SCREEN_MENU:
		return menu_click(p)
	if shell.screen == AppShell.SCREEN_SETTINGS:
		return settings_click(p)
	if shell.screen == AppShell.SCREEN_CONFIRM:
		return confirm_click(p)
	if shelf() != null:
		return shelf().click(p)
	if editor() != null:
		return editor().press(editor().wizard.button_at(p))
	return false

func menu_click(p: Vector2) -> bool:
	if shell.menu == null:
		return false
	var id: String = shell.menu.button_at(p, shell.design_vp())
	if id == "start":
		shell.nav.close(true)
		shell.start_requested.emit()
	elif id == "resume":
		shell.nav.close(false)
		shell.resume_requested.emit()
	elif id == "resume_season":
		shell.nav.close(false)
		shell.season_resume_requested.emit()
	elif id == "new_league":
		if shell.has_season:
			shell.nav.open_new_league_confirm()
		else:
			shell.nav.close(true)
			shell.new_league_requested.emit()
	elif id == "load_league":
		shell.nav.close(true)
		shell.load_league_requested.emit()
	elif id == "custom_clubs":
		shell.clubs_flow.open()
	elif id == "custom_competitions":
		shell.comps_flow.open()
	elif id == "settings":
		shell.nav.open_settings()
	elif id == "quit":
		shell.nav.open_quit_confirm()
	return true

func settings_click(p: Vector2) -> bool:
	var id: String = shell.settings.click(p)
	if id == "back":
		shell.nav.back_to_menu()
	elif id == "minus":
		shell.nav.set_volume(shell.volume - 0.1)
	elif id == "plus":
		shell.nav.set_volume(shell.volume + 0.1)
	elif id == "track":
		var v: float = shell.settings.value_at(p)
		if v >= 0.0:
			shell.nav.set_volume(v)
	elif id == "hud":
		shell.hud_visible = not shell.hud_visible
		Prefs.save_hud(shell.hud_visible, shell.prefs_path)
		shell.hud_visibility_changed.emit(shell.hud_visible)
		shell.queue_redraw()
	elif id.begins_with("mode:"):
		shell.nav.set_match_mode(id.substr(5))
	elif id.begins_with("currency:"):
		shell.nav.set_currency(id.substr(9))
	return true

func confirm_click(p: Vector2) -> bool:
	shell.confirm.press(shell.confirm.button_at(p))
	return true


func key(code: int) -> bool:
	if not shell.active():
		return false
	if shelf() != null:
		return shelf().key(code)
	if editor() != null:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = true
		return editor().key(event)
	if code == KEY_ESCAPE:
		if shell.screen == AppShell.SCREEN_SETTINGS:
			shell.nav.back_to_menu()
		elif shell.screen == AppShell.SCREEN_CONFIRM:
			shell.nav.cancel_confirm()
		else:
			shell.nav.open_quit_confirm()
		return true
	if shell.screen == AppShell.SCREEN_CONFIRM:
		return confirm_key(code)
	if shell.screen == AppShell.SCREEN_MENU:
		return menu_key(code)
	if shell.screen == AppShell.SCREEN_SETTINGS:
		return settings_key(code)
	return false


func confirm_key(code: int) -> bool:
	if shell.confirm == null:
		return false
	if code == KEY_ENTER or code == KEY_KP_ENTER:
		shell.confirm.press(shell.confirm.focused())
		return true
	if code == KEY_LEFT or code == KEY_RIGHT or code == KEY_TAB:
		shell.confirm.toggle_focus()
		return true
	return false


func menu_key(code: int) -> bool:
	var want := ""
	if code == KEY_ENTER or code == KEY_KP_ENTER:
		want = MenuLayout.primary_id(shell.has_match, shell.has_season)
	elif code == KEY_T:
		want = "start"
	elif code == KEY_R:
		want = "resume_season"
	if want != "":
		var r: Rect2 = shell.menu.rect_for(want) if shell.menu != null else Rect2()
		if r.size.x > 0.0:
			return menu_click(r.get_center())
		return false
	if code == KEY_N:
		if shell.has_season:
			shell.nav.open_new_league_confirm()
		else:
			shell.nav.close(true)
			shell.new_league_requested.emit()
	elif code == KEY_L:
		shell.nav.close(true)
		shell.load_league_requested.emit()
	elif code == KEY_C:
		shell.clubs_flow.open()
	elif code == KEY_K:
		shell.comps_flow.open()
	elif code == KEY_S:
		shell.nav.open_settings()
	else:
		return false
	return true

func settings_key(code: int) -> bool:
	if code == KEY_LEFT or code == KEY_A:
		shell.nav.set_volume(shell.volume - 0.1)
	elif code == KEY_RIGHT or code == KEY_D:
		shell.nav.set_volume(shell.volume + 0.1)
	elif code >= KEY_1 and code <= KEY_3:
		shell.nav.set_match_mode(str(Prefs.MODES[code - KEY_1]))
	else:
		return false
	return true


func handle(event: InputEvent, p: Vector2) -> bool:
	if not shell.active():
		return false
	if shelf() != null or editor() != null:
		if not shell.touch and event is InputEventMouseMotion:
			Input.set_default_cursor_shape(
				Input.CURSOR_POINTING_HAND if button_at(p) != "" else Input.CURSOR_ARROW)
		if editor() != null:
			return editor().handle(event, p)
		return shelf().handle(event, p)
	if event is InputEventMouseMotion:
		paint_sheet_mouse(p)
		if shell.screen == AppShell.SCREEN_SETTINGS and shell.settings.dragging:
			var v: float = shell.settings.value_at(p)
			if v >= 0.0:
				shell.nav.set_volume(v)
		if not shell.touch:
			Input.set_default_cursor_shape(
				Input.CURSOR_POINTING_HAND if button_at(p) != "" else Input.CURSOR_ARROW)
		return true
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			if shell.settings != null:
				shell.settings.dragging = false
			return true
		paint_sheet_mouse(p)
		return click(p)
	if event is InputEventKey and event.pressed and not event.echo:
		return key(event.keycode)
	return false

func paint_sheet_mouse(p: Vector2) -> void:
	if shell.menu != null and shell.screen == AppShell.SCREEN_MENU:
		shell.menu.set_mouse(p)
	if shell.settings != null and shell.screen == AppShell.SCREEN_SETTINGS:
		shell.settings.set_mouse(p)
	if shell.confirm != null:
		shell.confirm.set_mouse(p)
	shell.queue_redraw()
