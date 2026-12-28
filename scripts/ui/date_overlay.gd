class_name DateOverlay
extends Control


var screen = null

var body = null


var rows_local := false
var cache := {}

var tooltip: DateTooltip = null


static func attach(sheet, window, local_rows: bool) -> DateOverlay:
	var out := DateOverlay.new()
	out.screen = sheet
	out.body = window
	out.rows_local = local_rows
	sheet.add_child(out)
	return out

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	tooltip = DateTooltip.new()
	tooltip.name = "Tooltip"
	add_child(tooltip)


func showing() -> bool:
	return screen != null and (not bool(screen.touch) or bool(screen.holding))


static func sheet_list_open(target: Variant) -> bool:
	if target == null:
		return false
	var pinned: Variant = target.get("pinned")
	if pinned is Object and (pinned as Object).has_method("list_open") \
			and bool((pinned as Object).call("list_open")):
		return true
	if str(target.get("mode")) != "wizard":
		return false
	var state: Variant = target.get("state")
	if state == null:
		return false
	var wizard: Variant = state.get("wizard")
	return wizard is Dictionary and str((wizard as Dictionary).get("floor_open", "")) != ""


func zone_at() -> Dictionary:
	if screen == null:
		return {}
	var p: Vector2 = screen.mouse
	var zone: Dictionary = screen.hints.at(p)
	if not zone.is_empty() or body == null or screen.rows_hints == null:
		return zone
	if sheet_list_open(screen):
		return zone
	if not Rect2(body.position, body.size).has_point(p):
		return zone
	var origin: Vector2 = body.position if rows_local else Vector2.ZERO
	var offset := Vector2(0.0, body.scroll)
	if not rows_local:
		offset = Vector2(body.hscroll, body.scroll)
	var found: Dictionary = screen.rows_hints.at(p - origin + offset)
	if found.is_empty():
		return zone
	var out: Dictionary = found.duplicate()
	out["rows"] = true
	return out


func _visible_rect(content: Rect2) -> Rect2:
	if body == null:
		return content
	var origin: Vector2 = body.position if rows_local else Vector2.ZERO
	var offset := Vector2(0.0, body.scroll)
	if not rows_local:
		offset = Vector2(body.hscroll, body.scroll)
	return Rect2(content.position + origin - offset, content.size)


func _process(_delta: float) -> void:
	_settle()


func _settle() -> void:
	if tooltip == null:
		return
	if not showing():
		tooltip.visible = false
		return
	var zone := zone_at()
	if zone.is_empty():
		tooltip.visible = false
		return
	var vp: Vector2 = screen.design_vp()
	tooltip.show_zone(zone, vp)
	show_text(zone, vp)


func show_text(zone: Dictionary, vp: Vector2) -> void:
	var text := str(zone.get("text", ""))
	if text == "" or tooltip == null:
		return
	var rect: Rect2 = zone["rect"]
	if bool(zone.get("rows", false)):
		rect = _visible_rect(rect)
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	tooltip.visible = true
	tooltip.show_text(text, rect, vp, floor_y)
