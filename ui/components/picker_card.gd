class_name PickerCard
extends Panel

const VIEW := "VIEW CLUB  ›"
const HEAD_ROLES: Array = [&"headline", &"title", &"section", &"subhead"]
const SECONDARY_ROLE := &"label"
const NICK_ROLE := &"label"
const META_ROLE := &"caption"
const INNER_LEFT := 15.0
const INNER_RIGHT := 14.0
const TOP_PAD := 12.0
const FOOTER_PAD := 12.0

var side_label := "HOME"

var club_id := ""

var _accent: ColorRect = null
var _abbr: Label = null
var _name: Label = null
var _nick: Label = null
var _meta: Label = null
var _view: Label = null
var _side: Label = null
var _club_name := ""
var _code := ""
var _followed := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	var card_box := UiTheme.box(&"Panel", &"panel")
	if card_box != null:
		var box := card_box.duplicate() as StyleBoxFlat
		box.set_corner_radius_all(14)
		box.border_color = Color(1, 1, 1, 0.10)
		add_theme_stylebox_override("panel", box)
	_build()


func _build() -> void:
	_accent = ColorRect.new()
	_accent.name = "Accent"
	_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_accent)
	_abbr = _label("Abbr", SECONDARY_ROLE)
	add_child(_abbr)
	_name = _label("Name", &"headline")
	add_child(_name)
	_nick = _label("Nick", NICK_ROLE)
	_nick.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_nick)
	_meta = _label("Meta", META_ROLE)
	_meta.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_meta)
	_view = _label("View", META_ROLE)
	_view.text = VIEW
	_view.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_view)
	_side = _label("Side", META_ROLE)
	_side.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_side)


func show_team(team: Dictionary, side: int, followed: bool, id: String = "") -> void:
	side_label = "HOME" if side == 0 else "AWAY"
	club_id = id if id != "" else str(team.get("id", ""))
	_followed = followed
	_club_name = str(team.get("name", "")).to_upper()
	_code = str(team.get("abbr", "")).to_upper()
	_nick.text = str(team.get("nickname", "")).to_upper()
	_meta.text = "%s  ·  %s" % [str(team.get("formation", "")),
		str(team.get("manager", "")).to_upper()]
	_side.text = side_label
	_accent.color = team.get("color", UiTheme.color(&"gold"))
	settle()


func settle() -> void:
	var w := maxf(size.x, 0.0)
	var h := maxf(size.y, 0.0)
	var bold := UiTheme.bold()
	var ink: Color = UiTheme.color(&"gold") if _followed else UiTheme.color(&"text")
	_accent.position = Vector2(1.0, 1.0)
	_accent.size = Vector2(6.0, maxf(h - 2.0, 0.0))
	var flag: Texture2D = EntityLabel.club_flag(club_id)
	var lane := maxf(maxf(w - INNER_RIGHT, INNER_LEFT) - INNER_LEFT, 0.0)
	var plan := _plan(bold, lane, flag)
	var role := StringName(plan["role"])
	var sizes: Vector2i = UiTypography.apply_pair(_name, _abbr, role, SECONDARY_ROLE)
	_name.text = str(plan["text"])
	_name.visible = true
	WikiText.fill_color(_name, ink)
	_abbr.text = str(plan["muted"])
	WikiText.fill_color(_abbr, UiTheme.color(&"dim"))
	var name_font: Font = _name.get_theme_font("font")
	var code_font: Font = _abbr.get_theme_font("font")
	var nick_font: Font = _nick.get_theme_font("font")
	var meta_font: Font = _meta.get_theme_font("font")
	var view_font: Font = _view.get_theme_font("font")
	var name_h: float = name_font.get_ascent(sizes.x) + name_font.get_descent(sizes.x)
	var code_h: float = code_font.get_ascent(sizes.y) + code_font.get_descent(sizes.y)
	var nick_h: float = nick_font.get_ascent(UiTypography.size(NICK_ROLE)) \
		+ nick_font.get_descent(UiTypography.size(NICK_ROLE))
	var meta_h: float = meta_font.get_ascent(UiTypography.size(META_ROLE)) \
		+ meta_font.get_descent(UiTypography.size(META_ROLE))
	var footer_px: int = _view.get_theme_font_size("font_size")
	var footer_base: float = h - FOOTER_PAD
	var footer_top: float = footer_base - view_font.get_ascent(footer_px)
	var region_top := TOP_PAD
	var region_bottom: float = footer_top - ChromeRhythm.CLEAR
	var region_h: float = maxf(region_bottom - region_top, 0.0)
	var fitted := _fit_rows([true, str(plan["muted"]) != "", _nick.text != "",
		_meta.text != ""], region_h, [name_h, code_h, nick_h, meta_h])
	var shown: Array = fitted["flags"]
	var show_code: bool = bool(shown[1])
	var show_nick: bool = bool(shown[2])
	var show_meta: bool = bool(shown[3])
	var needed: float = float(fitted["needed"])
	_abbr.visible = show_code
	_nick.visible = show_nick
	_meta.visible = show_meta
	_view.visible = true
	var y: float = region_top + maxf((region_h - needed) * 0.5, 0.0)
	var centre: float = w * 0.5
	var name_ascent: float = name_font.get_ascent(sizes.x)
	var name_base: float = y + name_ascent
	_place_centred(_name, Vector2(INNER_LEFT, name_base - name_ascent),
		Vector2(lane, float(sizes.x) * 1.4))
	var text_w: float = _w(name_font, _name.text, sizes.x)
	var flag_adv: float = EntityLabel.heading_flag_advance(float(sizes.x), flag)
	EntityLabel.heading_flag_at(self, 0, centre - (flag_adv + text_w) * 0.5,
		name_base, name_font, float(sizes.x), flag)
	y += name_h + ChromeRhythm.ROW_PAD
	if show_code:
		_place_centred(_abbr, Vector2(INNER_LEFT, y + code_font.get_ascent(sizes.y)),
			Vector2(lane, float(sizes.y) * 1.4))
		y += code_h + ChromeRhythm.ROW_PAD
	if show_nick:
		var nick_px: int = UiTypography.size(NICK_ROLE)
		_place_centred(_nick, Vector2(INNER_LEFT, y + nick_font.get_ascent(nick_px)),
			Vector2(lane, float(nick_px) * 1.4))
		y += nick_h + ChromeRhythm.ROW_PAD
	if show_meta:
		var meta_px: int = UiTypography.size(META_ROLE)
		_place_centred(_meta, Vector2(INNER_LEFT, y + meta_font.get_ascent(meta_px)),
			Vector2(lane, float(meta_px) * 1.4))
	_place(_view, META_ROLE, w, footer_base)
	_place_side(_side, META_ROLE, w)
	EntityLabel.settle_flags(self, 1 if flag != null else 0)


func _plan(bold: Font, lane: float, flag: Texture2D) -> Dictionary:
	var options: Array = EntityLabel.heading_role_options(HEAD_ROLES)
	for raw in options:
		var opt: Dictionary = raw
		var px: int = int(opt["px"])
		var adv: float = EntityLabel.heading_flag_advance(float(px), flag)
		if _club_name != "" and _w(bold, _club_name, px) <= maxf(lane - adv, 0.0):
			return {"role": opt["role"], "px": px, "text": _club_name,
				"muted": _muted_code(), "flag_adv": adv}
	if _code != "":
		for raw in options:
			var opt: Dictionary = raw
			var px: int = int(opt["px"])
			var adv: float = EntityLabel.heading_flag_advance(float(px), flag)
			if _w(bold, _code, px) <= maxf(lane - adv, 0.0):
				return {"role": opt["role"], "px": px, "text": _code,
					"muted": "", "flag_adv": adv}
	var last: Dictionary = options[options.size() - 1]
	var px: int = int(last["px"])
	var adv: float = EntityLabel.heading_flag_advance(float(px), flag)
	return {"role": last["role"], "px": px,
		"text": ChromeRhythm.fit(_club_name, bold, px, maxf(lane - adv, 0.0)),
		"muted": "", "flag_adv": adv}


func _muted_code() -> String:
	if _code == "" or _code == _club_name:
		return ""
	return _code


func _fit_rows(flags: Array, region_h: float, heights: Array) -> Dictionary:
	var shown: Array = flags.duplicate()
	var needed := _stack_h(shown, heights[0], heights[1], heights[2], heights[3])
	for idx in [2, 3, 1]:
		if needed > region_h and bool(shown[idx]):
			shown[idx] = false
			needed = _stack_h(shown, heights[0], heights[1], heights[2], heights[3])
	return {"flags": shown, "needed": needed}


func _stack_h(flags: Array, name_h: float, code_h: float, nick_h: float,
		meta_h: float) -> float:
	var heights := [name_h, code_h, nick_h, meta_h]
	var total := 0.0
	var shown := 0
	for i in range(4):
		if not bool(flags[i]):
			continue
		total += float(heights[i])
		shown += 1
	return total + maxf(float(shown - 1), 0.0) * ChromeRhythm.ROW_PAD


func _w(font: Font, text: String, px: int) -> float:
	if text == "":
		return 0.0
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


func _place_centred(label: Label, at: Vector2, extent: Vector2) -> void:
	label.position = at
	label.size = extent


func _place_side(label: Label, role: StringName, w: float) -> void:
	var px: int = UiTypography.size(role)
	var font := label.get_theme_font("font")
	var height: float = font.get_height(px) if font != null else float(px)
	label.position = Vector2(0.0, -(height + 2.0))
	label.size = Vector2(w, float(px) * 1.4)


func _place(label: Label, role: StringName, w: float, baseline: float) -> void:
	var px: int = UiTypography.size(role)
	var font := label.get_theme_font("font")
	var ascent: float = font.get_ascent(px) if font != null else float(px)
	label.position = Vector2(0.0, baseline - ascent)
	label.size = Vector2(w, float(px) * 1.4)


func _label(node_name: String, role: StringName) -> Label:
	var label := Label.new()
	label.name = node_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTypography.apply(label, role)
	return label
