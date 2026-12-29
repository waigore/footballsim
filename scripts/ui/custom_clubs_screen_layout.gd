class_name CustomClubsScreenLayout
extends RefCounted

const EDGE := 24.0
const ROW_H := 44.0
const GAP := 12.0
const PAD := 12.0
const CARD_H := 150.0
const BAD_H := 104.0
const BANNER_H := 48.0
const CREST := Vector2(56.0, 64.0)

var view = null


func _init(host: Control) -> void:
	view = host


func settle(viewport: Vector2 = Vector2.ZERO) -> void:
	var vp: Vector2 = viewport if viewport.x > 0.0 and viewport.y > 0.0 else view.get_viewport_rect().size
	view.size = vp
	view.position = Vector2.ZERO
	var narrow: bool = vp.x < 560.0
	var top_w: float = 116.0 if not narrow else 104.0
	view._back.position = Vector2(EDGE, 12.0)
	view._back.size = Vector2(top_w, ROW_H)
	view._new.text = view.new_short if narrow else view.new_text
	view._new.size = Vector2(view.new_w if not narrow else view.new_narrow_w, ROW_H)
	view._new.position = Vector2(vp.x - EDGE - view._new.size.x, 12.0)
	var title_x: float = EDGE + top_w + 8.0
	view._title.position = Vector2(title_x, 12.0)
	view._title.size = Vector2(maxf(view._new.position.x - 8.0 - title_x, 1.0), ROW_H)
	var top := 12.0 + ROW_H + GAP
	if not _fit_title(22 if narrow else 30):
		view._title.position = Vector2(EDGE, top - 4.0)
		view._title.size = Vector2(maxf(vp.x - 2.0 * EDGE, 1.0), 32.0)
		_fit_title(22)
		top += 32.0 + GAP * 0.5
	var content_w: float = ResponsiveGrid.usable_width(vp)
	view._banner.visible = view.banner_text != ""
	if view._banner.visible:
		view._banner.position = Vector2(EDGE, top)
		view._banner.size = Vector2(content_w, BANNER_H)
		view._banner_text.position = Vector2(PAD, 0.0)
		view._banner_text.size = Vector2(maxf(content_w - ROW_H - 2.0 * PAD, 1.0), BANNER_H)
		view._banner_close.position = Vector2(content_w - PAD - ROW_H, (BANNER_H - ROW_H) * 0.5)
		view._banner_close.size = Vector2(ROW_H, ROW_H)
		top += BANNER_H + GAP
	view._body.position = Vector2(0.0, top)
	view._body.size = Vector2(vp.x, maxf(vp.y - top, 1.0))
	_lay_body(vp)
	view.scroll = clampf(view.scroll, 0.0, view.max_scroll())
	view._shift()


func _fit_title(px: int) -> bool:
	var font: Font = view._title.get_theme_font("font")
	var text: String = view.title_text
	while font != null and px > 16 and font.get_string_size(
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > view._title.size.x:
		if text != view.title_short:
			text = view.title_short
		else:
			px -= 2
	view._title.text = text
	view._title.add_theme_font_size_override("font_size", px)
	return font == null or font.get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= view._title.size.x


func _lay_body(vp: Vector2) -> void:
	var grid := ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W, ResponsiveGrid.MAX_COLS)
	var x0: float = float(grid["x0"])
	var usable: float = float(grid["usable_w"])
	var cell_w: float = float(grid["cell_w"])
	var cols: int = int(grid["cols"])
	var gutter: float = float(grid["gutter"])
	var children: Array = view._body.get_children()
	var y := 0.0
	var i := 0
	while i < children.size():
		var node := children[i] as Control
		if _in_grid(node):
			var run: Array = []
			while i < children.size() and _in_grid(children[i] as Control):
				run.append(children[i] as Control)
				i += 1
			y = _lay_run(run, x0, cell_w, cols, gutter, y)
			continue
		node.set_meta("rest_y", y)
		node.position = Vector2(x0, y)
		if node is DoorButton:
			var cta_w: float = minf(usable, 360.0)
			node.position = Vector2(x0 + (usable - cta_w) * 0.5, y)
			node.size = Vector2(cta_w, ROW_H)
			y += ROW_H + GAP * 2.0
		else:
			node.size = Vector2(usable, 32.0)
			y += 32.0 + GAP * 0.5
		i += 1
	var bottom := 0.0
	for child in children:
		var node := child as Control
		bottom = maxf(bottom, float(node.get_meta("rest_y", 0.0)) + node.size.y)
	view._content_h = bottom


static func _in_grid(node: Control) -> bool:
	return node.name.begins_with("Card_") or node.name.begins_with("Bad_")


func _lay_run(run: Array, x0: float, cell_w: float, cols: int, gutter: float,
		y: float) -> float:
	var at := 0
	while at < run.size():
		var end: int = mini(at + cols, run.size())
		var row_h := 0.0
		for index in range(at, end):
			var item := run[index] as Control
			row_h = maxf(row_h, CARD_H if item.name.begins_with("Card_") else BAD_H)
		for index in range(at, end):
			var item := run[index] as Control
			var col: int = index - at
			var item_h: float = CARD_H if item.name.begins_with("Card_") else BAD_H
			item.set_meta("rest_y", y)
			item.position = Vector2(x0 + float(col) * (cell_w + gutter), y)
			item.size = Vector2(cell_w, item_h)
			if item.name.begins_with("Card_"):
				_lay_card(item, cell_w)
			else:
				_lay_bad(item, cell_w)
		y += row_h + GAP
		at = end
	return y


func _lay_card(card: Control, wide: float) -> void:
	var crest := card.get_child(0) as Control
	crest.position = Vector2(PAD, PAD)
	crest.size = CREST
	var text_x := PAD + CREST.x + PAD
	var name_label := card.get_node("Name") as Control
	name_label.position = Vector2(text_x, PAD + 4.0)
	name_label.size = Vector2(wide - text_x - PAD, 26.0)
	var detail := card.get_node("Detail") as Control
	detail.position = Vector2(text_x, PAD + 34.0)
	detail.size = Vector2(wide - text_x - PAD, 20.0)
	var row_doors := _doors_in(card)
	var each := (wide - 2.0 * PAD - GAP * float(row_doors.size() - 1)) / float(row_doors.size())
	for i in range(row_doors.size()):
		var door := row_doors[i] as Control
		door.position = Vector2(PAD + float(i) * (each + GAP), CARD_H - PAD - ROW_H)
		door.size = Vector2(each, ROW_H)


func _lay_bad(row: Control, wide: float) -> void:
	var door := _doors_in(row)[0] as Control
	door.size = Vector2(104.0, ROW_H)
	door.position = Vector2(wide - PAD - door.size.x, (BAD_H - ROW_H) * 0.5)
	var text_w := maxf(door.position.x - 2.0 * PAD, 1.0)
	var file := row.get_node("File") as Control
	file.position = Vector2(PAD, PAD)
	file.size = Vector2(text_w, 22.0)
	var why := row.get_node("Why") as Control
	why.position = Vector2(PAD, PAD + 26.0)
	why.size = Vector2(text_w, BAD_H - 2.0 * PAD - 26.0)
	why.clip_contents = true


static func _doors_in(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is DoorButton:
			out.append(child)
	return out
