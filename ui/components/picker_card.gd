class_name PickerCard
extends Panel

const VIEW := "VIEW CLUB  ›"
const ABBR_ROLE := &"hero"
const NAME_ROLE := &"subhead"
const NICK_ROLE := &"label"
const META_ROLE := &"caption"

var side_label := "HOME"

var club_id := ""

var _accent: ColorRect = null
var _abbr: Label = null
var _name: Label = null
var _nick: Label = null
var _meta: Label = null
var _view: Label = null
var _side: Label = null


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
	_abbr = _label("Abbr", ABBR_ROLE)
	add_child(_abbr)
	_name = _label("Name", NAME_ROLE)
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
	var ink: Color = UiTheme.color(&"gold") if followed else UiTheme.color(&"text")
	_abbr.text = str(team.get("abbr", ""))
	_name.text = str(team.get("name", "")).to_upper()
	_nick.text = str(team.get("nickname", "")).to_upper()
	_meta.text = "%s  ·  %s" % [str(team.get("formation", "")),
		str(team.get("manager", "")).to_upper()]
	_side.text = side_label
	for label in [_abbr, _name]:
		label.add_theme_color_override("font_color", ink)
	_accent.color = team.get("color", UiTheme.color(&"gold"))
	settle()


func settle() -> void:
	var w := size.x
	var h := size.y
	_nick.visible = h >= 156.0
	_meta.visible = h >= 118.0
	_accent.position = Vector2(1.0, 1.0)
	_accent.size = Vector2(6.0, maxf(h - 2.0, 0.0))
	_place(_abbr, ABBR_ROLE, w, h * 0.30)
	_place(_name, NAME_ROLE, w, h * 0.50)
	_place(_nick, NICK_ROLE, w, h * 0.64)
	_place(_meta, META_ROLE, w, h * 0.80)
	_place(_view, META_ROLE, w, h - 12.0)
	_place_side(_side, META_ROLE, w)
	var flag: Texture2D = EntityLabel.club_flag(club_id)
	var box := EntityLabel.icon_size(h * 0.5)
	var abbr_w: float = InterestNames.width(UiTheme.bold(), _abbr.text, ABBR_ROLE)
	var abbr_px: float = float(UiTypography.size(ABBR_ROLE))
	var centre: float = h * 0.30 - abbr_px * 0.75 + abbr_px * 0.5
	EntityLabel.flag_at(self, 0, Vector2(w * 0.5 - abbr_w * 0.5 - box.x - 8.0,
		centre - box.y * 0.5), box.y, flag)
	EntityLabel.settle_flags(self, 1 if flag != null else 0)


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
