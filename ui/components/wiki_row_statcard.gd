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
	var baseline := pad_y + 14.0
	var label := WikiChrome.fit(UiTheme.bold(), str(row.get("label", "")), 11,
		maxf(right - left - 80.0, 1.0))
	WikiRowPaint.text(parent, "Label", 11, true, UiTheme.color(&"dim"), label,
		Vector2(left, baseline), maxf(right - left - 80.0, 1.0))
	var arrow_w := WikiText.width(UiTheme.bold(), "▲", 11)
	WikiRowPaint.text_right(parent, "Arrow", 11, true, UiTheme.color(&"gold"), "▲",
		right, baseline)
	WikiRowPaint.text_right(parent, "Value", 13, true, UiTheme.color(&"text"),
		str(row.get("value", "")), maxf(right - arrow_w - 6.0, left + 20.0), baseline)
	var y := pad_y + float(row.get("header_h", 24.0)) + gap
	var text_w := maxf(parent.size.x - pad_x * 2.0, 1.0)
	y = _para(parent, "Meaning", y, text_w, float(row.get("meaning_h", 0.0)),
		11, false, UiTheme.color(&"text"), str(row.get("meaning", "")))
	y += gap
	y = _para(parent, "Compare", y, text_w, float(row.get("compare_h", 0.0)),
		10, true, UiTheme.color(&"soft"), str(row.get("compare", "")))
	y += gap
	_para(parent, "Distribution", y, text_w, float(row.get("dist_h", 0.0)),
		10, true, UiTheme.color(&"dim"), str(row.get("distribution", "")))


static func _para(parent: Control, node_name: String, top: float, width: float,
		height: float, px: int, bold: bool, ink: Color, text: String) -> float:
	var node := WikiText.label(parent, node_name, px, bold, ink)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	node.clip_text = false
	node.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	node.position = Vector2(12.0, top)
	node.size = Vector2(width, maxf(height, 1.0))
	node.text = text
	return top + height
