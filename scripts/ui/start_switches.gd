class_name StartSwitches
extends RefCounted


const SWITCH_SIZE := 11
const STRIPE_W := 3.0
const STRIPE_PAD := 6.0
const SWITCH_INSET := 14.0
const TRACK_W := 46.0
const TRACK_H := 20.0
const KNOB_R := 7.0
const KNOB_LEFT := 13.0
const KNOB_RIGHT := 32.0

var _pool: Array = []


func controls() -> Array:
	return _pool


func settle(parent: Node, items: Array) -> void:
	var used := 0
	for item in items:
		_switch_at(parent, used, item["rect"] as Rect2, item)
		used += 1
	BoardPool.hide_tail(_pool, used)


func _switch_at(parent: Node, index: int, rect: Rect2, item: Dictionary) -> void:
	var on := bool(item.get("selected", false))
	var panel := BoardPool.at(BoardPool.pool(_pool, parent, index, "Switch",
		_build_switch), rect, UiTheme.color(&"panel"), 6, UiTheme.color(&"border"))
	var stripe := panel.get_node("Stripe") as ColorRect
	stripe.position = Vector2(0.0, STRIPE_PAD)
	stripe.size = Vector2(STRIPE_W, maxf(rect.size.y - STRIPE_PAD * 2.0, 0.0))
	stripe.color = UiTheme.color(&"gold")
	var label := panel.get_node("Text") as Label
	WikiText.fill_color(label, UiTheme.color(&"text"))
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(SWITCH_INSET, ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), SWITCH_SIZE)),
		maxf(rect.size.x - SWITCH_INSET - TRACK_W - 16.0, 0.0))
	label.visible = true
	var track := panel.get_node("Track") as Panel
	track.position = Vector2(rect.size.x - TRACK_W - 16.0, rect.size.y * 0.5 - TRACK_H * 0.5)
	track.size = Vector2(TRACK_W, TRACK_H)
	WikiText.style_panel(track,
		UiTheme.color(&"gold").darkened(0.1) if on else UiTheme.color(&"panel_light"), 9,
		UiTheme.color(&"gold") if on else UiTheme.color(&"border"), 1)
	var dot := panel.get_node("Dot") as Panel
	dot.position = Vector2(KNOB_RIGHT if on else KNOB_LEFT, TRACK_H * 0.5) - Vector2(
		KNOB_R, KNOB_R)
	dot.size = Vector2(KNOB_R * 2.0, KNOB_R * 2.0)
	WikiText.style_panel(dot, UiTheme.color(&"ink") if on else UiTheme.color(&"dim"), int(KNOB_R))


func _build_switch(panel: Panel) -> void:
	var stripe := ColorRect.new()
	stripe.name = "Stripe"
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(stripe)
	WikiText.label(panel, "Text", ChromeDensity.read_size(SWITCH_SIZE), true,
		UiTheme.color(&"text"))
	for part in ["Track", "Dot"]:
		var node := Panel.new()
		node.name = part
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(node)
