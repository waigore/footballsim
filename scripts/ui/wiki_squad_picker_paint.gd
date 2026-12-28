class_name WikiSquadPickerPaint
extends RefCounted


static func paint(screen: Object, view: WikiChromeView, vp: Vector2,
		built: Dictionary, state: Dictionary, scroll: float) -> void:
	var panel: Rect2 = built["panel"]
	var usable: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	view.fill(Rect2(0.0, panel.position.y, vp.x, maxf(usable - panel.position.y, 0.0)),
		UiTheme.color(&"scrim"))
	view.panel(panel, UiChrome.C_PANEL, 8, Color(1.0, 1.0, 1.0, 0.18), 1)
	var inner_x: float = built["inner_x"]
	var hdr_y: float = built["hdr_y"]
	var hdr_h: float = built["hdr_h"]
	view.label(Vector2(inner_x + 2.0, hdr_y + hdr_h * 0.64), "SQUAD COLUMNS", 13, true,
		WikiChrome.TEXT)
	var close_rect: Rect2 = built["close"]
	view.button(close_rect, "CLOSE", 12, close_rect.has_point(screen.mouse), false)
	_paint_presets(view, built, WikiSquadColumns.preset_of(state), screen.mouse)
	var content: Rect2 = built["content"]
	_paint_rows(view, built, content, screen.mouse)
	_paint_track(view, built, content, scroll)
	var footer: String = "Changes apply and save at once"
	view.label(Vector2(inner_x, float(built["footer_y"]) + 12.0),
		WikiChrome.fit(UiTheme.medium(), footer, 10, maxf(float(built["inner_w"]) - 8.0, 20.0)),
		10, false, WikiChrome.DIM)


static func _paint_presets(view: WikiChromeView, built: Dictionary, active: String,
		hover: Vector2) -> void:
	for raw in built["presets"]:
		var preset: Dictionary = raw
		var rect: Rect2 = preset["rect"]
		var name := str(preset["name"])
		var on := active == name.to_upper()
		var hovered := rect.has_point(hover)
		var colour: Color = Color(UiTheme.color(&"gold"), 0.18) if on \
			else WikiRowPaint.chip(hovered)
		var border: Color = Color(UiTheme.color(&"gold"), 0.65) if on \
			else Color(1.0, 1.0, 1.0, 0.10)
		view.panel(rect, colour, 6, border, 1)
		var ink: Color = UiTheme.color(&"gold") if on \
			else (WikiChrome.TEXT if hovered else WikiChrome.DIM)
		view.text_center(rect.get_center().x, rect.position.y + rect.size.y * 0.64,
			name.to_upper(), 11, true, ink)


static func _paint_rows(view: WikiChromeView, built: Dictionary, content: Rect2,
		hover: Vector2) -> void:
	var font: Font = UiTheme.bold()
	for raw in built["items"]:
		var item: Dictionary = raw
		var full: Rect2 = item["full"]
		if full.end.y <= content.position.y or full.position.y >= content.end.y:
			continue
		var kind := str(item["kind"])
		if kind == "title" or kind == "sub":
			var title_baseline: float = full.position.y + full.size.y * 0.72
			if title_baseline - 10.0 < content.position.y or title_baseline > content.end.y:
				continue
			var size: int = 11 if kind == "title" else 10
			var title_ink: Color = UiTheme.color(&"gold") if kind == "title" \
				else WikiChrome.DIM
			view.label(Vector2(content.position.x, title_baseline),
				WikiChrome.fit(font, str(item["text"]), size, content.size.x), size, true,
				title_ink)
			continue
		if full.has_point(hover) and content.has_point(hover):
			view.fill(full.intersection(content), WikiRowPaint.chip(0.55))
		_paint_option(view, item, full, content, font)


static func _paint_option(view: WikiChromeView, item: Dictionary, full: Rect2, content: Rect2,
		font: Font) -> void:
	var baseline: float = full.position.y + full.size.y * 0.64
	if baseline < content.position.y + 2.0 or baseline > content.end.y:
		return
	var pinned := bool(item.get("pinned", false))
	var on := bool(item.get("on", false))
	var right_text: String = "PINNED · ON" if pinned else ("[x]" if on else "[ ]")
	var right_w: float = font.get_string_size(right_text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		ChromeDensity.read_size(11)).x + 14.0
	var room: float = maxf(content.size.x - 24.0 - right_w, 10.0)
	var head := WikiChrome.fit(font, str(item["head"]), 11, room)
	var head_ink: Color = WikiChrome.DIM if pinned else WikiChrome.TEXT
	view.label(Vector2(content.position.x + 10.0, baseline), head, 11, true, head_ink)
	var hint := str(item.get("hint", ""))
	if hint != "":
		var used: float = font.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1,
			ChromeDensity.read_size(11)).x
		if used + 16.0 < room:
			view.label(Vector2(content.position.x + 10.0 + used + 10.0, baseline),
				WikiChrome.fit(UiTheme.medium(), hint, 9, room - used - 12.0), 9, false,
				WikiChrome.DIM)
	var state_ink: Color = UiTheme.color(&"gold") if on and not pinned else WikiChrome.DIM
	view.text_right(content.position.x + content.size.x - 8.0, baseline, right_text, 11,
		true, state_ink)


static func _paint_track(view: WikiChromeView, built: Dictionary, content: Rect2,
		scroll: float) -> void:
	var max_scroll: float = built["max_scroll"]
	if max_scroll <= 0.01:
		return
	var track := Rect2(content.position.x + content.size.x + 4.0, content.position.y,
		3.0, content.size.y)
	view.fill(track, Color(1.0, 1.0, 1.0, 0.07))
	var frac: float = clampf(content.size.y / maxf(float(built["content_h"]), 1.0), 0.08, 1.0)
	var thumb_h: float = maxf(track.size.y * frac, 12.0)
	var offset: float = clampf(scroll / maxf(max_scroll, 0.001), 0.0, 1.0)
	view.fill(Rect2(track.position.x, track.position.y + (track.size.y - thumb_h) * offset,
		3.0, thumb_h), Color(1.0, 1.0, 1.0, 0.34))
