class_name LeaguePulseSheet
extends RefCounted


const HEADER := LeagueExtra.HEADER
const CHIP_H := 30.0
const CHIP_GAP := 8.0
const CAT_GAP := 6.0
const CHIP_TOP := 8.0
const NARROW_X := 520.0
const NOTE_H := 44.0
const NOTE_LINE_H := 20.0

var hints := DateHints.new()

var strip := PulseBoard.new()


static func chip_height(touch: bool) -> float:
	var role := PulsePill.SIZE
	var pitch := ChromeRhythm.pitch(CHIP_H, UiTypography.font(role), role, 6.0)
	return UiChrome.tap_h(pitch, touch)


static func note_height(text: String, width: float, floor_h: float) -> float:
	var role := &"caption"
	var font := UiTypography.font(role)
	var box := ChromeRhythm.box_h(font, role)
	if font == null or text == "":
		return maxf(floor_h, box)
	var measured := ceilf(font.get_multiline_string_size(text,
		HORIZONTAL_ALIGNMENT_LEFT, maxf(width, 1.0), UiTypography.size(role)).y)
	var lines := maxi(WikiWrap.lines(font, text, role, width), 1)
	return maxf(floor_h, maxf(measured, box * float(lines)))


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = [LeagueExtra.back_item(touch)]
	var grid := ResponsiveGrid.layout(vp)
	var x0 := float(grid["x0"])
	var room := float(grid["usable_w"])
	var cols := int(grid["cols"])
	var card_w := float(grid["cell_w"])
	var gutter := float(grid["gutter"])
	var xs: Array = grid["xs"]
	var chip_h: float = chip_height(touch)
	var y := HEADER + CHIP_TOP
	var lens_chips: Array = view.get("lens_chips", [])
	var lens_w: float = maxf((room - CHIP_GAP) / 2.0, 1.0)
	for i in range(lens_chips.size()):
		var chip: Dictionary = lens_chips[i]
		items.append({"id": str(chip.get("id", "")), "kind": "pulse_chip",
			"label": str(chip.get("label", "")), "selected": bool(chip.get("selected", false)),
			"touch": touch, "rect": Rect2(x0 + float(i) * (lens_w + CHIP_GAP), y, lens_w,
				chip_h)})
	y += chip_h + CHIP_GAP
	var cat_chips: Array = view.get("category_chips", [])
	var cat_cols := 2 if vp.x < NARROW_X else 4
	var cat_w: float = maxf((room - CHIP_GAP * float(cat_cols - 1)) / float(cat_cols), 1.0)
	var cat_rows := int(ceil(float(cat_chips.size()) / float(cat_cols)))
	for i in range(cat_chips.size()):
		var chip: Dictionary = cat_chips[i]
		var col: int = i % cat_cols
		var line: int = int(i / cat_cols)
		items.append({"id": str(chip.get("id", "")), "kind": "pulse_chip",
			"label": str(chip.get("label", "")), "selected": bool(chip.get("selected", false)),
			"touch": touch, "rect": Rect2(x0 + float(col) * (cat_w + CHIP_GAP),
				y + float(line) * (chip_h + CAT_GAP), cat_w, chip_h)})
	y += float(cat_rows) * (chip_h + CAT_GAP) + 4.0
	var arcs: Array = view.get("arcs", [])
	if arcs.is_empty():
		_append_empty(items, view, x0, room, y, chip_h)
		return items
	var top := y
	var col: int = 0
	var row_h := 0.0
	for raw in arcs:
		var arc: Dictionary = raw
		var card_h: float = PulseArcCard.measure(arc, card_w, touch)
		var card_rect := Rect2(float(xs[col]), top, card_w, card_h)
		items.append({"id": PulseArcCard.primary_door(arc), "kind": "pulse_card",
			"arc": arc, "touch": touch, "rect": card_rect})
		items.append_array(PulseArcCard.door_items(arc, card_rect, touch))
		row_h = maxf(row_h, card_h)
		col += 1
		if col >= cols:
			col = 0
			top += row_h + gutter
			row_h = 0.0
	if col > 0:
		top += row_h + gutter
	var footer := str(view.get("footer", ""))
	if footer != "":
		items.append({"id": "", "kind": "note", "label": footer,
			"rect": Rect2(x0, top, room, note_height(footer, room, NOTE_LINE_H))})
	return items


func _append_empty(items: Array, view: Dictionary, x0: float, room: float, y: float,
		chip_h: float) -> void:
	var empty: Dictionary = view.get("empty", {})
	var empty_text := str(empty.get("text", ""))
	var empty_h := note_height(empty_text, room, NOTE_H)
	items.append({"id": "", "kind": "note", "label": empty_text,
		"rect": Rect2(x0, y, room, empty_h)})
	var action: Dictionary = empty.get("action", {})
	if action.is_empty():
		return
	var width: float = minf(260.0, room)
	items.append({"id": str(action.get("id", "")), "kind": "pulse_button",
		"label": str(action.get("label", "")), "selected": true, "touch": bool(
			view.get("touch", false)), "rect": Rect2(x0, y + empty_h + 8.0, width, chip_h)})


func settle(items: Array, vp: Vector2) -> void:
	strip.size = Vector2(maxf(vp.x, 1.0), maxf(vp.y, 1.0))
	strip.settle(items)


func pulse_layer() -> Control:
	return strip

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, "WORLD PULSE", str(view.get("caption", "")), 0.0,
		true, bool(view.get("touch", false)))

# gd-tools: no cover end
