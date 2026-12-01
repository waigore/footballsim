class_name LeagueScreenBoot
extends RefCounted


static func setup(screen: LeagueScreen) -> void:
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(UiTheme.color(&"bg"), 0.94)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.add_child(backdrop)
	var now := Time.get_date_dict_from_system()
	screen.state.month = str(now["year"]) + "-" + "%02d" % int(now["month"])
	screen.body = LeagueBody.new()
	screen.body.name = "Body"
	screen.add_child(screen.body)
	screen.pinned = LeaguePinned.new()
	screen.pinned.name = "Pinned"
	screen.pinned.body = screen.body
	screen.add_child(screen.pinned)
	screen.tooltip = DateOverlay.attach(screen, screen.body, false)
	screen.overlay = LeagueOverlay.new()
	screen.overlay.name = "Overlay"
	screen.overlay.panel = screen.panel
	screen.overlay.fonts = UiChrome.fonts()
	screen.overlay.screen = screen
	screen.overlay.delete = screen.delete
	screen.add_child(screen.overlay)
	screen.resized.connect(screen.refresh)
	screen.interest.club_at = func(p: Vector2) -> String:
		if screen.rows_names == null or screen.body == null:
			return ""
		if not Rect2(screen.body.position, screen.body.size).has_point(p):
			return ""
		return screen.rows_names.at(p + Vector2(screen.body.hscroll, screen.body.scroll))
	screen.interest.season_of = func(): return screen.season
	screen.interest.on_changed = screen.refresh
	screen.menu_layer = InterestLayer.new()
	screen.menu_layer.hold = screen.interest
	screen.menu_layer.screen = screen
	screen.add_child(screen.menu_layer)
	screen.pages = LeagueScreenPages.new(screen)
	screen.input = LeagueScreenInput.new(screen)
