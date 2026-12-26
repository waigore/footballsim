class_name LeagueFriendlyBoard
extends Control


var strip := CupTieList.new()
var standings := EuropeStageBoard.new()
var names: InterestNames = null
var table_mode := false


func _init() -> void:
	name = "FriendlyHub"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(standings)
	add_child(strip)
	standings.visible = false


func settle(parts: Dictionary, view: Dictionary, vp: Vector2) -> void:
	table_mode = bool(parts.get("table", false))
	standings.visible = table_mode
	strip.visible = true
	strip.settle(parts.get("strip", []) as Array)
	if not table_mode:
		return
	standings.view = view
	standings.names = names
	standings.size = vp
	standings.settle(parts.get("standings", []) as Array)


func name_zones() -> Array:
	return strip.name_zones()


func sync_sticky(scroll: float, hscroll: float) -> void:
	if table_mode and standings.visible:
		standings.sync_sticky(scroll, hscroll)
