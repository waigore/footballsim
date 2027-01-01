class_name EuropeStageTieView
extends RefCounted


static func paint(panel: Panel, rect: Rect2, item: Dictionary, view: Dictionary,
		names: InterestNames) -> void:
	panel.position = rect.position
	panel.size = rect.size
	WikiText.style_panel(panel, UiTheme.color(&"panel"), 6, UiTheme.color(&"border"), 1)
	var tie: Dictionary = item["tie"]
	var touch := bool(view.get("touch", false))
	var line := LeagueEuropeStage.tie_line(touch)
	var step := LeagueEuropeStage.tie_step(touch)
	var name_font: Font = UiTypography.font(EuropeChromeParts.TIE_NAME_SIZE)
	var name_px: float = float(UiTypography.size(EuropeChromeParts.TIE_NAME_SIZE))
	for i in range(2):
		var side := "home" if i == 0 else "away"
		var club := str(tie.get(side, ""))
		var club_name := str(tie.get(side + "_name", club))
		var winner := str(tie.get("winner", "")) == club and club != ""
		var label := panel.get_node("Side%d" % i) as Label
		label.add_theme_color_override("font_color",
			UiTheme.color(&"gold") if winner else UiTheme.color(&"text"))
		var flag_box := EntityLabel.icon_size(rect.size.y)
		var gap: float = EntityLabel.flag_at(panel, i, Vector2(8.0,
			line - name_px * 1.1), flag_box.y,
			EntityLabel.club_flag(club))
		var room := maxf(rect.size.x - 80.0 - gap, 40.0)
		WikiText.fill(label, LeagueColumns.fit_name(club_name, name_font,
			EuropeChromeParts.TIE_NAME_SIZE, room), Vector2(8.0 + gap, line), room)
		line += step
		if names != null and club != "":
			names.add(Rect2(rect.position.x + 8.0 + gap,
				rect.position.y + line - step - name_px, room, name_px + 2.0), club)
		EntityLabel.settle_flags(panel, i + 1 if gap > 0.0 else i)
	var bottom := rect.size.y - 8.0
	var tail := panel.get_node("Tail") as Label
	var followed := not bool(tie.get("played", false)) and bool(tie.get("followed", false))
	var badge_text := LeagueEuropeTies.drop_label(tie.get("drop", {}))
	var badge_ink := UiTheme.color(&"danger")
	if badge_text == "":
		badge_text = LeagueEuropeTies.arrival_label(tie.get("arrival", {}))
		badge_ink = UiTheme.color(&"uecl")
	if followed:
		tail.add_theme_color_override("font_color", UiTheme.color(&"ink"))
		WikiText.right(tail, "FOLLOWED", rect.size.x - 8.0, bottom)
	elif badge_text != "":
		tail.add_theme_color_override("font_color", badge_ink)
		WikiText.right(tail, badge_text, rect.size.x - 8.0, bottom)
	else:
		var status := LeagueEuropeStage._status(tie)
		tail.add_theme_color_override("font_color",
			UiTheme.color(&"gold") if status == ChromeRhythm.PLAY else UiTheme.color(&"dim"))
		WikiText.right(tail, status, rect.size.x - 8.0, bottom)
	var agg := panel.get_node("Agg") as Label
	agg.visible = not followed
	if agg.visible:
		var legs := LeagueEuropeStage._legs(tie)
		var total := str(tie.get("agg", "—"))
		WikiText.fill(agg, ("AGG " + total + "  ·  " + legs) if legs != "" else "AGG " + total,
			Vector2(8.0, bottom), maxf(rect.size.x - 90.0, 0.0))
