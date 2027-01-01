class_name WikiSquadPickerPaint
extends RefCounted


static func paint(screen: Object, view: WikiChromeView, vp: Vector2,
		built: Dictionary, state: Dictionary, scroll: float, usable: float) -> void:
	var panel: Rect2 = built["panel"]
	WikiPickerChrome.paint_scrim_and_panel(view, vp, panel, UiChrome.C_PANEL, usable)
	WikiPickerChrome.paint_header(view, built, "SQUAD COLUMNS", "CLOSE", WikiChrome.TEXT,
		screen.mouse)
	_paint_presets(view, built, WikiSquadColumns.preset_of(state), screen.mouse)
	var content: Rect2 = built["content"]
	_paint_rows(view, built, content, screen.mouse)
	WikiPickerChrome.paint_track(view, content.position.x + content.size.x + 4.0, content,
		float(built["content_h"]), float(built["max_scroll"]), scroll)
	WikiPickerChrome.paint_footer(view, built, "Changes apply and save at once",
		WikiChrome.DIM)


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
			name.to_upper(), &"label", true, ink)


static func _paint_rows(view: WikiChromeView, built: Dictionary, content: Rect2,
		hover: Vector2) -> void:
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
			var role: StringName = &"label" if kind == "title" else &"caption"
			var ink: Color = UiTheme.color(&"gold") if kind == "title" else WikiChrome.DIM
			view.label(Vector2(content.position.x, title_baseline),
				WikiChrome.fit(UiTypography.font(role), str(item["text"]), role, content.size.x),
				role, true, ink)
			continue
		if full.has_point(hover) and content.has_point(hover):
			view.fill(full.intersection(content), WikiRowPaint.chip(0.55))
		_paint_option(view, item, full, content)


static func _paint_option(view: WikiChromeView, item: Dictionary, full: Rect2,
		content: Rect2) -> void:
	var baseline: float = full.position.y + full.size.y * 0.64
	if baseline < content.position.y + 2.0 or baseline > content.end.y:
		return
	var pinned := bool(item.get("pinned", false))
	var on := bool(item.get("on", false))
	var right_text: String = "PINNED · ON" if pinned else ("[x]" if on else "[ ]")
	var role: StringName = &"label"
	var font: Font = UiTypography.font(role)
	var px := UiTypography.size(role)
	var right_w: float = font.get_string_size(right_text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		px).x + 14.0
	var room: float = maxf(content.size.x - 24.0 - right_w, 10.0)
	var head := WikiChrome.fit(font, str(item["head"]), role, room)
	var head_ink: Color = WikiChrome.DIM if pinned else WikiChrome.TEXT
	view.label(Vector2(content.position.x + 10.0, baseline), head, role, true, head_ink)
	var hint := str(item.get("hint", ""))
	if hint != "":
		var used: float = font.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if used + 16.0 < room:
			var sub_role: StringName = &"caption"
			view.label(Vector2(content.position.x + 10.0 + used + 10.0, baseline),
				WikiChrome.fit(UiTypography.font(sub_role), hint, sub_role, room - used - 12.0),
				sub_role, false, WikiChrome.DIM)
	var state_ink: Color = UiTheme.color(&"gold") if on and not pinned else WikiChrome.DIM
	view.text_right(content.position.x + content.size.x - 8.0, baseline, right_text, role,
		true, state_ink)
