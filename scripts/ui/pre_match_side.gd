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
	_abbr = LeafText.label(tag + "Abbr", 20, HORIZONTAL_ALIGNMENT_LEFT, true)
	_abbr.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_abbr)
	_name = LeafText.label(tag + "Name", 11, HORIZONTAL_ALIGNMENT_LEFT, false)
	_name.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_name)
	_strip = LeafText.label(tag + "Strip", 10, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_strip.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_strip)
	_pitch = PreMatchPitch.Pitch.new()
	_pitch.name = tag + "Pitch"
	_pitch.fonts = UiTheme.fonts()
	add_child(_pitch)
	_gk_note = LeafText.label(tag + "GkNote", 10, HORIZONTAL_ALIGNMENT_LEFT, true)
	_gk_note.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_gk_note)
	_out_head = LeafText.label(tag + "OutHead", 10, HORIZONTAL_ALIGNMENT_LEFT, true)
	_out_head.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_out_head)
	_tired_note = LeafText.label(tag + "Tired", 10, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_tired_note.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_tired_note)
	for i in range(ROWS_MAX):
		var left := LeafText.label("%sOut%d" % [tag, i], 10, HORIZONTAL_ALIGNMENT_LEFT, false)
		var right := LeafText.label("%sOutRight%d" % [tag, i], 10, HORIZONTAL_ALIGNMENT_RIGHT, true)
		right.add_theme_color_override("font_color", UiTheme.color(&"dim"))
		add_child(left)
		add_child(right)
		_rows.append({"left": left, "right": right})
	_more = LeafText.label(tag + "OutMore", 10, HORIZONTAL_ALIGNMENT_LEFT, true)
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
	_quote_by = LeafText.label(tag + "QuoteBy", 10, HORIZONTAL_ALIGNMENT_LEFT, true)
	_quote_by.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_quote_by)
	for i in range(QUOTE_LINES):
		var line := LeafText.label("%sQuoteLine%d" % [tag, i], 11, HORIZONTAL_ALIGNMENT_LEFT, false)
		line.add_theme_color_override("font_color", UiTheme.color(&"soft"))
		add_child(line)
		_quote_lines.append(line)


func settle(pitch_rect: Rect2, out_rect: Rect2, quote_rect: Rect2, rows: int) -> void:
	var key := "home" if side == 0 else "away"
	var team: Dictionary = data.get(key, {})
	var bold := UiTheme.bold()
	_accent.color = team.get("color", UiTheme.color(&"gold"))
	_accent.position = Vector2(pitch_rect.position.x, pitch_rect.position.y - 20.0)
	_accent.size = Vector2(3.0, 16.0)
	var abbr_text := str(team.get("abbr", ""))
	_abbr.text = abbr_text
	var flag_h := EntityLabel.icon_size(24.0)
	var flag: Texture2D = EntityLabel.club_flag(str(team.get("id", "")))
	var lead: float = EntityLabel.flag_at(self, 0, Vector2(pitch_rect.position.x + 10.0,
		pitch_rect.position.y - 22.0), flag_h.y, flag)
	EntityLabel.settle_flags(self, 1 if flag != null else 0)
	var abbr_x := pitch_rect.position.x + 10.0 + lead
	LeafText.place(
		_abbr,
		Vector2(abbr_x, pitch_rect.position.y - 6.0),
		20,
		maxf(pitch_rect.size.x - 20.0 - lead, 0.0)
	)
	var abbr_w: float = bold.get_string_size(abbr_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var name_x: float = abbr_x + abbr_w + 10.0
	var strip_x: float = name_x
	var strip_room: float = maxf(pitch_rect.end.x - strip_x, 0.0)
	_strip.text = PreMatchScreen.strip_fit(
		str(data.get(key + "_preferred", team.get("formation", ""))),
		str(data.get(key + "_formation", team.get("formation", ""))),
		int(data.get(key + "_position", 0)),
		str(data.get(key + "_form", "")),
		bold,
		10,
		strip_room
	)
	var strip_w: float = bold.get_string_size(
		_strip.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10
	).x
	_name.text = str(team.get("name", "")).to_upper()
	var name_w: float = UiTheme.medium().get_string_size(
		_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11
	).x
	_name.visible = strip_w > 0.0 and name_x + name_w + 8.0 <= pitch_rect.end.x - strip_w
	LeafText.place(
		_name,
		Vector2(name_x, pitch_rect.position.y - 7.0),
		11,
		maxf(pitch_rect.end.x - strip_w - 8.0 - name_x, 0.0) if _name.visible else 0.0
	)
	LeafText.place(
		_strip, Vector2(strip_x, pitch_rect.position.y - 7.0), 10, strip_room
	)
	_pitch.position = pitch_rect.position
	_pitch.size = pitch_rect.size
	var shaped: Dictionary = team.duplicate()
	shaped["formation"] = str(data.get(key + "_formation", team.get("formation", "")))
	_pitch.followed = sheet.starred() if sheet != null and sheet.has_method("starred") else {}
	_pitch.touch = touch
	_pitch.set_side(shaped, data.get(key + "_xi", []), str(data.get(key + "_captain", "")), side == 1)
	_settle_out(key, out_rect, rows)
	_settle_quote(key, quote_rect)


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
			10, out_rect.size.x)
	var absences: Array = data.get(key + "_absences", [])
	var tired: Array = data.get(key + "_tired", [])
	_tired_note.visible = not tired.is_empty()
	_tired_note.text = ""
	if _tired_note.visible:
		_tired_note.text = "TIRED · %d" % tired.size()
		LeafText.place_right(_tired_note,
			Vector2(out_rect.end.x, out_rect.position.y + 11.0), 10)
	_out_head.text = "OUT · %d" % absences.size()
	var short_label := str(data.get(key + "_short_label", ""))
	if short_label != "":
		_out_head.text += " · " + short_label
	LeafText.place(_out_head, Vector2(out_rect.position.x, out_rect.position.y + 2.0), 10, out_rect.size.x)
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
		var y: float = out_rect.position.y + ROW + 6.0 + float(i) * ROW
		var absent := str(entry.get("player_id", entry.get("id", "")))
		if absent != "":
			out_zones.append({"player_id": absent,
				"rect": Rect2(out_rect.position.x, y, maxf(out_rect.size.x - 6.0, 0.0), ROW)})
		LeafText.place(left, Vector2(out_rect.position.x, y), 10, maxf(out_rect.size.x - 6.0, 0.0))
		LeafText.place(right, Vector2(out_rect.position.x, y), 10, out_rect.size.x)
	_more.visible = true
	if absences.size() > shown:
		_more.text = "+%d MORE" % (absences.size() - shown)
		LeafText.place(
			_more,
			Vector2(out_rect.position.x, out_rect.position.y + ROW * (shown + 1) + 6.0),
			10,
			out_rect.size.x
		)
	elif absences.is_empty():
		_more.text = "NO ABSENCES"
		LeafText.place(
			_more,
			Vector2(out_rect.position.x, out_rect.position.y + ROW + 6.0),
			10,
			out_rect.size.x
		)
	else:
		_more.visible = false


func _settle_quote(key: String, quote_rect: Rect2) -> void:
	_quote.position = quote_rect.position
	_quote.size = quote_rect.size
	var quote: Dictionary = data.get(key + "_quote", {})
	_quote_by.text = str(quote.get("by", ""))
	LeafText.place(
		_quote_by,
		Vector2(quote_rect.position.x + 10.0, quote_rect.position.y + 16.0),
		10,
		maxf(quote_rect.size.x - 20.0, 0.0)
	)
	var lines := PreMatchGeometry.wrap_text(
		str(quote.get("line", "")), quote_rect.size.x - 20.0, QUOTE_LINES, 11
	)
	for i in range(QUOTE_LINES):
		var line: Label = _quote_lines[i]
		line.visible = i < lines.size()
		if line.visible:
			line.text = str(lines[i])
			LeafText.place(
				line,
				Vector2(
					quote_rect.position.x + 10.0, quote_rect.position.y + 30.0 + float(i) * 13.0
				),
				11,
				maxf(quote_rect.size.x - 20.0, 0.0)
			)
