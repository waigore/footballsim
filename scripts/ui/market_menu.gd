class_name MarketMenu
extends RefCounted


const ACT := "market:act:"
const GAP := 8.0
const BUTTON_H := 44.0
const INSET := 8.0
const MIN_W := 148.0
const LINE_H := 18.0
const LINE_AFTER := 6.0


static func line(items: Array, text: String, x: float, y: float, width: float) -> float:
	if text == "":
		return y
	var height: float = SheetLane.line_h(LINE_H, LINE_AFTER, UiTheme.medium(),
		SheetLane.NOTE_TEXT_SIZE)
	items.append({"id": "", "kind": "note", "label": text,
		"rect": Rect2(x, y, width, height)})
	return y + height + LINE_AFTER


static func line_width(text: String) -> float:
	return ChromeRhythm.width(UiTheme.medium(), text, SheetLane.NOTE_TEXT_SIZE)


static func fit(text: String, width: float) -> String:
	return ChromeRhythm.fit(text, UiTheme.medium(), SheetLane.NOTE_TEXT_SIZE, width)


static func is_menu(id: String) -> bool:
	return id.begins_with(ACT)


static func verb_of(id: String) -> String:
	return id.substr(ACT.length()) if id.begins_with(ACT) else ""


static func button_width(label: String, primary: bool) -> float:
	var size: int = 15 if primary else 12
	return maxf(MIN_W, ChromeRhythm.width(UiTheme.bold(), label, size) + INSET * 2.0)


static func strip_width(verbs: Array) -> float:
	var w := 0.0
	for verb in verbs:
		var row: Dictionary = verb
		w = maxf(w, button_width(str(row.get("label", "")), bool(row.get("primary", false))))
	return w


static func columns(verbs: Array, width: float, max_cols: int) -> int:
	var count := verbs.size()
	if count <= 0:
		return 1
	var w: float = minf(strip_width(verbs), width)
	var options: Array = [1]
	if max_cols >= 2 and count >= 2:
		options.push_front(2)
	if max_cols >= 4 and count >= 4:
		options.push_front(4)
	for cols in options:
		if float(cols) * w + float(cols - 1) * GAP <= width + 0.01:
			return cols
	return 1


static func height(verbs: Array, width: float, touch: bool, max_cols: int) -> float:
	if verbs.is_empty():
		return 0.0
	var cols := columns(verbs, width, max_cols)
	var rows := ceili(float(verbs.size()) / float(cols))
	var button_h: float = UiChrome.tap_h(BUTTON_H, touch)
	return float(rows) * button_h + float(rows - 1) * GAP


static func place(items: Array, x: float, y: float, width: float, touch: bool, verbs: Array,
		max_cols: int) -> float:
	if verbs.is_empty():
		return y
	var w: float = minf(strip_width(verbs), width)
	var cols := columns(verbs, width, max_cols)
	var button_h: float = UiChrome.tap_h(BUTTON_H, touch)
	var index := 0
	for verb in verbs:
		var row: Dictionary = verb
		var col := index % cols
		var band := floori(float(index) / float(cols))
		items.append({"id": ACT + str(row.get("verb", "")), "kind": "button",
			"label": str(row.get("label", "")), "primary": bool(row.get("primary", false)),
			"disabled": bool(row.get("disabled", false)),
			"rect": Rect2(x + float(col) * (w + GAP), y + float(band) * (button_h + GAP),
				w, button_h)})
		index += 1
	return y + height(verbs, width, touch, max_cols)
