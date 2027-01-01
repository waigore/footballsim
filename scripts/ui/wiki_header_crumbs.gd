class_name WikiHeaderCrumbs
extends RefCounted


const SIZE := &"label"
const GAP := 6.0
const FLOOR_W := 46.0
const PAD := 22.0


static func pill_height(design_h: float, touch: bool) -> float:
	return maxf(UiChrome.tap_h(design_h, touch),
		ChromeRhythm.pitch(design_h, UiTheme.bold(), SIZE))


static func row_base(design_h: float, size: Variant) -> float:
	return ChromeRhythm.row_baseline(design_h, UiTheme.bold(), size)


static func _width(font: Font, label: String) -> float:
	return maxf(FLOOR_W, ChromeRhythm.width(font, label, SIZE) + PAD)


static func _sep(font: Font) -> float:
	return GAP * 2.0 + ChromeRhythm.width(font, ChromeRhythm.PLAY, SIZE)


static func _cue(font: Font) -> float:
	return ChromeRhythm.width(font, ChromeRhythm.ELLIPSIS, SIZE) + GAP \
		+ ChromeRhythm.width(font, ChromeRhythm.PLAY, SIZE) + GAP


static func _fit(font: Font, label: String, room: float) -> Dictionary:
	var full: float = _width(font, label)
	if full <= room + 0.01:
		return {"width": full, "label": label}
	var w: float = maxf(room, 0.0)
	var text: String = ChromeRhythm.fit(label, font, SIZE, maxf(w - PAD, 0.0))
	return {"width": w, "label": text}


static func plan(trail: Array, font: Font, room_w: float) -> Dictionary:
	var sep: float = _sep(font)
	var labels: Array = []
	var widths: Array = []
	var all_w := 0.0
	for i in range(trail.size()):
		var entry: Dictionary = trail[i]
		var label := WikiModel.label(str(entry["page"]), str(entry["id"]))
		var w: float = _width(font, label)
		labels.append(label)
		widths.append(w)
		all_w += w + (sep if i > 0 else 0.0)
	var cue: bool = trail.size() > 1 and all_w > room_w + 0.01
	var pills: Array = []
	if not cue:
		for i in range(trail.size()):
			var label_w: float = float(widths[i])
			if label_w > room_w + 0.01:
				var fit := _fit(font, str(labels[i]), room_w)
				pills.append({"index": i, "label": str(fit["label"]),
					"width": float(fit["width"])})
			else:
				pills.append({"index": i, "label": str(labels[i]), "width": label_w})
		return {"cue": false, "pills": pills, "sep": sep}
	var item_room: float = maxf(room_w - _cue(font), 0.0)
	var used := 0.0
	for i in range(trail.size() - 1, -1, -1):
		var step: float = float(widths[i]) + (sep if not pills.is_empty() else 0.0)
		if used + step > item_room + 0.01:
			if pills.is_empty():
				var fit := _fit(font, str(labels[i]), item_room)
				pills.push_front({"index": i, "label": str(fit["label"]),
					"width": float(fit["width"])})
			break
		used += step
		pills.push_front({"index": i, "label": str(labels[i]), "width": float(widths[i])})
	return {"cue": true, "pills": pills, "sep": sep}
