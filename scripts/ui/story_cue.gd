class_name StoryCue
extends Label

const PX := &"caption"
const PREFIX := "◈ "
const GAP := 8.0
const MIN_ROOM := 24.0
const BOTTOM_PAD := 6.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_text = true
	vertical_alignment = VERTICAL_ALIGNMENT_TOP
	horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	theme = UiTheme.theme()
	text = ""
	add_theme_color_override("font_color", UiTheme.color(&"soft"))
	UiTypography.apply(self, PX)
	visible = false


static func height_for() -> float:
	return ChromeRhythm.box_h(UiTypography.font(PX), PX)


static func width_for(cue: String) -> float:
	return InterestNames.width(UiTypography.font(PX), PREFIX + cue, PX)


static func fit_cue(fx: Dictionary, room: float) -> String:
	if room < MIN_ROOM:
		return ""
	var full := str(fx.get("storyline_cue", ""))
	var compact := str(fx.get("storyline_cue_compact", ""))
	if full == "" and compact == "":
		return ""
	if full != "" and width_for(full) <= room + 0.01:
		return full
	if compact != "" and width_for(compact) <= room + 0.01:
		return compact
	var base: String = compact if compact != "" else full
	if base == "":
		return ""
	var fitted := ChromeRhythm.fit(PREFIX + base, UiTypography.font(PX), PX, room)
	if not fitted.begins_with(PREFIX):
		return ""
	var cue := fitted.substr(PREFIX.length()).strip_edges()
	if cue == "" or cue == ChromeRhythm.ELLIPSIS:
		return ""
	return cue


static func subline_y(base_h: float, line_h: float, played: bool, font: Font,
		size: Variant) -> float:
	var baseline: float = ChromeRhythm.row_baseline(line_h, font, size) if line_h > 0.0 else 0.0
	var y: float = baseline + ChromeRhythm.descent(font, size) + GAP
	if not played:
		y = maxf(y, base_h + 2.0)
	return y


func show_cue(cue: String, room: float = 100000.0) -> bool:
	if cue == "":
		hide_cue()
		return false
	var shown := cue
	if width_for(shown) > room:
		var fitted := ChromeRhythm.fit(PREFIX + cue, UiTypography.font(PX), PX, room)
		if not fitted.begins_with(PREFIX):
			hide_cue()
			return false
		shown = fitted.substr(PREFIX.length()).strip_edges()
		if shown == "" or shown == ChromeRhythm.ELLIPSIS:
			hide_cue()
			return false
	text = PREFIX + shown
	UiTypography.apply(self, PX)
	add_theme_color_override("font_color", UiTheme.color(&"soft"))
	size = Vector2(minf(width_for(shown), maxf(room, 0.0)), height_for())
	visible = true
	return true


func hide_cue() -> void:
	text = ""
	visible = false


func show_fixture(fx: Dictionary, room: float) -> bool:
	return show_cue(fit_cue(fx, room), room)


func show_entry(entry: Dictionary, compact := false, room := 100000.0) -> bool:
	return show_cue(MatchStoryCopy.row_cue(entry, compact), room)


static func show_on(host: Control, fx: Dictionary, x: float, band_y: float,
		right_limit: float) -> void:
	var cue := host.get_node_or_null("StoryCue") as StoryCue
	if cue == null:
		cue = StoryCue.new()
		cue.name = "StoryCue"
		host.add_child(cue)
	if not cue.show_fixture(fx, right_limit - x):
		return
	cue.position = Vector2(x, band_y + (StoryPill.height_for() - height_for()) * 0.5)
