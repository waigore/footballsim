class_name LeagueTableChrome
extends RefCounted


const BANDS := ["ucl", "uel", "uecl", "relegation"]
const ASIA_BANDS := ["acle", "acle_ps"]
const RULES_W := 96.0
const SEARCH_RIGHT_W := 140.0
const SHORT_LABELS := ["UCL", "UEL", "UECL", "REL"]
const WIDE_LABELS := ["UCL", "UEL", "UECL", "RELEGATION"]


static func bands_for(rules: Dictionary, competition_id: String = "") -> Array:
	var out: Array = LeagueFinalsRules.bands(rules)
	if int(rules.get("promotion_places", 0)) > 0:
		out.append("promotion")
		if int(rules.get("promotion_playoff_places", 0)) > 0:
			out.append("barrage" if str(rules.get("playoff_format", "")) == SwissBarrage.FORMAT
				else "playoff")
	else:
		for band in BANDS.slice(0, BANDS.size() - 1):
			if int(rules.get(band + "_places", 0)) > 0:
				out.append(str(band))
		var asia := asia_places(rules)
		for i in ASIA_BANDS.size():
			if int(asia[i]) > 0:
				out.append(str(ASIA_BANDS[i]))
		if int(rules.get("europe_playoff_places", 0)) > 0 or competition_id == "DSL":
			out.append("europe_playoff")
	if int(rules.get("relegation_playoff_places", 0)) > 0:
		out.append("barrage")
	if int(rules.get("playout_places", 0)) > 0:
		out.append("playout")
	if not bool(rules.get("closed", false)):
		out.append("relegation")
	return out


static func zone_for(row: Dictionary, rules: Dictionary) -> String:
	var band := LeagueRules.zone(int(row.get("position", 0)), rules)
	if band == "playoff" and str(rules.get("playoff_format", "")) == SwissBarrage.FORMAT:
		band = "barrage"
	if bool(row.get("filial", false)) and (band == "promotion" or band == "playoff"):
		return ""
	if band == "" and str(row.get("competition_id", "")) == "DSL" \
			and DanishEuropePlayoff.band_positions().has(int(row.get("position", 0))):
		return "europe_playoff"
	if band != "" or int(rules.get("promotion_places", 0)) > 0:
		return band
	var asia := asia_places(rules)
	var position := int(row.get("position", 0))
	if position >= 1 and position <= int(asia[0]):
		return str(ASIA_BANDS[0])
	if position >= 1 and position <= int(asia[0]) + int(asia[1]):
		return str(ASIA_BANDS[1])
	return band


static func asia_places(rules: Dictionary) -> Array:
	var raw: Variant = rules.get("afc", {})
	if not raw is Dictionary or (raw as Dictionary).has("ineligible_country") \
			or not LeagueFinalsRules.bands(rules).is_empty():
		return [0, 0]
	var afc: Dictionary = raw
	return [int(afc.get("ACLE", 0)), int(afc.get("ACLE PO", afc.get("ACLE PS", 0)))]


static func labels_for(bands: Array, short: bool, competition_id: String = "") -> Array:
	var out: Array = []
	for band in bands:
		var label := LeagueRules.zone_label(str(band))
		if str(band) == "promotion":
			label = "PROM" if competition_id == "SCL" else "UP"
		elif str(band) == "playoff":
			label = "PLAY-OFF" if not short and sweden(competition_id) else "PLO"
		elif str(band) == "playout":
			label = "PLY" if short else "PLAY-OUT"
		elif str(band) == "barrage":
			if sweden(competition_id):
				label = "PLO" if short else "PLAY-OFF"
			else:
				label = "BARR" if short else "BARRAGE"
		elif str(band) == "relegation":
			label = "REL" if short else "RELEGATION"
		elif str(band) == ASIA_BANDS[0]:
			label = "ACLE"
		elif str(band) == ASIA_BANDS[1]:
			label = "ACLE PS" if short else "ACLE PRELIM"
		out.append(label)
	return out


static func sweden(competition_id: String) -> bool:
	return competition_id != "" and LeagueTiers.country_of(competition_id) == "Sweden"

const NARROW_VP := 620.0

const SENTENCE_VP := 760.0
const GAP := 8.0
const LEGEND_SIZE := 9
const SENTENCE_SIZE := 8
const NOTICE_SIZE := 9
const NOTICE_AIR := 4.0


static func notice_lines(text: String, font: Font, width: float, px: int = NOTICE_SIZE) -> Array:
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


static func legend_rect(vp: Vector2, touch := false, bar_shown := true) -> Rect2:
	if narrow(vp):
		return Rect2(24.0, 48.0, vp.x - 48.0, 1.0)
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
	var height := float(lines) * float(NOTICE_SIZE + 3)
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
	return vp.x < NARROW_VP


static func caption(view: Dictionary, label: String) -> String:
	var parts: Array = []
	if str(view.get("name", "")) != "":
		parts.append(str(view.get("name", "")))
	if label != "":
		parts.append(label)
	return " · ".join(PackedStringArray(parts))

# gd-tools: no cover start


static func draw(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		hints: DateHints) -> void:
	var date := str(view.get("date", ""))
	var label := FixtureCalendar.day_label(date)
	var touch := bool(view.get("touch", false))
	var bar_shown := bool(view.get("bar_shown", true))
	var right: float = LeagueExtra.primary_right(vp, SEARCH_RIGHT_W, touch)
	if (view.get("rules", {}) as Dictionary).has("finals"):
		right += LeagueExtra.primary_right(vp, RULES_W, touch)
	var band: Dictionary = LeagueExtra.header(c, vp, fonts, "LEAGUE TABLE", caption(view, label),
		right, true, touch)
	var rules_box: Rect2 = LeagueExtra.primary_rect(vp, RULES_W, touch)
	UiChrome.panel(c, {}, rules_box, UiChrome.C_PANEL_LIGHT, 7)
	UiChrome.text_c(c, rules_box.get_center().x, rules_box.position.y + rules_box.size.y * 0.5 + 5.0,
		"RULES", 12, UiChrome.C_TEXT, fonts["bold"])
	var caption_box: Rect2 = band["caption_rect"]
	if date != "" and caption_box != Rect2():
		hints.add(DateHints.strip_right(fonts["bold"], label, caption_box.end.x, 34.0, 10), date)
	var comps: Array = view.get("competitions", [])
	if comps.size() > 1:
		var current := LeagueTableLayout.current_tab(comps, str(view.get("league_tab", "")))
		var tabs := LeagueTableLayout.tabs(comps, current, vp,
			float(view.get("tab_scroll", 0.0)))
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
	_legend(c, spot, fonts, bands_for(rules, competition_id), competition_id)
	var notice := str(view.get("notice", ""))
	if notice != "":
		var lines := notice_lines(notice, fonts["med"], vp.x - 48.0)
		var notice_box := notice_rect(vp, lines.size(), touch, bar_shown)
		var base: float = notice_box.position.y + ChromeRhythm.ascent(fonts["med"], NOTICE_SIZE)
		for i in range(lines.size()):
			UiChrome.text(c, Vector2(24.0, base + float(i) * float(NOTICE_SIZE + 3)),
				str(lines[i]), NOTICE_SIZE, UiChrome.C_GOLD, fonts["bold"])


static func _legend(c: CanvasItem, strip: Rect2, fonts: Dictionary, bands: Array,
		competition_id: String = "") -> void:
	var phone := strip.size.y <= 1.5
	var labels: Array = labels_for(bands, phone, competition_id)
	var size: int = 8 if phone else LEGEND_SIZE
	var bold: Font = fonts["bold"]
	var swatch: float = maxf(6.0, float(ChromeDensity.read_size(LEGEND_SIZE)) * 0.7)
	var gap := 4.0
	var total := 0.0
	for label in labels:
		total += swatch + gap + UiChrome.text_width(bold, str(label), size) + GAP
	total -= GAP
	var x: float = strip.end.x - total if phone else strip.position.x
	var base: float = strip.position.y if phone \
		else strip.position.y + ChromeRhythm.ascent(bold, LEGEND_SIZE) + 2.0
	var box_h: float = minf(swatch, maxf(strip.size.y - 2.0, 4.0))
	for i in range(labels.size()):
		var label := str(labels[i])
		var colour: Color = LeagueChrome.zone_color(str(bands[i]))
		var box := Rect2(x, base - ChromeRhythm.ascent(bold, size)
			+ (ChromeRhythm.box_h(bold, size) - box_h) * 0.5, swatch, box_h)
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
