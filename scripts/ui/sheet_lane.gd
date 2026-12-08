class_name SheetLane
extends RefCounted


const MARGIN := 24.0
const CAPTION_H := 20.0
const NOTE_H := 22.0
const SPACED := 4.0

var vp: Vector2
var y: float
var row_h: float
var gap: float


func _init(viewport: Vector2, top: float, height: float, row_gap: float = 6.0) -> void:
	vp = viewport
	y = top
	row_h = height
	gap = row_gap


func width() -> float:
	return vp.x - MARGIN * 2.0


func rect(h: float = -1.0) -> Rect2:
	return Rect2(MARGIN, y, width(), row_h if h < 0.0 else h)


func at(x: float, w: float, h: float = -1.0) -> Rect2:
	return Rect2(x, y, w, row_h if h < 0.0 else h)


func skip(amount: float) -> void:
	y += amount


func row(items: Array, item: Dictionary, h: float = -1.0, after: float = -1.0) -> Rect2:
	var box := rect(h)
	item["rect"] = box
	items.append(item)
	y += box.size.y + (gap if after < 0.0 else after)
	return box


func caption(items: Array, label: String, h: float = CAPTION_H,
		after: float = SPACED) -> Rect2:
	var box := rect(h)
	items.append({"id": "", "kind": "caption", "label": label, "rect": box})
	y += h + after
	return box


func note(items: Array, label: String, h: float = NOTE_H, after: float = SPACED) -> Rect2:
	var box := rect(h)
	items.append({"id": "", "kind": "note", "label": label, "rect": box})
	y += h + after
	return box
