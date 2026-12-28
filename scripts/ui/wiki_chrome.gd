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
