class_name WikiChrome
extends RefCounted


const PANEL := UiChrome.C_PANEL
const PANEL_LIGHT := UiChrome.C_PANEL_LIGHT
const BORDER := UiChrome.C_BORDER
const TEXT := UiChrome.C_TEXT
const DIM := UiChrome.C_SOFT
const GOLD := UiChrome.C_GOLD


static func text_size(size_px: int) -> int:
	return ChromeDensity.read_size(size_px)


static func fit(font: Font, s: String, size_px: int, width: float) -> String:
	var px := text_size(size_px)
	if font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
		return s
	var kept := s
	while kept.length() > 1 and font.get_string_size(kept + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		kept = kept.substr(0, kept.length() - 1)
	return kept + "…"


static func footer_hint(touch: bool, can_open: bool, can_scroll: bool,
		strip_more: bool = false) -> String:
	var parts: Array = []
	if can_open:
		parts.append("TAP A ROW TO OPEN" if touch else "CLICK A ROW TO OPEN")
	if not touch:
		parts.append("ESC BACK")
	if can_scroll:
		parts.append("DRAG TO SCROLL" if touch else "WHEEL, DRAG OR KEYS SCROLL")
	if strip_more:
		parts.append("SWIPE THE STRIP" if touch else "DRAG THE STRIP")
	return "  ·  ".join(PackedStringArray(parts))
