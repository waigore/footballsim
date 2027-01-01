class_name SheetLane
extends RefCounted


const MARGIN := 24.0
const CAPTION_H := 20.0
const NOTE_H := 22.0
const SPACED := 4.0
const CAPTION_SIZE := 10
const NOTE_TEXT_SIZE := 10
const TITLE_SIZE := 16


var vp: Vector2
var y: float
var row_h: float
var gap: float


static func line_h(design_h: float, after: float, font: Font, size: int) -> float:
	var step := maxf(design_h + after, ChromeRhythm.box_h(font, size) + ChromeRhythm.CLEAR)
	return maxf(step - after, 0.0)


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
	var height := line_h(h, after, UiTheme.bold(), CAPTION_SIZE)
	var box := rect(height)
	items.append({"id": "", "kind": "caption", "label": label, "rect": box})
	y += height + after
	return box


func note(items: Array, label: String, h: float = NOTE_H, after: float = SPACED) -> Rect2:
	var height := line_h(h, after, UiTheme.medium(), NOTE_TEXT_SIZE)
	var box := rect(height)
	items.append({"id": "", "kind": "note", "label": label, "rect": box})
	y += height + after
	return box


func wrapped_note(items: Array, label: String, h: float = NOTE_H,
		after: float = SPACED) -> Rect2:
	var role: StringName = &"caption"
	var font := UiTypography.font(role)
	var px := UiTypography.size(role)
	var count := WikiWrap.lines(font, label, px, maxf(width(), 1.0))
	var line_box := ChromeRhythm.box_h(font, px)
	var height := line_h(h, after, font, px) + float(maxi(count - 1, 0)) * line_box
	var box := rect(height)
	items.append({"id": "", "kind": "note", "label": label, "wrap": true, "rect": box})
	y += height + after
	return box
