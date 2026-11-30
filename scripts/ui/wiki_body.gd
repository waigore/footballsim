class_name WikiBody
extends Control


const MARGIN := WikiBodyLayout.MARGIN
const COMPACT_MARGIN := WikiBodyLayout.COMPACT_MARGIN
const GAP := WikiBodyLayout.GAP
const COMPACT_GAP := WikiBodyLayout.COMPACT_GAP
const SECTION_H := WikiBodyLayout.SECTION_H
const SECTION_COMPACT_H := WikiBodyLayout.SECTION_COMPACT_H
const NOTE_H := WikiBodyLayout.NOTE_H
const KV_H := WikiBodyLayout.KV_H
const BAR_H := WikiBodyLayout.BAR_H
const SPARK_H := WikiBodyLayout.SPARK_H
const SPARK_COMPACT_H := WikiBodyLayout.SPARK_COMPACT_H
const CHIP_H := WikiBodyLayout.CHIP_H
const HEADER_ROW := WikiBodyLayout.HEADER_ROW
const GRID_HEAD := WikiBodyLayout.GRID_HEAD
const GRID_ROW := WikiBodyLayout.GRID_ROW
const GRID_COMPACT_ROW := WikiBodyLayout.GRID_COMPACT_ROW
const DOOR_H := WikiBodyLayout.DOOR_H
const TAP_ROW_H := WikiBodyLayout.TAP_ROW_H

var f_bold: FontFile
var f_med: FontFile
var f_body: FontFile
var touch := false
var scroll := 0.0

var _rows: Array = []
var _height := 0.0
var _focus := -1
var mouse := Vector2(-1000, -1000)


var hints := DateHints.new()


var names := InterestNames.new()


var followed := {}


var _layer: Control = null

var _sticky_layer: Control = null

var _pool: Array = []

var _sticky_pool: Array = []

var _sticky_bg: Array = []

var _epoch := 0

var _followed_hash := 0

func _ready() -> void:
	f_bold = UiTheme.bold()
	f_med = UiTheme.medium()
	f_body = UiTheme.body()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_ensure_layer()


static func layout(blocks: Array, width: float, compact: bool = false,
		touch: bool = false) -> Dictionary:
	return WikiBodyLayout.build(blocks, width, compact, touch)

func set_page(page: Dictionary, compact: bool = false) -> void:
	var built := layout(page.get("blocks", []), size.x, compact, touch)
	_rows = built["rows"]
	_height = float(built["height"])
	scroll = 0.0
	_focus = -1
	_epoch += 1
	_sync()

func max_scroll() -> float:
	return maxf(0.0, _height - size.y)

func scroll_by(delta: float) -> void:
	scroll_to(scroll + delta)

func scroll_to(at: float) -> void:
	scroll = clampf(at, 0.0, max_scroll())
	_sync()

func rows() -> Array:
	return _rows

func content_height() -> float:
	return _height


func has_open_row_in_view() -> bool:
	for row in _rows:
		if str(row.get("k", "")) != "trow":
			continue
		if (row.get("target", {}) as Dictionary).is_empty():
			continue
		var rect: Rect2 = row["rect"]
		var top: float = rect.position.y - scroll
		if top + rect.size.y > 0.0 and top < size.y:
			return true
	return false


func hit(p: Vector2) -> Dictionary:
	var local := _content_point(p)
	if local.x < 0.0:
		return {}
	for row in _rows:
		var rect: Rect2 = row["rect"]
		if rect.has_point(local) and not (row.get("target", {}) as Dictionary).is_empty():
			return row["target"]
	return {}


func button_id(p: Vector2) -> String:
	var local := _content_point(p)
	if local.x < 0.0:
		return ""
	for row in _rows:
		if str(row.get("k", "")) != "door":
			continue
		if (row["rect"] as Rect2).has_point(local):
			return str(row.get("id", ""))
	return ""


func club_at(p: Vector2) -> String:
	var local := p - position
	if not Rect2(Vector2.ZERO, size).has_point(local):
		return ""
	return names.at(local)

func row_at(p: Vector2) -> int:
	var local := _content_point(p)
	if local.x < 0.0:
		return -1
	for i in range(_rows.size()):
		if (_rows[i]["rect"] as Rect2).has_point(local):
			return i
	return -1


func _content_point(p: Vector2) -> Vector2:
	var local := p - position
	if not Rect2(Vector2.ZERO, size).has_point(local):
		return Vector2(-1.0, -1.0)
	local.y += scroll
	return local


func head_rect(row: Dictionary) -> Rect2:
	var rect: Rect2 = row["rect"]
	var top: float = rect.position.y - scroll
	var body_end: float = float(row.get("table_end", rect.end.y)) - scroll
	var floor_y: float = maxf(body_end - rect.size.y, 0.0)
	return Rect2(rect.position.x, clampf(top, 0.0, maxf(floor_y, top)), rect.size.x, rect.size.y)


func _ensure_layer() -> void:
	if _layer != null:
		return
	_layer = Control.new()
	_layer.name = "Rows"
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(_layer)
	_sticky_layer = Control.new()
	_sticky_layer.name = "Heads"
	_sticky_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sticky_layer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(_sticky_layer)


func _sync() -> void:
	_ensure_layer()
	if _rows.is_empty():
		_hide_pool(_pool, 0)
		_hide_pool(_sticky_pool, 0)
		return
	hints.clear()
	names.clear()
	var followed_hash := hash(followed)
	if followed_hash != _followed_hash:
		_followed_hash = followed_hash
		_epoch += 1
	var focus_row := row_at(mouse) if mouse.x > -500.0 else -1
	var heads: Array = []
	var used := 0
	for i in range(_rows.size()):
		var row: Dictionary = _rows[i]
		if bool(row.get("sticky", false)):
			heads.append(row)
			continue
		var rect: Rect2 = row["rect"]
		var top: float = rect.position.y - scroll
		if top + rect.size.y < 0.0 or top > size.y:
			continue
		var node := _row_node(used)
		used += 1
		var shifted := Rect2(rect.position.x, top, rect.size.x, rect.size.y)
		_place(node, row, shifted, i == focus_row)
		_name_strip(row, shifted)
		_row_hints(row, top)
	_hide_pool(_pool, used)
	var head_used := 0
	for row in heads:
		var head := head_rect(row)
		if head.end.y <= 0.0 or head.position.y > size.y:
			continue
		var node := _sticky_node(head_used)
		_place(node, row, head, false)
		var bg := _sticky_bg_node(head_used)
		var pinned: bool = head.position.y > float(row["rect"].position.y) - scroll
		bg.visible = pinned
		bg.position = head.position
		bg.size = head.size
		head_used += 1
	_hide_pool(_sticky_pool, head_used)
	for i in range(head_used, _sticky_bg.size()):
		(_sticky_bg[i] as Control).visible = false


func _place(node: WikiRow, row: Dictionary, rect: Rect2, hovered: bool) -> void:
	node.followed = followed
	var same: bool = node.content_epoch == _epoch and node.hovered == hovered \
		and node.size == rect.size
	node.position = rect.position
	node.visible = true
	if same:
		return
	node.size = rect.size
	node.content_epoch = _epoch
	node.hovered = hovered
	node.show_row(row, hovered)


func _name_strip(row: Dictionary, rect: Rect2) -> void:
	var target: Dictionary = row.get("target", {})
	if str(target.get("page", "")) != WikiModel.TEAM:
		return
	if str(row.get("k", "")) == "chip":
		names.add(rect, str(target.get("id", "")))
		return
	var idx := int(row.get("club_cell", -1))
	var cells: Array = row.get("cells", [])
	if idx < 0 or idx >= cells.size():
		return
	var widths: Array = row["widths"]
	var inner: float = rect.size.x - 6.0
	var x: float = rect.position.x + 6.0
	for i in range(idx):
		x += inner * float(widths[i])
	names.add(Rect2(x, rect.position.y, inner * float(widths[idx]), rect.size.y), str(target["id"]))


func _row_hints(row: Dictionary, top: float) -> void:
	if str(row.get("k", "")) != "trow":
		return
	var dates: Dictionary = row.get("dates", {})
	if dates.is_empty():
		return
	var widths: Array = row["widths"]
	var cells: Array = row.get("cells", [])
	var rect: Rect2 = row["rect"]
	var x := rect.position.x + 6.0
	for i in range(cells.size()):
		var cw: float = (rect.size.x - 6.0) * float(widths[i])
		if dates.has(i):
			hints.add(Rect2(x, top + 2.0, cw, rect.size.y - 4.0), str(dates[i]))
		x += cw


func _row_node(index: int) -> WikiRow:
	while _pool.size() <= index:
		var node := WikiRow.new()
		node.name = "Row%d" % _pool.size()
		_layer.add_child(node)
		_pool.append(node)
	return _pool[index]


func _sticky_node(index: int) -> WikiRow:
	while _sticky_pool.size() <= index:
		var node := WikiRow.new()
		node.name = "Head%d" % _sticky_pool.size()
		_sticky_layer.add_child(node)
		_sticky_pool.append(node)
	return _sticky_pool[index]


func _sticky_bg_node(index: int) -> ColorRect:
	while _sticky_bg.size() <= index:
		var node := ColorRect.new()
		node.name = "HeadBg%d" % _sticky_bg.size()
		node.color = UiChrome.C_BG
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sticky_layer.add_child(node)
		_sticky_layer.move_child(node, 0)
		_sticky_bg.append(node)
	return _sticky_bg[index]


func _hide_pool(pool: Array, used: int) -> void:
	for i in range(used, pool.size()):
		(pool[i] as Control).visible = false


func _process(_d: float) -> void:
	_sync()
