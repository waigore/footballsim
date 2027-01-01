class_name WikiChrome
extends RefCounted


const PANEL := UiChrome.C_PANEL
const PANEL_LIGHT := UiChrome.C_PANEL_LIGHT
const BORDER := UiChrome.C_BORDER
const TEXT := UiChrome.C_TEXT
const DIM := UiChrome.C_SOFT
const GOLD := UiChrome.C_GOLD


static func text_size(size_px: int) -> int:
	return UiTypography.legacy_size(size_px)


static func _px(role: Variant) -> int:
	if role is StringName or role is String:
		return UiTypography.size(StringName(role))
	return UiTypography.legacy_size(int(role))


static func fit(font: Font, s: String, size: Variant, width: float) -> String:
	var px := _px(size)
	if font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
		return s
	var kept := s
	while kept.length() > 1 and font.get_string_size(kept + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		kept = kept.substr(0, kept.length() - 1)
	return kept + "…"
