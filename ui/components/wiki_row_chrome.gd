class_name WikiRowChrome
extends RefCounted


static func paint(parent: Control, kind: String, row: Dictionary, hovered: bool,
		followed: Dictionary, palette: Dictionary = {}) -> void:
	var pal := palette if not palette.is_empty() else WikiClubPalette.neutral()
	match kind:
		"section":
			_section(parent, row, pal)
		"note":
			_note(parent, row)
		"kv":
			WikiKvChrome.paint(parent, row, pal)
		"facts":
			_facts(parent, row)
		"fact":
			_facts(parent, row)
		"bar":
			WikiBarChrome.paint(parent, row, pal)
		"drawer":
			WikiBarChrome.drawer(parent, row, pal)
		"chip":
			_chip(parent, row, hovered, followed)
		"door":
			_door(parent, row, hovered, pal)


static func _section(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var h: float = WikiBodyLayout.SECTION_COMPACT_H \
		if parent.size.y <= WikiBodyLayout.SECTION_COMPACT_H \
		else parent.size.y
	var themed := bool(palette.get("themed", false))
	var tick: Color = palette.get("ink", UiTheme.color(&"gold")) if themed \
		else UiTheme.color(&"gold")
	var rule: Color = Color(palette.get("bar", UiTokens.C_GOLD), 0.22) if themed \
		else Color(1, 1, 1, 0.07)
	WikiText.block(parent, "Accent", tick,
		Vector2(0.0, h * 0.4), Vector2(3.0, 12.0))
	var room: float = float(row.get("label_room", parent.size.x - 12.0))
	var baseline: float = h * 0.74 if h <= WikiBodyLayout.SECTION_H else h * 0.5 + 7.2
	if room > 0.0:
		var heading_role: StringName = StringName(row.get("heading_role", &"section"))
		var shown := WikiChrome.fit(UiTheme.bold(), str(row["text"]), heading_role, room)
		WikiRowPaint.text(parent, "Label", heading_role, true, UiTheme.color(&"dim"),
			shown, Vector2(12.0, baseline), room)
	WikiText.block(parent, "Rule", rule,
		Vector2(0.0, h - 2.0), Vector2(parent.size.x, 1.0))
	var action: Dictionary = row.get("action", {})
	if action.is_empty():
		return
	var rect: Rect2 = action.get("rect", Rect2())
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var accent: Color = palette.get("active", UiTheme.color(&"gold")) if themed \
		else UiTheme.color(&"gold")
	WikiText.panel(parent, "Action", Color(accent, 0.14), rect.position, rect.size, 4,
		Color(accent, 0.6), 1)
	var label := WikiText.label(parent, "ActionLabel", &"caption",
		true, accent)
	label.text = str(action.get("text", ""))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = rect.position
	label.size = rect.size


static func _note(parent: Control, row: Dictionary) -> void:
	WikiText.wrapped(parent, "Label", &"caption", false, UiTheme.color(&"dim"),
		str(row["text"]), Vector2(2.0, 3.0),
		Vector2(maxf(parent.size.x - 2.0, 1.0), maxf(parent.size.y - 3.0, 1.0)))


static func _facts(parent: Control, row: Dictionary) -> void:
	var label := str(row.get("label", ""))
	var value := str(row.get("value", ""))
	if bool(row.get("stack", false)):
		var label_lines := WikiWrap.lines(UiTheme.bold(), label, &"caption", parent.size.x)
		var label_h := float(label_lines) * WikiBodyLayout.FACT_LABEL_H
		WikiText.wrapped(parent, "Label", &"caption", true, UiTheme.color(&"dim"),
			label, Vector2.ZERO, Vector2(parent.size.x, label_h))
		WikiText.wrapped(parent, "Value", &"meta", true, UiTheme.color(&"text"), value,
			Vector2(0.0, label_h),
			Vector2(parent.size.x, maxf(parent.size.y - label_h, 1.0)))
		return
	var label_w := float(row.get("label_w", 0.0))
	WikiText.wrapped(parent, "Label", &"caption", true, UiTheme.color(&"dim"),
		label, Vector2.ZERO, Vector2(maxf(label_w, 1.0), parent.size.y))
	WikiText.wrapped(parent, "Value", &"meta", true, UiTheme.color(&"text"), value,
		Vector2(label_w + 8.0, 0.0),
		Vector2(maxf(parent.size.x - label_w - 8.0, 1.0), parent.size.y))


static func _chip(parent: Control, row: Dictionary, hovered: bool,
		followed: Dictionary) -> void:
	var accent := WikiRowPaint.accent(row, WikiRowPaint.chip_accent())
	WikiText.block(parent, "Bg", WikiRowPaint.chip(hovered), Vector2.ZERO, parent.size)
	WikiText.block(parent, "Stripe", accent, Vector2.ZERO, Vector2(4.0, parent.size.y))
	var chip_id := str((row.get("target", {}) as Dictionary).get("id", ""))
	var ink: Color = UiTheme.color(&"gold") if followed.has(chip_id) \
		else UiTheme.color(&"text")
	var tex: Texture2D = row.get("flag", null) as Texture2D
	var lead: float = EntityLabel.flag_at(parent, 0,
		Vector2(10.0, (parent.size.y - 12.0) * 0.5), 12.0, tex)
	EntityLabel.settle_flags(parent, 1 if tex != null else 0)
	var shown := WikiChrome.fit(UiTheme.bold(), str(row["text"]), &"body",
		parent.size.x - 22.0 - lead)
	WikiRowPaint.text(parent, "Label", &"body", true, ink, shown,
		Vector2(14.0 + lead,
			ChromeRhythm.row_baseline(parent.size.y, UiTheme.bold(), &"body")),
		parent.size.x - 22.0 - lead)


static func _door(parent: Control, row: Dictionary, hovered: bool,
		palette: Dictionary) -> void:
	var accent: Color = palette.get("active", WikiChrome.GOLD) \
		if bool(palette.get("themed", false)) else WikiRowPaint.accent(row, WikiChrome.GOLD)
	var on := bool(row.get("on", false))
	if on:
		WikiText.panel(parent, "Fill", Color(accent, 0.16), Vector2.ZERO, parent.size, 0,
			Color(accent, 0.55), 1)
	else:
		WikiText.panel(parent, "Fill", WikiRowPaint.chip(hovered), Vector2.ZERO,
			parent.size, 0, Color(1, 1, 1, 0.07), 1)
	var ink: Color = accent if on or hovered else Color(0.62, 0.71, 0.76)
	var font: Font = UiTheme.bold()
	var text := str(row.get("text", ""))
	var room: float = maxf(parent.size.x - 8.0, 1.0)
	var shown := WikiChrome.fit(font, text, &"label", room)
	var label_px: int = UiTypography.size(&"label")
	var w: float = font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, label_px).x
	w = minf(w, maxf(parent.size.x - 8.0, 1.0))
	var font_h: float = font.get_height(label_px)
	var label := WikiText.label(parent, "Label", &"label", true, ink)
	label.text = shown
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.position = Vector2(clampf((parent.size.x - w) * 0.5, 0.0,
		maxf(parent.size.x - w, 0.0)), maxf((parent.size.y - font_h) * 0.5, 0.0))
	label.size = Vector2(w, font_h)
