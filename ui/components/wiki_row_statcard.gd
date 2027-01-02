class_name WikiRowStatCard
extends RefCounted


static func paint(parent: Control, row: Dictionary, _palette: Dictionary = {}) -> void:
	WikiText.panel(parent, "CardBg", UiTheme.color(&"panel_light"), Vector2.ZERO,
		parent.size, 8, Color(1, 1, 1, 0.10), 1)
	WikiText.block(parent, "Accent", UiTheme.color(&"gold"), Vector2.ZERO,
		Vector2(3.0, parent.size.y))
	var pad_x := float(row.get("pad_x", WikiStatBlock.PAD_X))
	var pad_y := float(row.get("pad_y", WikiStatBlock.PAD_Y))
	var gap := float(row.get("gap", WikiStatBlock.GAP))
	var header_h := float(row.get("header_h", WikiStatBlock.header_height()))
	var left := pad_x
	var right := parent.size.x - pad_x
	var baseline := pad_y + ChromeRhythm.row_baseline(header_h, UiTheme.bold(),
		WikiStatBlock.VALUE_ROLE)
	var label := WikiChrome.fit(UiTheme.bold(), str(row.get("label", "")),
		WikiStatBlock.LABEL_ROLE, maxf(right - left - 80.0, 1.0))
	WikiRowPaint.text(parent, "Label", WikiStatBlock.LABEL_ROLE, true,
		UiTheme.color(&"dim"), label, Vector2(left, baseline),
		maxf(right - left - 80.0, 1.0))
	var arrow_w := WikiText.width(UiTheme.bold(), "▲", WikiStatBlock.LABEL_ROLE)
	WikiRowPaint.text_right(parent, "Arrow", WikiStatBlock.LABEL_ROLE, true,
		UiTheme.color(&"gold"), "▲", right, baseline)
	WikiRowPaint.text_right(parent, "Value", WikiStatBlock.VALUE_ROLE, true,
		UiTheme.color(&"text"), str(row.get("value", "")),
		maxf(right - arrow_w - 6.0, left + 20.0), baseline)
	var y := pad_y + header_h + gap
	var text_w := maxf(parent.size.x - pad_x * 2.0, 1.0)
	y = _para(parent, "Meaning", y, pad_x, text_w, float(row.get("meaning_h", 0.0)),
		WikiStatBlock.MEANING_ROLE, UiTheme.color(&"text"), str(row.get("meaning", "")))
	y += gap
	y = _para(parent, "Compare", y, pad_x, text_w, float(row.get("compare_h", 0.0)),
		WikiStatBlock.LINE_ROLE, UiTheme.color(&"soft"), str(row.get("compare", "")))
	y += gap
	_para(parent, "Distribution", y, pad_x, text_w, float(row.get("dist_h", 0.0)),
		WikiStatBlock.LINE_ROLE, UiTheme.color(&"dim"), str(row.get("distribution", "")))


static func _para(parent: Control, node_name: String, top: float, pad_x: float,
		width: float, height: float, role: StringName, ink: Color, text: String) -> float:
	var node := WikiText.label(parent, node_name, role, false, ink)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	node.clip_text = false
	node.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	node.position = Vector2(pad_x, top)
	node.size = Vector2(width, maxf(height, 1.0))
	node.text = text
	return top + height
