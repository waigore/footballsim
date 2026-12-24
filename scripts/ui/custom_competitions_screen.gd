class_name CustomCompetitionsScreen
extends CustomClubsScreen

var competitions: Array:
	get:
		return clubs


func _init() -> void:
	super()
	name = "CustomCompetitions"
	title_text = "CUSTOM COMPETITIONS"
	title_short = "COMPETITIONS"
	new_text = "+  NEW COMPETITION"
	new_short = "+  NEW"
	new_w = 196.0
	new_narrow_w = 96.0
	empty_lead = "No custom competitions yet."
	empty_cta = "+  CREATE YOUR FIRST COMPETITION"
	_title.text = title_text
	_new.text = new_text


func _card(row: Dictionary) -> void:
	var panel := _panel("Card_" + str(row.get("id", "")))
	var badge := Panel.new()
	badge.name = "Badge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var accent := Color.from_string(str(row.get("accent", "")), UiTheme.color(&"gold"))
	var box := StyleBoxFlat.new()
	box.bg_color = accent
	box.set_corner_radius_all(6)
	badge.add_theme_stylebox_override("panel", box)
	panel.add_child(badge)
	var code := _label(badge, "Code", &"Band", 15, str(row.get("code", "")))
	code.set_anchors_preset(Control.PRESET_FULL_RECT)
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code.add_theme_color_override("font_color",
		Color(0.08, 0.08, 0.08) if accent.get_luminance() > 0.55 else Color.WHITE)
	_card_text(panel, row)
