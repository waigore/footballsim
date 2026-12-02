class_name StartPlate
extends RefCounted


const COUNTRY_SIZE := 10
const CAPTION_SIZE := 10
const FIELD_LABEL_SIZE := 10
const FIELD_SIZE := 15
const CHOICE_SIZE := 12
const BUTTON_SIZE := 15
const SWITCH_SIZE := 11
const SAVE_NAME_SIZE := 14
const SAVE_LINE_SIZE := 10
const DELETE_SIZE := 13

const CAPTION_DROP := 8.0
const FIELD_LABEL_DROP := 8.0
const FIELD_INSET := 10.0
const FIELD_BASELINE := 25.0
const CHOICE_RISE := 5.0
const ROW_RISE := 5.0
const STRIPE_W := 3.0
const SWITCH_INSET := 14.0
const TRACK_W := 46.0
const TRACK_H := 20.0
const KNOB_R := 7.0
const CARET_W := 2.0
const CARET_TOP := 9.0
const ROW_INSET := 12.0

static func build(pool: Array, parent: Node, index: int, kind: String) -> Control:
	while pool.size() <= index:
		var suffix := str(pool.size())
		var plate := _bare(suffix, kind)
		parent.add_child(plate)
		_dress(plate, kind)
		pool.append(plate)
	return pool[index] as Control


static func _bare(suffix: String, kind: String) -> Control:
	if kind == "country":
		var country := WikiText.new_label(ChromeDensity.read_size(COUNTRY_SIZE), true,
			UiTheme.color(&"gold"))
		country.name = "Country%s" % suffix
		return country
	if kind == "country_rule":
		var rule := ColorRect.new()
		rule.name = "CountryRule%s" % suffix
		rule.color = Color(1, 1, 1, 0.10)
		return rule
	if kind == "caption" or kind == "inline":
		var label := WikiText.new_label(ChromeDensity.read_size(CAPTION_SIZE), true,
			UiTheme.color(&"dim"))
		label.name = "%s%s" % [kind.capitalize(), suffix]
		return label
	var panel := Panel.new()
	panel.name = "%s%s" % [kind.capitalize().replace(" ", ""), suffix]
	return panel


static func _text_size(kind: String) -> int:
	if kind == "button":
		return BUTTON_SIZE
	return DELETE_SIZE if kind == "delete" else CHOICE_SIZE


static func _dress(root: Control, kind: String) -> void:
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	match kind:
		"field":
			WikiText.label(root, "Caption", ChromeDensity.read_size(FIELD_LABEL_SIZE), true,
				UiTheme.color(&"dim"))
			WikiText.label(root, "Value", ChromeDensity.read_size(FIELD_SIZE), true,
				UiTheme.color(&"text"))
			WikiText.block(root, "Caret", UiTheme.color(&"gold"), Vector2.ZERO,
				Vector2(CARET_W, 1.0)).visible = false
		"choice", "button", "delete":
			var label := WikiText.label(root, "Text", ChromeDensity.read_size(_text_size(kind)),
				true, UiTheme.color(&"text"))
			label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		"switch":
			var stripe := ColorRect.new()
			stripe.name = "Stripe"
			stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(stripe)
			WikiText.label(root, "Text", ChromeDensity.read_size(SWITCH_SIZE), true,
				UiTheme.color(&"text"))
			_knob(root, "Track")
			_knob(root, "Dot")
		"save_row":
			WikiText.label(root, "Name", ChromeDensity.read_size(SAVE_NAME_SIZE), true,
				UiTheme.color(&"text"))
			WikiText.label(root, "Line", ChromeDensity.read_size(SAVE_LINE_SIZE), false,
				UiTheme.color(&"dim"))


static func _knob(parent: Node, node_name: String) -> void:
	var knob := Panel.new()
	knob.name = node_name
	knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(knob)
