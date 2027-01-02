class_name WikiRowStatCard
extends RefCounted


static func paint(parent: Control, row: Dictionary, _palette: Dictionary = {}) -> void:
	WikiText.panel(parent, "CardBg", UiTheme.color(&"panel_light"), Vector2.ZERO,
		parent.size, 8, Color(1, 1, 1, 0.10), 1)
	WikiText.block(parent, "Accent", UiTheme.color(&"gold"), Vector2.ZERO,
		Vector2(3.0, parent.size.y))
	var pad_x := float(row.get("pad_x", 12.0))
	var pad_y := float(row.get("pad_y", 10.0))
	var gap := float(row.get("gap", 6.0))
	var left := pad_x
	var right := parent.size.x - pad_x
	var header_h := float(row.get("header_h", 24.0))
	var baseline := pad_y + ChromeRhythm.row_baseline(header_h, UiTheme.bold(), &"subhead")
	var value_text := str(row.get("value", ""))
	var arrow_w := WikiText.width(UiTheme.bold(), "▲", &"label")
	var value_w := WikiText.width(UiTheme.bold(), value_text, &"lead")
	var label_room := maxf(right - left - arrow_w - value_w - 14.0, 1.0)
	var label := WikiChrome.fit(UiTheme.bold(), str(row.get("label", "")), &"subhead",
		label_room)
	WikiRowPaint.text(parent, "Label", &"subhead", true, UiTheme.color(&"dim"), label,
		Vector2(left, baseline), label_room)
	WikiRowPaint.text_right(parent, "Arrow", &"label", true, UiTheme.color(&"gold"), "▲",
		right, baseline)
	WikiRowPaint.text_right(parent, "Value", &"lead", true, UiTheme.color(&"text"),
		value_text, maxf(right - arrow_w - 6.0, left + 20.0), baseline)
	var y := pad_y + header_h + gap
	var text_w := maxf(parent.size.x - pad_x * 2.0, 1.0)
	y = _para(parent, "Meaning", y, text_w, float(row.get("meaning_h", 0.0)),
		&"body", false, UiTheme.color(&"text"), str(row.get("meaning", "")))
	y += gap
	y = _para(parent, "Compare", y, text_w, float(row.get("compare_h", 0.0)),
		&"caption", true, UiTheme.color(&"soft"), str(row.get("compare", "")))
	y += gap
	_para(parent, "Distribution", y, text_w, float(row.get("dist_h", 0.0)),
		&"caption", true, UiTheme.color(&"dim"), str(row.get("distribution", "")))


static func _para(parent: Control, node_name: String, top: float, width: float,
		height: float, role: StringName, bold: bool, ink: Color, text: String) -> float:
	var node := WikiText.label(parent, node_name, role, bold, ink)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	node.clip_text = false
	node.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	node.position = Vector2(12.0, top)
	node.size = Vector2(width, maxf(height, 1.0))
	node.text = text
	return top + height
