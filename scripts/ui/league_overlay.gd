class_name LeagueOverlay
extends Control


var ui_scale := 1.0
var fonts: Dictionary = {}
var panel: LeaguePanel = null
var active_pose := ""


var screen = null

var delete: LeagueDelete = null
var overwrite: LeagueOverwrite = null
var confirm: ConfirmSheet = null
var market_confirm: ConfirmSheet = null

var drawer: LeaguePanelView = null
var _overwrite_sheet: ConfirmSheet = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	drawer = LeaguePanelView.new()
	add_child(drawer)
	confirm = ConfirmSheet.new()
	confirm.name = "DeleteConfirm"
	add_child(confirm)
	market_confirm = ConfirmSheet.new()
	market_confirm.name = "MarketConfirm"
	add_child(market_confirm)
	var overwrite_sheet := ConfirmSheet.new()
	overwrite_sheet.name = "OverwriteConfirm"
	add_child(overwrite_sheet)
	_overwrite_sheet = overwrite_sheet
	if delete != null:
		delete.bind(confirm, screen)
	if overwrite == null and screen != null:
		var held = screen.get("overwrite")
		overwrite = held as LeagueOverwrite
	if overwrite != null:
		overwrite.bind(_overwrite_sheet, screen)
	if screen != null and screen.market_confirm != null:
		screen.market_confirm.bind(market_confirm, screen)

func design_vp() -> Vector2:
	var vp: Vector2 = size / maxf(ui_scale, 0.001)
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = get_viewport().get_visible_rect().size / maxf(ui_scale, 0.001)
	return vp


func _process(_delta: float) -> void:
	if delete != null and delete.is_open():
		delete.sync()
	if overwrite != null and overwrite.is_open():
		overwrite.sync()
	if screen != null and screen.market_confirm != null and screen.market_confirm.is_open():
		screen.market_confirm.sync()
	if drawer != null and panel != null:
		drawer.sync(design_vp(), panel, active_pose)
