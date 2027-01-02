class_name MarketRationalePanel
extends Panel


const PAD_X := 12.0
const PAD_Y := 8.0
const ROLE := &"caption"
const SECTION_GAP := 4.0
const HEAD_GAP := 10.0
const MAX_SECTIONS := 4

var _heads: Array = []
var _bodies: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_build()


func _build() -> void:
	var px := UiTypography.size(ROLE)
	for i in range(MAX_SECTIONS):
		var head := WikiText.label(self, "Heading%d" % i, px, true, UiTheme.color(&"gold"))
		head.visible = false
		_heads.append(head)
		var body := WikiText.label(self, "Body%d" % i, &"caption", false, UiTheme.color(&"soft"))
		body.visible = false
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.clip_text = false
		_bodies.append(body)


static func item(x: float, y: float, width: float, raw: String,
		current_fee: int = 0, club_name: String = "") -> Dictionary:
	var made := {"id": "", "kind": "rationale", "raw": raw, "current_fee": current_fee,
		"club_name": club_name}
	var height := height_for(made, width)
	if height <= 0.0:
		return {}
	made["rect"] = Rect2(x, y, width, height)
	return made


static func height_for(item: Dictionary, width: float) -> float:
	var sections := MarketRationaleCopy.sections(item.get("raw", ""),
		int(item.get("current_fee", 0)), str(item.get("club_name", "")))
	if sections.is_empty():
		return 0.0
	var inner := maxf(width - PAD_X * 2.0, 1.0)
	var head_w := _head_width(sections, inner)
	var body_w := maxf(inner - head_w, 1.0)
	var total := PAD_Y
	for raw in sections:
		total += _section_height(raw, body_w) + SECTION_GAP
	return maxf(total - SECTION_GAP + PAD_Y, PAD_Y * 2.0)


static func _head_width(sections: Array, inner: float) -> float:
	var widest := 0.0
	for raw in sections:
		var row: Dictionary = raw
		widest = maxf(widest, ChromeRhythm.width(UiTheme.bold(), str(row.get("heading", "")),
			ROLE) + HEAD_GAP)
	if widest > inner - 40.0:
		return maxf(inner - 40.0, 1.0)
	return maxf(widest, 1.0)


static func _section_height(section: Dictionary, body_w: float) -> float:
	var lines: Array = section.get("lines", [])
	var head_h := ChromeRhythm.box_h(UiTheme.bold(), ROLE)
	var body_h := float(_lines_for(_joined(lines), body_w)) \
		* ChromeRhythm.box_h(UiTheme.medium(), ROLE)
	return maxf(head_h, body_h)


static func _lines_for(text: String, width: float) -> int:
	return WikiWrap.lines(UiTheme.medium(), text, UiTypography.size(ROLE), width)


static func _joined(lines: Array) -> String:
	var parts := PackedStringArray()
	for line in lines:
		parts.append(str(line))
	return "\n".join(parts)


func apply(rect: Rect2, item: Dictionary) -> void:
	position = rect.position
	size = rect.size
	visible = true
	var sections := MarketRationaleCopy.sections(item.get("raw", ""),
		int(item.get("current_fee", 0)), str(item.get("club_name", "")))
	if sections.is_empty():
		visible = false
		return
	add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), 8, UiTheme.color(&"border")))
	var inner := maxf(rect.size.x - PAD_X * 2.0, 1.0)
	var head_w := _head_width(sections, inner)
	var body_w := maxf(inner - head_w, 1.0)
	var cursor := PAD_Y
	for i in range(MAX_SECTIONS):
		cursor = _apply_section(i, sections, head_w, body_w, cursor)


func _apply_section(index: int, sections: Array, head_w: float, body_w: float,
		cursor: float) -> float:
	var head := _heads[index] as Label
	var body := _bodies[index] as Label
	if index >= sections.size():
		head.visible = false
		body.visible = false
		return cursor
	var row: Dictionary = sections[index]
	var text := _joined(row.get("lines", []))
	var head_h := ChromeRhythm.box_h(UiTheme.bold(), ROLE)
	var body_h := float(_lines_for(text, body_w)) \
		* ChromeRhythm.box_h(UiTheme.medium(), ROLE)
	head.visible = true
	head.text = str(row.get("heading", ""))
	WikiText.style(head, UiTypography.size(ROLE), true, UiTheme.color(&"gold"))
	head.position = Vector2(PAD_X, cursor)
	head.size = Vector2(head_w, head_h)
	body.visible = true
	body.text = text
	WikiText.style(body, ROLE, false, UiTheme.color(&"soft"))
	body.position = Vector2(PAD_X + head_w, cursor)
	body.size = Vector2(body_w, body_h)
	return cursor + maxf(head_h, body_h) + SECTION_GAP
