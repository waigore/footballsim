class_name LeaguePodiumBody
extends Control


const EDGE := 24.0
const TOP_PAD := 6.0

const ROW_H := 16.0
const CUP_ROW_H := 18.0
const HERO_H := 52.0
const BOTTOM_PAD := 8.0


func _init() -> void:
	name = "PodiumBody"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func build(summary: Dictionary, sections: Array, cups: Array, continental: Array,
		width: float) -> float:
	_clear()
	if summary.is_empty() and continental.is_empty():
		return 0.0
	var stack := VBoxContainer.new()
	stack.name = "Stack"
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 0)
	stack.position = Vector2(EDGE, TOP_PAD)
	add_child(stack)
	for section in sections:
		_section(stack, section, summary)
	_tie(stack, summary)
	_cups(stack, cups, width)
	_continental(stack, continental)
	stack.add_child(slot(BOTTOM_PAD))
	var height := 0.0
	for child in stack.get_children():
		height += (child as Control).custom_minimum_size.y
	stack.size = Vector2(width, height)
	size = Vector2(width + EDGE * 2.0, height + TOP_PAD)
	return height


static func slot(height: float) -> Control:
	var out := Control.new()
	out.custom_minimum_size = Vector2(0.0, height)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


static func fill(parent: Control, child: Control) -> Control:
	child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	child.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(child)
	return child


func _text_slot(text: String, px: int, ink: Color, bold: bool, height: float) -> Control:
	var out := slot(height)
	fill(out, _label(text, px, ink, bold, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER))
	return out


static func _label(text: String, px: int, ink: Color, bold: bool, align: int, valign: int,
		clip: bool = true) -> Label:
	var out := Label.new()
	out.text = text
	out.horizontal_alignment = align
	out.vertical_alignment = valign
	out.clip_text = clip
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_theme_font_override("font", UiTheme.bold() if bold else UiTheme.medium())
	out.add_theme_font_size_override("font_size", px)
	out.add_theme_color_override("font_color", ink)
	return out


func _clear() -> void:
	for child in get_children():
		remove_child(child)
		child.free()


func _section(stack: VBoxContainer, section: Dictionary, summary: Dictionary) -> void:
	var view_rules: Dictionary = summary.get("rules", {})
	var rules: Dictionary = section.get("rules", view_rules)
	stack.add_child(_text_slot(str(section.get("name", section.get("short", ""))).to_upper(),
		12, UiChrome.C_GOLD, true, 18.0))
	stack.add_child(rule())
	stack.add_child(slot(11.0))
	_hero(stack, section)
	var runner_up: Dictionary = section.get("runner_up", {})
	stack.add_child(_text_slot("RUNNER-UP  %s · %d PTS" % [str(runner_up.get("club", "")),
		int(runner_up.get("points", 0))], 12, UiChrome.C_SOFT, true, 24.0))
	var promoted: int = LeaguePodiumModel.promoted_count(section)
	if (section.get("europe", []) as Array).is_empty() and promoted > 0:
		_promotion(stack, section, promoted)
	else:
		_europe(stack, section, rules)
	_round_note(stack, summary.get("playoffs", {}), section, "PLAY-OFFS")
	_round_note(stack, summary.get("playout", {}), section, "PLAY-OUT")
	_periods(stack, section)
	_europe_playoff(stack, summary, section)
	stack.add_child(slot(6.0))
	stack.add_child(_text_slot("RELEGATED", 10, UiChrome.C_DIM, true, ROW_H))
	for row in section.get("relegated", []):
		_zone_row(stack, row, "relegation", UiChrome.C_DANGER)
	var scorers: Array = section.get("top_scorers", [])
	if not scorers.is_empty():
		_right_line(stack, "TOP SCORER  %s (%d)" % [str(scorers[0].get("name", "")),
			int(scorers[0].get("goals", 0))], 11, UiChrome.C_SOFT, true, 12.0)
	stack.add_child(slot(12.0))


func _hero(stack: VBoxContainer, section: Dictionary) -> void:
	var champion: Dictionary = section.get("champion", {})
	var strip_out := slot(HERO_H)
	stack.add_child(strip_out)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 8)
	fill(strip_out, strip)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	strip.add_child(left)
	left.add_child(_text_slot("CHAMPIONS", 10, UiChrome.C_DIM, true, ROW_H))
	left.add_child(_text_slot(str(champion.get("club", "")), 30, UiChrome.C_GOLD, true, 36.0))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(gap)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 0)
	strip.add_child(right)
	right.add_child(_right_text("%d PTS" % int(champion.get("points", 0)), 14,
		UiChrome.C_TEXT, true))
	var prize: int = int(section.get("prize", 0))
	if prize > 0:
		right.add_child(_right_text(MarketCurrency.format(prize), 11, UiChrome.C_GOLD, true))


func _promotion(stack: VBoxContainer, section: Dictionary, promoted: int) -> void:
	stack.add_child(_text_slot("PROMOTION", 10, UiChrome.C_DIM, true, ROW_H))
	var ladder := LeaguePodiumModel.promotion_rows(section)
	var bands := [["promotion", ladder["automatic"]], ["playoff", ladder["playoff"]]]
	var rows: Array = []
	for pair in bands:
		for row_in in pair[1]:
			rows.append([pair[0], row_in])
	for i in range(promoted):
		if i >= rows.size():
			stack.add_child(slot(ROW_H))
			continue
		_zone_row(stack, rows[i][1], str(rows[i][0]), UiChrome.C_TEXT, i + 1)


func _europe(stack: VBoxContainer, section: Dictionary, rules: Dictionary) -> void:
	stack.add_child(_text_slot("EUROPEAN PLACES", 10, UiChrome.C_DIM, true, ROW_H))
	var zones: Array = section.get("europe", [])
	for i in range(mini(zones.size(), 6)):
		var row: Dictionary = zones[i]
		var band: String = LeagueRules.zone(int(row.get("position", 0)), rules)
		_zone_row(stack, _europe_row(section, row), band, UiChrome.C_TEXT)


func _europe_row(section: Dictionary, row: Dictionary) -> Dictionary:
	var out: Dictionary = row.duplicate()
	var club := LeaguePodiumModel.club_row(section, str(row.get("zone", "")))
	out["club"] = str(row.get("club", ""))
	out["points"] = str(club.get("points", ""))
	return out


func _zone_row(stack: VBoxContainer, row: Dictionary, band: String, ink: Color,
		position: int = 0) -> void:
	var row_out := slot(ROW_H)
	stack.add_child(row_out)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	fill(row_out, line)
	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(3.0, 12.0)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.color = LeagueChrome.zone_color(band)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(bar)
	var place := int(row.get("position", position))
	var number := _label("%d" % place, 10, UiChrome.C_DIM, false, HORIZONTAL_ALIGNMENT_LEFT,
		VERTICAL_ALIGNMENT_CENTER, false)
	number.custom_minimum_size.x = 20.0
	line.add_child(number)
	var club := _label(str(row.get("club_name", row.get("club", ""))), 11, ink, false,
		HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER)
	club.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(club)
	line.add_child(_right_label(str(row.get("points", "")), 10, UiChrome.C_SOFT, true))


func _round_note(stack: VBoxContainer, rounds: Dictionary, section: Dictionary,
		prefix: String) -> void:
	var note: Dictionary = rounds.get(str(section.get("id", "")), {})
	if note.is_empty():
		return
	stack.add_child(slot(6.0))
	stack.add_child(_text_slot("%s  %s" % [prefix, str(note.get("text", ""))], 10,
		UiChrome.C_GOLD, true, ROW_H))


func _periods(stack: VBoxContainer, section: Dictionary) -> void:
	var periods: Variant = section.get("periods", [])
	if not (periods is Array) or (periods as Array).is_empty():
		return
	stack.add_child(slot(6.0))
	stack.add_child(_text_slot("PERIOD TITLES", 10, UiChrome.C_DIM, true, ROW_H))
	for entry in (periods as Array):
		var row: Dictionary = entry
		stack.add_child(_text_slot("P%d  %s" % [int(row.get("period", 0)),
			str(row.get("club", ""))], 10, UiChrome.C_TEXT, false, ROW_H))


func _europe_playoff(stack: VBoxContainer, summary: Dictionary, section: Dictionary) -> void:
	var playoff: Variant = summary.get("europe_playoff", {})
	if not (playoff is Dictionary) or (playoff as Dictionary).is_empty():
		return
	var row: Dictionary = playoff
	if str(row.get("competition", "")) != str(section.get("id", "")):
		return
	stack.add_child(slot(6.0))
	stack.add_child(_text_slot("EUROPEAN PLAY-OFF  %s" % str(row.get("text", "")), 10,
		UiChrome.C_GOLD, true, ROW_H))


func _tie(stack: VBoxContainer, summary: Dictionary) -> void:
	var tie: Dictionary = summary.get("relegation", {})
	if tie.is_empty():
		return
	stack.add_child(slot(8.0))
	stack.add_child(_text_slot("RELEGATION  %s" % str(tie.get("text", "")), 10,
		UiChrome.C_GOLD, true, ROW_H))


func _cups(stack: VBoxContainer, cups: Array, width: float) -> void:
	if cups.is_empty():
		return
	stack.add_child(slot(8.0))
	stack.add_child(_text_slot("DOMESTIC HONOURS", 10, UiChrome.C_DIM, true, ROW_H))
	for item in cups:
		var row: Dictionary = item
		var line_out := slot(CUP_ROW_H)
		stack.add_child(line_out)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		fill(line_out, line)
		var fit := _label(LeagueColumns.fit_name(str(row.get("line", "")),
			UiTheme.bold(), 11, maxf(width - 96.0, 80.0)), 11, UiChrome.C_TEXT, true,
			HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER)
		fit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(fit)
		line.add_child(_right_label(str(row.get("score", "")), 10, UiChrome.C_GOLD, true))


func _continental(stack: VBoxContainer, honours: Array) -> void:
	if honours.is_empty():
		return
	stack.add_child(slot(10.0))
	stack.add_child(_text_slot("CONTINENTAL HONOURS", 10, UiChrome.C_DIM, true, 20.0))
	stack.add_child(rule())
	for item in honours:
		var row: Dictionary = item
		var line_out := slot(CUP_ROW_H)
		stack.add_child(line_out)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		fill(line_out, line)
		var badge := _label(str(row.get("id", "")), 9, UiChrome.C_GOLD, true,
			HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER, false)
		badge.custom_minimum_size.x = 60.0
		line.add_child(badge)
		line.add_child(_label(str(row.get("winner_name", "")) + "  ↑", 11, UiChrome.C_TEXT, true,
			HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER, false))
		line.add_child(_label(str(row.get("runner_up_name", "")), 10, UiChrome.C_SOFT, false,
			HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER, false))
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(gap)
		var score := _label(LeagueEurope.score_line(row), 10, UiChrome.C_SOFT, true,
			HORIZONTAL_ALIGNMENT_RIGHT, VERTICAL_ALIGNMENT_CENTER, false)
		line.add_child(score)


static func rule() -> ColorRect:
	var out := ColorRect.new()
	out.custom_minimum_size = Vector2(0.0, 1.0)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.color = Color(1, 1, 1, 0.10)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


static func _right_text(text: String, px: int, ink: Color, bold: bool) -> Label:
	var out := _label(text, px, ink, bold, HORIZONTAL_ALIGNMENT_RIGHT, VERTICAL_ALIGNMENT_CENTER,
		false)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return out


static func _right_label(text: String, px: int, ink: Color, bold: bool) -> Label:
	var out := _label(text, px, ink, bold, HORIZONTAL_ALIGNMENT_RIGHT, VERTICAL_ALIGNMENT_CENTER,
		false)
	out.size_flags_horizontal = Control.SIZE_SHRINK_END
	return out


func _right_line(stack: VBoxContainer, text: String, px: int, ink: Color, bold: bool,
		height: float) -> void:
	var line_out := slot(height)
	stack.add_child(line_out)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 0)
	fill(line_out, line)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(gap)
	line.add_child(_right_label(text, px, ink, bold))
