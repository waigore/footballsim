class_name WikiRow
extends Control

var kind := ""
var followed := {}
var content_epoch := -1
var hovered := false
var row: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()


func clear() -> void:
	WikiText.clear(self)


func show_row(data: Dictionary, focused: bool) -> void:
	kind = str(data["k"])
	clear()
	var canvas := WikiRowCanvas.new(self, size, followed)
	match kind:
		"section":
			WikiRowHeadingView.paint_section(canvas, data)
		"note":
			WikiRowHeadingView.paint_note(canvas, data)
		"kv":
			WikiRowMetricView.paint_kv(canvas, data)
		"bar":
			WikiRowMetricView.paint_bar(canvas, data)
		"spark":
			WikiRowChartView.paint_spark(canvas, data)
		"curve":
			WikiRowChartView.paint_curve(canvas, data)
		"chip":
			WikiRowDoorView.paint_chip(canvas, data, focused)
		"thead":
			WikiRowTableView.paint_head(canvas, data)
		"trow":
			WikiRowTableView.paint_row(canvas, data, focused)
		"gridrow":
			WikiRowTableView.paint_grid(canvas, data)
		"door":
			WikiRowDoorView.paint_door(canvas, data, focused)
