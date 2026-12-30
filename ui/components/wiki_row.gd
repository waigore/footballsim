class_name WikiRow
extends Control


const CHART := ["spark", "curve"]
const TABLE := ["thead", "trow", "gridrow", "hscroll"]
const RADAR := ["radar", "radarlegend"]

var kind := ""
var followed := {}
var content_epoch := -1
var hovered := false
var scroll_x := 0.0
var row: Dictionary = {}
var palette: Dictionary = WikiClubPalette.neutral()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()


func clear() -> void:
	WikiText.clear(self)


func show_row(row: Dictionary, hovered: bool, pal: Dictionary = {}) -> void:
	kind = str(row["k"])
	palette = pal if not pal.is_empty() else WikiClubPalette.neutral()
	clear()
	if TABLE.has(kind):
		WikiRowTable.paint(self, kind, row, hovered, followed, palette)
	elif CHART.has(kind):
		WikiRowChart.paint(self, kind, row, palette)
	elif RADAR.has(kind):
		WikiRowRadar.paint(self, row, palette)
	elif kind == "statcard":
		WikiRowStatCard.paint(self, row, palette)
	else:
		WikiRowChrome.paint(self, kind, row, hovered, followed, palette)
