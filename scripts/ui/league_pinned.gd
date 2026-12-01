class_name LeaguePinned
extends Control


var body: LeagueBody = null

var fonts: Dictionary = {}

var cache: Dictionary = {}

var strip := PinnedStrip.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(strip)


func _process(_delta: float) -> void:
	if body == null:
		return
	strip.settle(body.pinned, size)
