class_name LeagueRegionHead
extends Control


const LABEL_SIZE := 10
const SUMMARY_SIZE := 10
const CHEVRON_SIZE := 10
const CHEVRON_MIN_W := 12.0
const CHEVRON_GAP := 4.0
const SUMMARY_GAP := 8.0
const RULE_DROP := 4.0

var expanded := true
var label := ""
var summary := ""
var rule_w := 0.0

var _chevron: Label = null
var _label: Label = null
var _summary: Label = null
var _rule: ColorRect = null


func _init() -> void:
	name = "RegionHead"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	clip_contents = false
	_chevron = WikiText.label(self, "Chevron", ChromeDensity.read_size(CHEVRON_SIZE), true,
		UiTheme.color(&"gold"))
	_chevron.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chevron.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label = WikiText.label(self, "Label", ChromeDensity.read_size(LABEL_SIZE), true,
		UiTheme.color(&"gold"))
	_label.clip_text = true
	_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_summary = WikiText.label(self, "Summary", ChromeDensity.read_size(SUMMARY_SIZE), false,
		UiTheme.color(&"dim"))
	_summary.clip_text = false
	_summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_rule = WikiText.block(self, "Rule", UiTheme.color(&"border"), Vector2.ZERO,
		Vector2(0.0, 1.0))


func setup(next_label: String, next_summary: String, is_expanded: bool) -> void:
	label = next_label
	summary = next_summary
	expanded = is_expanded
	_chevron.text = "▾" if expanded else "▸"
	_layout()


func settle(rect: Rect2, rule_width: float) -> void:
	position = rect.position
	size = rect.size
	rule_w = rule_width
	visible = true
	_layout()


func _layout() -> void:
	_chevron.add_theme_font_size_override("font_size", ChromeDensity.read_size(CHEVRON_SIZE))
	_label.add_theme_font_size_override("font_size", ChromeDensity.read_size(LABEL_SIZE))
	_summary.add_theme_font_size_override("font_size", ChromeDensity.read_size(SUMMARY_SIZE))
	var bold := UiTheme.bold()
	var chevron_w := maxf(CHEVRON_MIN_W,
		maxf(_measure(_chevron, "▾"), _measure(_chevron, "▸")) + 2.0)
	var h := size.y
	_chevron.position = Vector2.ZERO
	_chevron.size = Vector2(chevron_w, h)
	var label_x := chevron_w + CHEVRON_GAP
	var summary_w := _measure(_summary, summary)
	var lane_w := maxf(size.x - label_x, 0.0)
	var label_max := maxf(lane_w - summary_w - SUMMARY_GAP, 0.0) if summary != "" else lane_w
	var fitted := LeagueColumns.fit_name(label, bold, LABEL_SIZE, label_max) \
		if summary != "" else label
	var label_w := minf(_measure(_label, fitted), label_max)
	_label.text = fitted
	_label.position = Vector2(label_x, 0.0)
	_label.size = Vector2(label_w, h)
	_summary.text = summary
	_summary.position = Vector2(label_x + label_w + SUMMARY_GAP, 0.0)
	_summary.size = Vector2(summary_w, h)
	_summary.visible = summary != ""
	_rule.position = Vector2(0.0, h + RULE_DROP)
	_rule.size = Vector2(maxf(rule_w, 0.0), 1.0)


static func _measure(leaf: Label, text: String) -> float:
	if text == "":
		return 0.0
	var font: Font = leaf.get_theme_font("font")
	if font == null:
		return 0.0
	var px: int = leaf.get_theme_font_size("font_size")
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
