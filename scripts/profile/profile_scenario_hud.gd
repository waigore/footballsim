class_name ProfileScenarioHud
extends RefCounted


const HUD_REFRESH := 0.25
const FRAME_CAP_MS := 1000.0 / 60.0

var elapsed := 0.0
var layer: CanvasLayer = null
var label: Label = null


# gd-tools: no cover start
func open(parent: Node) -> void:
	if not DisplayCaps.can_read_frame():
		return
	layer = CanvasLayer.new()
	layer.layer = 60
	parent.add_child(layer)
	label = Label.new()
	label.add_theme_font_override("font", UiTheme.bold())
	label.add_theme_font_size_override("font_size", 12)
	label.position = Vector2(12, 12)
	layer.add_child(label)


func tick(delta: float, frames: Array, worst_ms: float, over_cap: int) -> void:
	if label == null:
		return
	elapsed += delta
	if elapsed < HUD_REFRESH:
		return
	elapsed = 0.0
	var count := frames.size()
	var seconds := _frames_seconds(frames)
	var fps := float(count) / maxf(0.001, seconds)
	var memory := float(Performance.get_monitor(Performance.MEMORY_STATIC)) / (1024.0 * 1024.0)
	label.text = "PERF %d fps  worst %.1f ms  %d over %.0f  %.0f MB" % [
		int(round(fps)), worst_ms, over_cap, FRAME_CAP_MS, memory]


func close() -> void:
	if layer != null and is_instance_valid(layer):
		layer.queue_free()
	layer = null
	label = null
# gd-tools: no cover end


static func frames_seconds(frames: Array) -> float:
	return _frames_seconds(frames)


static func _frames_seconds(frames: Array) -> float:
	var sum := 0.0
	for ms in frames:
		sum += float(ms) / 1000.0
	return sum
