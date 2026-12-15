class_name LeagueScreenBoot
extends RefCounted


static func setup(screen: LeagueScreen) -> void:
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	var now := Time.get_date_dict_from_system()
	screen.state.month = str(now["year"]) + "-" + "%02d" % int(now["month"])
	screen.chrome_view = LeagueChromeView.new()
	screen.add_child(screen.chrome_view)
	screen.body = LeagueBody.new()
	screen.body.name = "Body"
	screen.add_child(screen.body)
	screen.pinned = LeaguePinned.new()
	screen.pinned.name = "Pinned"
	screen.pinned.body = screen.body
	screen.add_child(screen.pinned)
	var reason_layer := LeagueReasonLayer.new()
	reason_layer.name = "Reason"
	screen.add_child(reason_layer)
	reason_layer.screen = screen
	screen.set_meta("reason_layer", reason_layer)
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
		var held: String = SearchHold.club_at(screen, p)
		if held != "":
			return held
		if screen.rows_names == null or screen.body == null:
			return ""
		if not Rect2(screen.body.position, screen.body.size).has_point(p):
			return ""
		return screen.rows_names.at(p + Vector2(screen.body.hscroll, screen.body.scroll))
	screen.interest.entity_at = func(p: Vector2) -> Dictionary:
		if screen.rows_names != null and screen.body != null \
				and Rect2(screen.body.position, screen.body.size).has_point(p):
			var found: Dictionary = screen.rows_names.entity_at(
				p + Vector2(screen.body.hscroll, screen.body.scroll))
			if not found.is_empty():
				return found
		var hit: Dictionary = SearchHold.entity_at(screen, p)
		if hit.is_empty():
			return {}
		return {"kind": str(hit.get("kind", InterestNames.CLUB)), "id": str(hit.get("id", ""))}
	screen.interest.hint_at = func(p: Vector2) -> Dictionary:
		if not screen.touch:
			return {}
		var zone: Dictionary = screen.hints.at(p)
		return zone if bool(zone.get("hold", false)) else {}
	screen.interest.season_of = func(): return screen.season
	screen.interest.on_changed = screen.refresh
	screen.menu_layer = InterestLayer.new()
	screen.menu_layer.hold = screen.interest
	screen.menu_layer.screen = screen
	screen.add_child(screen.menu_layer)
	screen.search_layer = SearchOverlay.new()
	screen.search_layer.name = "Search"
	screen.add_child(screen.search_layer)
	screen.search.bind(screen)
	screen.search.attach(screen.search_layer)
	screen.search.on_refresh = screen.refresh
	screen.search.on_pick = func(hit: Dictionary) -> bool:
		return LeagueSearchPick.open(screen, hit)
	screen.pages = LeagueScreenPages.new(screen)
	screen.input = LeagueScreenInput.new(screen)
	screen.search.load_prefs()
