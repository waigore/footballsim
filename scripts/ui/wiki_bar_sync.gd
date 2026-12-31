class_name WikiBarSync
extends RefCounted


static func values(screen: Object) -> Array:
	var season = screen.current_season()
	var ctx: Dictionary = StatusContext.season_context(season) if season != null else {}
	if not ctx.is_empty():
		return [true, str(ctx.get("name", "")), str(ctx.get("season_label", "")),
			str(ctx.get("date", ""))]
	if LeagueLedger.bound():
		var save := LeagueSave.current
		if save != null:
			return [true, save.name(), save.season_label(), save.current_date()]
		return [false, "", "", ""]
	return [false, "", "", StatusContext.snapshot_date()]


static func sync(screen: Object) -> void:
	if screen == null or screen.status_bar == null:
		return
	var vp: Vector2 = screen.design_vp()
	var margins: Vector4 = DisplayCaps.safe_area_margins(vp)
	var bar: Array = screen.bar_values
	screen.status_bar.present(bool(bar[0]), str(bar[1]), str(bar[2]),
		str(bar[3]), str(screen.bar_tip_full), str(screen.bar_tip_short), vp, margins,
		false, WikiHeader.page_column(vp))


static func refresh(screen: Object) -> void:
	screen.bar_values = values(screen)
	if bool(screen.bar_values[0]):
		var kinds := _tip_flags(screen, screen.current())
		var tips: Array = FollowTip.wording(bool(kinds["clubs"]), bool(kinds["players"]),
			bool(screen.touch))
		screen.bar_tip_full = str(tips[0])
		screen.bar_tip_short = str(tips[1])
	else:
		screen.bar_tip_full = ""
		screen.bar_tip_short = ""
	sync(screen)


static func _mark_tip_target(kinds: Dictionary, target: Dictionary) -> void:
	match str(target.get("page", "")):
		WikiModel.TEAM:
			kinds["clubs"] = true
		WikiModel.PLAYER:
			kinds["players"] = true


static func _tip_flags(screen: Object, top: Dictionary) -> Dictionary:
	var kinds := {"clubs": false, "players": false}
	match str(top.get("page", "")):
		WikiModel.TEAM:
			kinds["clubs"] = true
		WikiModel.PLAYER:
			kinds["players"] = true
	for raw in screen.state.page_data.get("blocks", []):
		var block: Dictionary = raw
		var kind := str(block.get("k", ""))
		if kind == "chips":
			for chip in block.get("items", []):
				_mark_tip_target(kinds, (chip as Dictionary).get("target", {}))
		elif kind == "table":
			var block_cell := int(block.get("club_cell", -1))
			for row in block.get("rows", []):
				var item: Dictionary = row
				var idx := int(item.get("club_cell", block_cell))
				if idx < 0 or idx >= (item.get("cells", []) as Array).size():
					continue
				_mark_tip_target(kinds, item.get("target", {}))
	return kinds
