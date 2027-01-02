class_name PreMatchSide
extends Control

const ROW := 15.0
const ROWS_MAX := 4
const QUOTE_H := 46.0
const QUOTE_LINES := 2

var sheet = null
var side := 0
var data: Dictionary = {}
var touch := false

var out_zones: Array = []

var _accent: ColorRect = null
var _abbr: Label = null
var _name: Label = null
var _strip: Label = null
var _pitch: PreMatchPitch.Pitch = null
var _out_head: Label = null
var _tired_note: Label = null
var _gk_note: Label = null
var _rows: Array = []
var _more: Label = null
var _quote: Panel = null
var _quote_by: Label = null
var _quote_lines: Array = []


func _init(host: Control, which: int) -> void:
	sheet = host
	side = which
	name = "Side" if which == 0 else "SideAway"
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_build()


func _build() -> void:
	var tag := "Home" if side == 0 else "Away"
	_accent = ColorRect.new()
	_accent.name = tag + "Accent"
	_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_accent)
	_name = LeafText.label(tag + "Name", &"section", HORIZONTAL_ALIGNMENT_LEFT, true)
	_name.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_name)
	_abbr = LeafText.label(tag + "Abbr", &"label", HORIZONTAL_ALIGNMENT_LEFT, true)
	_abbr.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_abbr)
	var strip_role: StringName = &"caption"
	_strip = LeafText.label(tag + "Strip", strip_role, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_strip.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_strip)
	_pitch = PreMatchPitch.Pitch.new()
	_pitch.name = tag + "Pitch"
	_pitch.fonts = UiTheme.fonts()
	add_child(_pitch)
	_gk_note = LeafText.label(tag + "GkNote", &"caption", HORIZONTAL_ALIGNMENT_LEFT, true)
	_gk_note.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_gk_note)
	_out_head = LeafText.label(tag + "OutHead", &"caption", HORIZONTAL_ALIGNMENT_LEFT, true)
	_out_head.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_out_head)
	_tired_note = LeafText.label(tag + "Tired", &"caption", HORIZONTAL_ALIGNMENT_RIGHT, true)
	_tired_note.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_tired_note)
	for i in range(ROWS_MAX):
		var left := LeafText.label("%sOut%d" % [tag, i], &"caption", HORIZONTAL_ALIGNMENT_LEFT, false)
		var right := LeafText.label("%sOutRight%d" % [tag, i], &"caption", HORIZONTAL_ALIGNMENT_RIGHT, true)
		right.add_theme_color_override("font_color", UiTheme.color(&"dim"))
		add_child(left)
		add_child(right)
		_rows.append({"left": left, "right": right})
	_more = LeafText.label(tag + "OutMore", &"caption", HORIZONTAL_ALIGNMENT_LEFT, true)
	_more.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_more)
	_quote = Panel.new()
	_quote.name = tag + "Quote"
	_quote.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UiTheme.box(&"Panel", &"panel")
	if box != null:
		box.set_corner_radius_all(6)
		box.border_color = Color(0.96, 0.78, 0.30, 0.22)
		_quote.add_theme_stylebox_override("panel", box)
	add_child(_quote)
	_quote_by = LeafText.label(tag + "QuoteBy", &"caption", HORIZONTAL_ALIGNMENT_LEFT, true)
	_quote_by.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_quote_by)
	for i in range(QUOTE_LINES):
		var line := LeafText.label("%sQuoteLine%d" % [tag, i], &"meta", HORIZONTAL_ALIGNMENT_LEFT, false)
		line.add_theme_color_override("font_color", UiTheme.color(&"soft"))
		add_child(line)
		_quote_lines.append(line)


func settle(pitch_rect: Rect2, out_rect: Rect2, quote_rect: Rect2, rows: int) -> void:
	var key := "home" if side == 0 else "away"
	var team: Dictionary = data.get(key, {})
	var bold := UiTheme.bold()
	_accent.color = team.get("color", UiTheme.color(&"gold"))
	_settle_header(key, team, pitch_rect, bold)
	_pitch.position = pitch_rect.position
	_pitch.size = pitch_rect.size
	var shaped: Dictionary = team.duplicate()
	shaped["formation"] = str(data.get(key + "_formation", team.get("formation", "")))
	_pitch.followed = sheet.starred() if sheet != null and sheet.has_method("starred") else {}
	_pitch.touch = touch
	_pitch.set_side(shaped, data.get(key + "_xi", []), str(data.get(key + "_captain", "")), side == 1)
	_settle_out(key, out_rect, rows)
	_settle_quote(key, quote_rect)


func _settle_header(key: String, team: Dictionary, pitch_rect: Rect2, bold: Font) -> void:
	var club_id := str(team.get("id", ""))
	var full_name := str(team.get("name", "")).to_upper()
	var code := str(team.get("abbr", "")).to_upper()
	var base: Vector2i = UiTypography.pair(&"section", &"label")
	var code_px: int = base.y
	var strip_role: StringName = &"caption"
	var strip_px: int = UiTypography.size(strip_role)
	var flag: Texture2D = EntityLabel.club_flag(club_id)
	var strip := _strip_state(key, team, bold, strip_px)
	var inner_x: float = pitch_rect.position.x + 10.0
	var pick := _pick_header({
		"choices": _heading_choices(), "bold": bold,
		"code_font": UiTypography.font(&"label"), "code_px": code_px,
		"full_name": full_name, "code": code,
		"has_code": code != "" and code != full_name,
		"flag": flag, "inner_x": inner_x, "right": pitch_rect.end.x,
		"strip_min": float(strip["min"]),
	})
	var role: StringName = pick["role"]
	var px: int = int(pick["px"])
	UiTypography.apply_pair(_name, _abbr, role, &"label")
	var box: Vector2 = pick["box"]
	var door_h: float = PreMatchGeometry.club_door_h(touch)
	var mid: float = pitch_rect.position.y - door_h * 0.5
	var baseline: float = mid + bold.get_ascent(px) * 0.5
	_accent.position = Vector2(pitch_rect.position.x, mid - box.y * 0.5)
	_accent.size = Vector2(3.0, box.y)
	var lead: float = EntityLabel.heading_flag_at(self, 0, inner_x, baseline, bold,
		float(px), flag)
	EntityLabel.settle_flags(self, 1 if flag != null else 0)
	var name_x: float = inner_x + lead
	var ink: Color = UiTheme.color(&"gold") if _is_followed(club_id) else UiTheme.color(&"text")
	_name.add_theme_color_override("font_color", ink)
	_name.text = str(pick["text"])
	_name.visible = true
	LeafText.place(_name, Vector2(name_x, baseline), px, float(pick["text_w"]) + 4.0)
	var identity_end: float = name_x + float(pick["text_w"])
	_abbr.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	if int(pick["step"]) == 1:
		var code_x: float = name_x + float(pick["name_w"]) + 8.0
		_abbr.text = code
		_abbr.visible = true
		LeafText.place(_abbr, Vector2(code_x, baseline), code_px, float(pick["muted_w"]) + 4.0)
		identity_end = code_x + float(pick["muted_w"])
	else:
		_abbr.text = ""
		_abbr.visible = false
	var strip_x: float = identity_end + 8.0
	var strip_room: float = maxf(pitch_rect.end.x - strip_x, 0.0)
	_strip.text = PreMatchScreen.strip_fit(str(strip["preferred"]), str(strip["today"]),
		int(strip["position"]), str(strip["form"]), bold, strip_px, strip_room)
	LeafText.place(_strip, Vector2(strip_x, mid + bold.get_ascent(strip_px) * 0.5),
		strip_role, strip_room)


func _heading_choices() -> Array:
	var out: Array = []
	var ceiling := 1 << 30
	for role in [&"section", &"subhead", &"lead"]:
		var px: int = UiTypography.pair(role, &"label").x
		if px >= ceiling:
			continue
		ceiling = px
		out.append({"role": role, "px": px})
	return out


func _strip_state(key: String, team: Dictionary, bold: Font, strip_px: int) -> Dictionary:
	var preferred := str(data.get(key + "_preferred", team.get("formation", "")))
	var today := str(data.get(key + "_formation", team.get("formation", "")))
	var compact := PreMatchScreen.shapes_line(preferred, today, 0, "", false)
	var min_w: float = bold.get_string_size(compact, HORIZONTAL_ALIGNMENT_LEFT, -1, strip_px).x \
		if compact != "" else 0.0
	return {"preferred": preferred, "today": today,
		"position": int(data.get(key + "_position", 0)),
		"form": str(data.get(key + "_form", "")), "min": min_w}


func _pick_header(ctx: Dictionary) -> Dictionary:
	var bold: Font = ctx["bold"]
	var code_font: Font = ctx["code_font"]
	var code_px: int = int(ctx["code_px"])
	var full_name := str(ctx["full_name"])
	var code := str(ctx["code"])
	var has_code := bool(ctx["has_code"])
	var has_flag: bool = ctx["flag"] != null
	var inner_x: float = float(ctx["inner_x"])
	var right: float = float(ctx["right"])
	var strip_min: float = float(ctx["strip_min"])
	var choices: Array = ctx["choices"]
	for raw in choices:
		var choice: Dictionary = raw
		var px: int = int(choice["px"])
		var box: Vector2 = EntityLabel.heading_flag_size(float(px))
		var flag_adv: float = box.x + EntityLabel.heading_flag_gap(float(px)) if has_flag else 0.0
		var lane: float = right - inner_x - flag_adv - 8.0 - strip_min
		var name_w: float = bold.get_string_size(full_name, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var code_w: float = bold.get_string_size(code, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var muted_w: float = code_font.get_string_size(code,
			HORIZONTAL_ALIGNMENT_LEFT, -1, code_px).x
		var picked := {"role": choice["role"], "px": px, "box": box, "flag_adv": flag_adv,
			"name_w": name_w, "muted_w": muted_w, "lane": lane}
		if has_code and name_w + 8.0 + muted_w <= lane:
			picked.merge({"step": 1, "text": full_name, "text_w": name_w})
			return picked
		if name_w <= lane:
			picked.merge({"step": 2, "text": full_name, "text_w": name_w})
			return picked
		if has_code and code_w <= lane:
			picked.merge({"step": 3, "text": code, "text_w": code_w})
			return picked
		if not has_code and lane > 0.0:
			var fitted: String = LeagueColumns.fit_name(full_name, bold, px, lane)
			picked.merge({"step": 3, "text": fitted,
				"text_w": bold.get_string_size(fitted, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x})
			return picked
	return _fallback_header(ctx, choices[choices.size() - 1] as Dictionary)


func _fallback_header(ctx: Dictionary, choice: Dictionary) -> Dictionary:
	var bold: Font = ctx["bold"]
	var px: int = int(choice["px"])
	var box: Vector2 = EntityLabel.heading_flag_size(float(px))
	var flag_adv: float = box.x + EntityLabel.heading_flag_gap(float(px)) \
		if ctx["flag"] != null else 0.0
	var lane: float = maxf(float(ctx["right"]) - float(ctx["inner_x"]) - flag_adv - 8.0
		- float(ctx["strip_min"]), 0.0)
	var full_name := str(ctx["full_name"])
	var text := str(ctx["code"]) if bool(ctx["has_code"]) \
		else LeagueColumns.fit_name(full_name, bold, px, lane)
	return {"role": choice["role"], "px": px, "box": box, "flag_adv": flag_adv,
		"name_w": bold.get_string_size(full_name, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x,
		"muted_w": (ctx["code_font"] as Font).get_string_size(str(ctx["code"]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, int(ctx["code_px"])).x,
		"lane": lane, "step": 3, "text": text,
		"text_w": bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x}


func _is_followed(club_id: String) -> bool:
	if club_id == "" or sheet == null or not sheet.has_method("followed_clubs"):
		return false
	return (sheet.followed_clubs() as Dictionary).has(club_id)


func player_zones() -> Array:
	var out: Array = []
	for zone in _pitch.zones:
		var rect: Rect2 = zone["rect"]
		out.append({"player_id": zone["player_id"],
			"rect": Rect2(rect.position + _pitch.position, rect.size)})
	return out


func _settle_out(key: String, out_rect: Rect2, rows: int) -> void:
	out_zones.clear()
	var stand_in := str(data.get(key + "_stand_in", ""))
	_gk_note.visible = stand_in != ""
	if _gk_note.visible:
		_gk_note.text = "IN GOAL · %s · STAND-IN" % stand_in.to_upper()
		LeafText.place(_gk_note, Vector2(out_rect.position.x, out_rect.position.y - 12.0),
			&"caption", out_rect.size.x)
	var absences: Array = data.get(key + "_absences", [])
	var tired: Array = data.get(key + "_tired", [])
	_tired_note.visible = not tired.is_empty()
	_tired_note.text = ""
	if _tired_note.visible:
		_tired_note.text = "TIRED · %d" % tired.size()
		LeafText.place_right(_tired_note,
			Vector2(out_rect.end.x, out_rect.position.y + 11.0), &"caption")
	_out_head.text = "OUT · %d" % absences.size()
	var short_label := str(data.get(key + "_short_label", ""))
	if short_label != "":
		_out_head.text += " · " + short_label
	LeafText.place(_out_head, Vector2(out_rect.position.x, out_rect.position.y + 2.0), &"caption", out_rect.size.x)
	var shown := mini(absences.size(), rows)
	for i in range(ROWS_MAX):
		var row: Dictionary = _rows[i]
		var left: Label = row["left"]
		var right: Label = row["right"]
		var on := i < shown
		left.visible = on
		right.visible = on
		if not on:
			continue
		var entry: Dictionary = absences[i]
		var kind := str(entry.get("kind", ""))
		var tag := "CUP" if kind == "cup_tied" else ("INJ" if kind == "injury" else "BAN")
		var ink: Color = UiTheme.color(&"soft")
		if tag == "BAN":
			ink = UiTheme.color(&"danger")
		elif tag == "CUP":
			ink = UiTheme.color(&"gold")
		left.text = "%s  %s" % [tag, str(entry.get("name", "")).to_upper()]
		left.add_theme_color_override("font_color", ink)
		var label := str(entry.get("label", ""))
		var competition := str(entry.get("competition", ""))
		right.text = ("%s · %s" % [competition, label]) if competition != "" else label
		var step: float = PreMatchGeometry.row_h()
		var y: float = out_rect.position.y + step + 6.0 + float(i) * step
		var absent := str(entry.get("player_id", entry.get("id", "")))
		if absent != "":
			out_zones.append({"player_id": absent,
				"rect": Rect2(out_rect.position.x, y, maxf(out_rect.size.x - 6.0, 0.0), step)})
		LeafText.place(left, Vector2(out_rect.position.x, y), &"caption", maxf(out_rect.size.x - 6.0, 0.0))
		LeafText.place(right, Vector2(out_rect.position.x, y), &"caption", out_rect.size.x)
	_more.visible = true
	if absences.size() > shown:
		_more.text = "+%d MORE" % (absences.size() - shown)
		var step: float = PreMatchGeometry.row_h()
		LeafText.place(
			_more,
			Vector2(out_rect.position.x, out_rect.position.y + step * float(shown + 1) + 6.0),
			&"caption",
			out_rect.size.x
		)
	elif absences.is_empty():
		_more.text = "NO ABSENCES"
		LeafText.place(
			_more,
			Vector2(out_rect.position.x, out_rect.position.y + PreMatchGeometry.row_h() + 6.0),
			&"caption",
			out_rect.size.x
		)
	else:
		_more.visible = false


func _settle_quote(key: String, quote_rect: Rect2) -> void:
	_quote.position = quote_rect.position
	_quote.size = quote_rect.size
	var quote: Dictionary = data.get(key + "_quote", {})
	_quote_by.text = str(quote.get("by", ""))
	var by_base: float = maxf(16.0, 2.0 + UiTypography.size(&"caption"))
	LeafText.place(
		_quote_by,
		Vector2(quote_rect.position.x + 10.0, quote_rect.position.y + by_base),
		&"caption",
		maxf(quote_rect.size.x - 20.0, 0.0)
	)
	var lines := PreMatchGeometry.wrap_text(
		str(quote.get("line", "")), quote_rect.size.x - 20.0, QUOTE_LINES, &"meta"
	)
	var first_line: float = by_base + ChromeRhythm.descent(UiTheme.medium(), &"caption") \
		+ float(UiTypography.size(&"meta"))
	var line_step: float = float(UiTypography.size(&"meta")) \
		+ ChromeRhythm.descent(UiTheme.medium(), &"meta")
	for i in range(QUOTE_LINES):
		var line: Label = _quote_lines[i]
		line.visible = i < lines.size()
		if line.visible:
			line.text = str(lines[i])
			LeafText.place(
				line,
				Vector2(
					quote_rect.position.x + 10.0,
					quote_rect.position.y + first_line + float(i) * line_step
				),
				&"meta",
				maxf(quote_rect.size.x - 20.0, 0.0)
			)
