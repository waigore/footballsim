class_name LeagueTableChrome
extends RefCounted


const BANDS := LeagueTableBands.BANDS
const ASIA_BANDS := LeagueTableBands.ASIA_BANDS
const RULES_W := 96.0
const SEARCH_RIGHT_W := 140.0
const ACTION_GAP := 8.0
const ACTION_MIN := 44.0
const ACTION_EDGE := 24.0


static func header_right(vp: Vector2, touch: bool, has_finals: bool) -> float:
	var right: float = LeagueExtra.primary_right(vp, SEARCH_RIGHT_W, touch)
	right += LeagueExtra.primary_right(vp, RULES_W, touch)
	right += LeagueExtra.primary_right(vp, RULES_W, touch)
	if has_finals:
		right += LeagueExtra.primary_right(vp, RULES_W, touch)
	return right


static func header_actions(vp: Vector2, touch: bool, has_finals: bool) -> Dictionary:
	var count := 3 if has_finals else 2
	var right: float = vp.x - ACTION_EDGE
	var guard: float = LeagueExtra.back_rect(touch).end.x
	var nav: Rect2 = LeagueExtra.nav_rect(vp, touch)
	if nav.size.x > 0.0:
		guard = maxf(guard, nav.end.x)
	if touch:
		var search: Rect2 = LeagueExtra.search_door_rect(vp, false)
		if search.size.x > 0.0:
			guard = maxf(guard, search.end.x)
	guard += ACTION_GAP
	var width := RULES_W
	var room: float = right - guard
	var fit: float = (room - ACTION_GAP * float(count - 1)) / float(count)
	width = clampf(fit, ACTION_MIN, RULES_W)
	var total: float = width * float(count) + ACTION_GAP * float(count - 1)
	var left: float = maxf(right - total, guard)
	var y: float = LeagueExtra.back_rect(touch).position.y
	var h: float = LeagueExtra.back_rect(touch).size.y
	var rules := Rect2(left + total - width, y, width, h)
	var detail := Rect2(rules.position.x - ACTION_GAP - width, y, width, h)
	var finals := Rect2(detail.position.x - ACTION_GAP - width, y, width, h)
	return {"rules": rules, "detail": detail, "finals": finals}
const SHORT_LABELS := ["UCL", "UEL", "UECL", "REL"]
const WIDE_LABELS := ["UCL", "UEL", "UECL", "RELEGATION"]


static func bands_for(rules: Dictionary, competition_id: String = "") -> Array:
	return LeagueTableBands.bands_for(rules, competition_id)


static func zone_for(row: Dictionary, rules: Dictionary, competition_id: String = "") -> String:
	return LeagueTableBands.zone_for(row, rules, competition_id)


static func asia_places(rules: Dictionary) -> Array:
	return LeagueTableBands.asia_places(rules)


static func labels_for(bands: Array, short: bool, competition_id: String = "") -> Array:
	return LeagueTableBands.labels_for(bands, short, competition_id)

const SENTENCE_VP := 760.0
const GAP := 8.0
const LEGEND_SIZE := &"caption"
const PHONE_LEGEND_SIZE := &"caption"
const SENTENCE_SIZE := &"caption"
const NOTICE_SIZE := &"caption"
const NOTICE_AIR := 4.0


static func notice_lines(text: String, font: Font, width: float,
		px: Variant = NOTICE_SIZE) -> Array:
	var out: Array = []
	var line := ""
	for raw in text.split(" ", false):
		var word := str(raw)
		var probe := word if line == "" else line + " " + word
		if line != "" and UiChrome.text_width(font, probe, px) > maxf(width, 20.0):
			out.append(line)
			line = word
		else:
			line = probe
	if line != "":
		out.append(line)
	return out


static func legend_height() -> float:
	return maxf(12.0, ChromeRhythm.box_h(UiTheme.bold(), LEGEND_SIZE))


static func header_h(vp: Vector2) -> float:
	if narrow(vp):
		return LeagueChrome.HEADER + legend_height() + ChromeRhythm.CLEAR * 2.0
	return LeagueChrome.HEADER


static func hairline_y(vp: Vector2) -> float:
	return header_h(vp) - ChromeRhythm.CLEAR


static func legend_rect(vp: Vector2, touch := false, bar_shown := true) -> Rect2:
	if narrow(vp):
		return Rect2(24.0, LeagueChrome.HEADER, vp.x - 48.0, legend_height())
	var floor_y: float = StatusBarLayout.content_bottom(vp, DisplayCaps.safe_bottom(vp),
		UiTheme.medium(), bar_shown)
	var row_top: float = floor_y - LeagueTableLayout.mode_row_h(touch)
	var h := legend_height()
	return Rect2(24.0, maxf(row_top - ChromeRhythm.CLEAR - h, 0.0), vp.x - 48.0, h)


static func notice_rect(vp: Vector2, lines: int, touch := false,
		bar_shown := true) -> Rect2:
	if lines <= 0:
		return Rect2()
	var width := vp.x - 48.0
	var height: float = float(lines) * float(UiTypography.size(NOTICE_SIZE) + 3)
	var fixed_top: float
	if narrow(vp):
		var floor_y: float = StatusBarLayout.content_bottom(vp, DisplayCaps.safe_bottom(vp),
			UiTheme.medium(), bar_shown)
		fixed_top = floor_y - LeagueTableLayout.mode_row_h(touch)
	else:
		fixed_top = legend_rect(vp, touch, bar_shown).position.y
	var bottom: float = maxf(fixed_top - ChromeRhythm.CLEAR, height)
	return Rect2(24.0, bottom - height, width, height)


static func notice_reserve(text: String, font: Font, vp: Vector2, touch := false,
		bar_shown := true) -> float:
	if text == "":
		return 0.0
	var lines := notice_lines(text, font, vp.x - 48.0)
	var box := notice_rect(vp, lines.size(), touch, bar_shown)
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	return maxf(floor_y - box.position.y + ChromeRhythm.CLEAR, 0.0)


static func narrow(vp: Vector2) -> bool:
	return vp.x < LeagueTableStrips.NARROW_VP


static func caption(view: Dictionary, label: String) -> String:
	var parts: Array = []
	if str(view.get("name", "")) != "":
		parts.append(str(view.get("name", "")))
	if label != "":
		parts.append(label)
	if str(view.get("detail", "")) == "fast":
		parts.append("[FAST]")
	return " · ".join(PackedStringArray(parts))


static func fast_notice(vp: Vector2) -> String:
	if narrow(vp):
		return "FAST SIM · FOLLOW A CLUB OR WATCH FOR FULL DETAIL"
	return "FAST SIM · SUMMARY RESULTS — FOLLOW A CLUB OR MARK WATCH FOR FULL DETAIL"

# gd-tools: no cover start


static func draw(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		hints: DateHints) -> void:
	var date := str(view.get("date", ""))
	var label := FixtureCalendar.day_label(date)
	var touch := bool(view.get("touch", false))
	var bar_shown := bool(view.get("bar_shown", true))
	var right: float = header_right(vp, touch,
		(view.get("rules", {}) as Dictionary).has("finals"))
	var band: Dictionary = LeagueExtra.header(c, vp, fonts, "LEAGUE TABLE", caption(view, label),
		right, true, touch, true, hairline_y(vp))
	var actions: Dictionary = header_actions(vp, touch,
		(view.get("rules", {}) as Dictionary).has("finals"))
	var rules_box: Rect2 = actions["rules"]
	UiChrome.panel(c, {}, rules_box, UiChrome.C_PANEL_LIGHT, 7)
	UiChrome.text_c(c, rules_box.get_center().x, rules_box.position.y + rules_box.size.y * 0.5 + 5.0,
		"RULES", &"meta", UiChrome.C_TEXT, fonts["bold"])
	var caption_box: Rect2 = band["caption_rect"]
	if date != "" and caption_box != Rect2():
		hints.add(DateHints.strip_right(fonts["bold"], label, caption_box.end.x, 34.0,
			&"caption"), date)
	var comps: Array = view.get("competitions", [])
	if comps.size() > 1 or LeagueTableStrips.has_fast(comps):
		var filter := str(view.get("filter", "all"))
		var shown := LeagueTableStrips.visible_comps(comps, filter)
		var current := LeagueTableStrips.current_tab(shown, str(view.get("league_tab", "")))
		var tabs := LeagueTableStrips.tabs(comps, current, vp,
			float(view.get("tab_scroll", 0.0)), false, filter, touch)
		var tab_view: Rect2 = tabs["view"]
		for item in tabs["items"] as Array:
			if str(item.get("kind", "")) != "choice":
				continue
			var chip: Rect2 = item["rect"]
			if chip.intersects(tab_view):
				hints.add_text(chip.intersection(tab_view), str(item.get("hint", "")), true)
	var spot := legend_rect(vp, touch, bar_shown)
	var rules: Dictionary = view.get("rules", {})
	var competition_id := str(view.get("league_tab", ""))
	_legend(c, spot, fonts, bands_for(rules, competition_id), competition_id, narrow(vp))
	var notice := str(view.get("notice", ""))
	if notice != "":
		var lines := notice_lines(notice, fonts["med"], vp.x - 48.0)
		var notice_box := notice_rect(vp, lines.size(), touch, bar_shown)
		var base: float = notice_box.position.y + ChromeRhythm.ascent(fonts["med"], NOTICE_SIZE)
		for i in range(lines.size()):
			UiChrome.text(c, Vector2(24.0, base + float(i) * float(UiTypography.size(NOTICE_SIZE) + 3)),
				str(lines[i]), NOTICE_SIZE, UiChrome.C_GOLD, fonts["bold"])


static func _legend(c: CanvasItem, strip: Rect2, fonts: Dictionary, bands: Array,
		competition_id: String = "", short: bool = false) -> void:
	var labels: Array = labels_for(bands, short, competition_id)
	var size: Variant = PHONE_LEGEND_SIZE if short else LEGEND_SIZE
	var bold: Font = fonts["bold"]
	var swatch: float = maxf(6.0, float(UiTypography.size(LEGEND_SIZE)) * 0.7)
	var gap := 4.0
	var total := 0.0
	for label in labels:
		total += swatch + gap + UiChrome.text_width(bold, str(label), size) + GAP
	total -= GAP
	var x: float = strip.position.x
	var line_h: float = ChromeRhythm.box_h(bold, size)
	var top_y: float = strip.position.y
	if short:
		top_y += maxf((strip.size.y - line_h) * 0.5, 0.0)
	else:
		top_y += 2.0
	var base: float = top_y + ChromeRhythm.ascent(bold, size)
	var box_h: float = minf(swatch, maxf(strip.size.y - 2.0, 4.0))
	for i in range(labels.size()):
		var label := str(labels[i])
		var colour: Color = LeagueChrome.zone_color(str(bands[i]))
		var box := Rect2(x, base - ChromeRhythm.ascent(bold, size)
			+ (line_h - box_h) * 0.5, swatch, box_h)
		UiChrome.panel(c, {}, box, colour, 2)
		x += swatch + gap
		UiChrome.text(c, Vector2(x, base), label, size, colour, bold)
		x += UiChrome.text_width(bold, label, size) + GAP

# gd-tools: no cover end


static func legend_width(bold: Font, labels: Array, size: int) -> float:
	var total := -GAP
	for label in labels:
		total += UiChrome.text_width(bold, str(label), size) + GAP
	return total
