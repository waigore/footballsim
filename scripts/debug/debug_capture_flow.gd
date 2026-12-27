class_name DebugCaptureFlow
extends Node


signal finished(key: String)
signal opened

const LAYER := 120

var host: DebugHost = null
var store: DebugIncidentStore = null
var layer: CanvasLayer = null
var overlay: DebugCapture = null
var full: Image = null
var prior_paused := false
var last_key := ""
var frame_capture: Callable = Callable()


func _init(owner_host: DebugHost, incident_store: DebugIncidentStore) -> void:
	name = "DebugCaptureFlow"
	host = owner_host
	store = incident_store


func is_open() -> bool:
	return layer != null


func open() -> void:
	if is_open() or not is_inside_tree():
		return
	var capture: Callable = frame_capture if frame_capture.is_valid() else Callable(FrameGrab, "read")
	full = capture.call(get_viewport())
	prior_paused = get_tree().paused
	get_tree().paused = true
	last_key = ""
	layer = CanvasLayer.new()
	layer.name = "DebugCaptureLayer"
	layer.layer = LAYER
	add_child(layer)
	overlay = DebugCapture.new()
	overlay.describe = describe
	overlay.cancelled.connect(close)
	overlay.closed.connect(close)
	overlay.submitted.connect(submit)
	layer.add_child(overlay)
	overlay.layout_banner(get_viewport().get_visible_rect().size)
	opened.emit()


func close() -> void:
	if not is_open():
		return
	layer.queue_free()
	layer = null
	overlay = null
	full = null
	get_tree().paused = prior_paused
	finished.emit(last_key)


func back() -> void:
	if overlay != null:
		overlay.back()


func describe(rect: Rect2) -> String:
	return DebugMatchProbe.label(host.game, rect) if DebugMatchProbe.active(host.game) else ""


func incident(rect: Rect2, tag: String, comment: String) -> Dictionary:
	var game: Node = host.game
	var states := {game: {"screen": DebugScreens.current(game)}}
	var out := {"tag": tag, "comment": comment,
		"created_at": Time.get_datetime_string_from_system(true),
		"rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y],
		"viewport_size": [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y],
		"screen": DebugScreens.current(game), "breadcrumbs": host.crumbs.snapshot()}
	if DebugMatchProbe.active(game):
		var summary := DebugMatchProbe.summary(game, host.trace)
		states[game] = summary
		if game.get("hud") != null:
			states[game.hud] = summary
		out["affected_pitch"] = DebugMatchProbe.affected_pitch(game, rect)
		out["affected_hud"] = DebugMatchProbe.affected_hud(game, rect)
		out["match_summary"] = summary
	out["affected_ui"] = DebugUiTree.affected(get_tree().root, rect, states)
	return out


func submit(rect: Rect2, tag: String, comment: String) -> void:
	var trace := {}
	if DebugMatchProbe.active(host.game):
		trace = DebugMatchProbe.trace_window(host.game, host.trace)
	var crop := FrameGrab.crop(full, rect, get_viewport().get_visible_rect().size)
	last_key = store.add(incident(rect, tag, comment), full, crop, trace)
	overlay.show_key(last_key, saved_text(trace))
	store.persist.call_deferred(last_key)


static func saved_text(trace: Dictionary) -> String:
	var parts: Array = ["screenshot", "UI tree", "breadcrumbs"]
	if not trace.is_empty():
		parts.append("%ds match trace (%d actions, %d frames)" % [
			int(DebugMatchProbe.ACTIONS_BEFORE), (trace.get("actions", []) as Array).size(),
			(trace.get("frames", []) as Array).size()])
	return "Saved: %s." % ", ".join(parts)
