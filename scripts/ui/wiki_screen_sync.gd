class_name WikiScreenSync
extends RefCounted


var screen = null


func _init(host: Control) -> void:
	screen = host


func wire_interest() -> void:
	screen.interest.club_at = func(p: Vector2) -> String:
		var own: String = screen.names.at(p)
		if own != "":
			return own
		return screen.body.club_at(p) if screen.body != null else ""
	screen.interest.entity_at = func(p: Vector2) -> Dictionary:
		var found: Dictionary = screen.names.entity_at(p)
		if not found.is_empty():
			return found
		if screen.body != null and screen.body.has_method("entity_at"):
			var body_found: Variant = screen.body.call("entity_at", p)
			if body_found is Dictionary and not (body_found as Dictionary).is_empty():
				return body_found
		var own: String = screen.names.at(p)
		return {"kind": InterestNames.CLUB, "id": own} if own != "" else {}
	screen.interest.season_of = func(): return screen.current_season()
	screen.interest.on_changed = func():
		screen.body.followed = WikiInterest.followed_set(screen.current_season())
		screen.body.queue_redraw()
		screen.queue_redraw()


func on_state_changed(scope: String) -> void:
	if scope == "page" or scope == "season":
		if screen.state.is_open():
			refresh()
		return
	if scope == "data" and screen.body != null:
		screen.body.followed = WikiInterest.followed_set(screen.current_season())
		var page := str(screen.current().get("page", ""))
		if screen.state.is_open() and page in [WikiModel.TEAM, WikiModel.PLAYER, WikiModel.MANAGER]:
			var saved_scroll: float = screen.body.scroll
			refresh()
			screen.body.scroll_to(saved_scroll)
			return
		screen.bar_values = _bar_values()
		sync_bar()
		screen.queue_redraw()


func refresh() -> void:
	var top: Dictionary = screen.current()
	var page := str(top.get("page", WikiModel.LEAGUE))
	var surface := "wiki:%s" % page
	QueryMeter.begin(surface)
	var mode := ""
	if page == WikiModel.PLAYER or page == WikiModel.TEAM:
		mode = Prefs.load_attrs()
	var read_mode: String = mode if mode != "" else "SIMPLIFIED"
	screen.state.page_data = WikiModel.page(page, str(top.get("id", "")), read_mode)
	var band: Rect2 = WikiHeader.strip_band(screen.design_vp(), screen.touch)
	screen.strip.rebuild(screen.state.page_data, screen.f_bold, band.size.x, band.size.y)
	if screen.body != null:
		var box: Rect2 = WikiHeader.body_for(screen)
		screen.body.touch = screen.touch
		screen.body.position = box.position
		screen.body.size = box.size
		screen.body.set_page(screen.state.page_data, WikiHeader.compact(screen))
		screen.body.followed = WikiInterest.followed_set(screen.current_season())
		_refresh_bar()
		box = WikiHeader.body_for(screen)
		screen.body.position = box.position
		screen.body.size = box.size
		screen.body.clamp_scroll()
	else:
		_refresh_bar()
	if screen.chrome != null and screen.is_open():
		WikiHeader.paint(screen)
	screen.queue_redraw()
	QueryMeter.end(surface)


func _bar_values() -> Array:
	if LeagueLedger.bound():
		var season = screen.current_season()
		var ctx: Dictionary = LeagueSeasonState.context(season) if season != null else {}
		var name := str(ctx.get("name", ""))
		var label := str(ctx.get("season_label", ""))
		var date := str(ctx.get("date", ""))
		var save := LeagueSave.current
		if save != null:
			if name == "":
				name = save.name()
			if label == "":
				label = save.season_label()
			if date == "":
				date = save.current_date()
		return [true, name, label, date]
	return [false, "", "", str(WikiModel.repo().meta().get("snapshot_date", ""))]


func _tip_flags(top: Dictionary) -> Dictionary:
	var clubs := false
	var players := false
	match str(top.get("page", "")):
		WikiModel.TEAM:
			clubs = true
		WikiModel.PLAYER:
			players = true
	if screen.body != null:
		for row in screen.body.rows():
			var kind := str(row.get("k", ""))
			if kind != "trow" and kind != "chip":
				continue
			var target: Dictionary = row.get("target", {})
			if target.is_empty() or WikiBodyLayout.name_zones(row, Rect2()).is_empty():
				continue
			if str(target.get("page", "")) == WikiModel.PLAYER:
				players = true
			elif str(target.get("page", "")) == WikiModel.TEAM:
				clubs = true
	return {"clubs": clubs, "players": players}


func _refresh_bar() -> void:
	screen.bar_values = _bar_values()
	if bool(screen.bar_values[0]):
		var kinds := _tip_flags(screen.current())
		var tips: Array = FollowTip.wording(bool(kinds["clubs"]), bool(kinds["players"]),
			bool(screen.touch))
		screen.bar_tip_full = str(tips[0])
		screen.bar_tip_short = str(tips[1])
	else:
		screen.bar_tip_full = ""
		screen.bar_tip_short = ""
	sync_bar()


func sync_bar() -> void:
	if screen == null or screen.status_bar == null:
		return
	var vp: Vector2 = screen.design_vp()
	var margins: Vector4 = DisplayCaps.safe_area_margins(vp)
	var values: Array = screen.bar_values
	screen.status_bar.present(bool(values[0]), str(values[1]), str(values[2]),
		str(values[3]), str(screen.bar_tip_full), str(screen.bar_tip_short), vp, margins,
		false, WikiHeader.page_column(vp))


func set_attr_view(mode: String) -> bool:
	var page := str(screen.current().get("page", ""))
	if page != WikiModel.PLAYER and page != WikiModel.TEAM:
		return false
	Prefs.save_attrs(mode)
	refresh()
	return true


func set_dev_view(mode: String) -> bool:
	var page := str(screen.current().get("page", ""))
	if page != WikiModel.PLAYER:
		return false
	Prefs.save_dev_view(mode)
	refresh()
	return true


func tick(d: float) -> void:
	if screen.interest.tick(d):
		screen.queue_redraw()
	sync_bar()
	if screen.body != null:
		var box: Rect2 = WikiHeader.body_for(screen)
		screen.body.mouse = screen.mouse
		screen.body.position = box.position
		screen.body.size = box.size
		screen.body.clamp_scroll()
		var band: Rect2 = WikiHeader.strip_band(screen.design_vp(), screen.touch)
		if screen.strip.stale(screen.page_data, band.size.x, band.size.y):
			screen.strip.rebuild(screen.page_data, screen.f_bold, band.size.x, band.size.y)
	screen.queue_redraw()
