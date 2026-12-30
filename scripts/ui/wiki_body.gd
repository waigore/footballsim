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
const CURVE_H := WikiBodyLayout.CURVE_H
const CURVE_COMPACT_H := WikiBodyLayout.CURVE_COMPACT_H
const MINI_CURVE_H := WikiBodyLayout.MINI_CURVE_H
const MINI_CURVE_COMPACT_H := WikiBodyLayout.MINI_CURVE_COMPACT_H
const CHIP_H := WikiBodyLayout.CHIP_H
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
var scroll_x := 0.0
var open_slot := ""
var open_stat := ""

var _rows: Array = []
var _raw_height := 0.0
var _hscroll_max := 0.0
var _focus := -1
var mouse := Vector2(-1000, -1000)

var scroll_metrics: Dictionary:
	get:
		return {
			"name": "WikiBody",
			"axes": {
				"v": {"raw": _raw_height, "view": size.y, "extent": content_height(),
					"max": max_scroll()},
			},
		}


var hints := DateHints.new()


var names := InterestNames.new()


var followed := {}


var _layer: Control = null

var _sticky_layer: Control = null

var _pool: WikiNodePool = null

var _sticky_pool: WikiNodePool = null

var _sticky_bg: WikiNodePool = null

var _epoch := 0

var _followed_hash := 0

var _palette: Dictionary = WikiClubPalette.neutral()

func _ready() -> void:
	f_bold = UiTheme.bold()
	f_med = UiTheme.medium()
	f_body = UiTheme.body()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_ensure_layer()


static func layout(blocks: Array, width: float, compact: bool = false,
		touch: bool = false, open_slot: String = "", open_stat: String = "") -> Dictionary:
	return WikiBodyLayout.build(blocks, width, compact, touch, open_slot, open_stat)

func set_page(page: Dictionary, compact: bool = false, keep_scroll: bool = false) -> void:
	var built := layout(page.get("blocks", []), size.x, compact, touch, open_slot, open_stat)
	_rows = built["rows"]
	_raw_height = float(built["height"])
	_hscroll_max = float(built.get("hscroll_max", 0.0))
	_palette = page.get("palette", WikiClubPalette.neutral())
	if keep_scroll:
		scroll = clampf(scroll, 0.0, max_scroll())
		scroll_x = clampf(scroll_x, 0.0, _hscroll_max)
	else:
		scroll = 0.0
		scroll_x = 0.0
	_focus = -1
	_epoch += 1
	_sync()

func max_scroll() -> float:
	return maxf(0.0, content_height() - size.y)


func scroll_x_max() -> float:
	return _hscroll_max


func scroll_x_by(delta: float) -> void:
	scroll_x = clampf(scroll_x + delta, 0.0, _hscroll_max)
	_sync()

func scroll_by(delta: float) -> void:
	scroll_to(scroll + delta)

func scroll_to(at: float) -> void:
	scroll = clampf(at, 0.0, max_scroll())
	_sync()

func clamp_scroll() -> void:
	scroll = clampf(scroll, 0.0, max_scroll())

func rows() -> Array:
	return _rows

func content_height() -> float:
	return ChromeRhythm.scroll_extent(_raw_height, size.y)


func hit(p: Vector2) -> Dictionary:
	var local := _content_point(p)
	if local.x < 0.0:
		return {}
	for row in _rows:
		var rect: Rect2 = row["rect"]
		if rect.has_point(local) and not (row.get("target", {}) as Dictionary).is_empty():
			return row["target"]
	return {}


func stat_at(p: Vector2) -> Dictionary:
	return WikiStatBlock.stat_at(_rows, _content_point(p))


func button_id(p: Vector2) -> String:
	var head := _head_door(p - position)
	if head != "":
		return head
	var local := _content_point(p)
	if local.x < 0.0:
		return ""
	for row in _rows:
		var kind := str(row.get("k", ""))
		if kind == "door":
			if (row["rect"] as Rect2).has_point(local):
				return str(row.get("id", ""))
			continue
		if kind == "bar":
			if str(row.get("slot_key", "")) != "" and (row["rect"] as Rect2).has_point(local):
				return "bar:toggle:%s" % str(row.get("slot_key", ""))
			continue
		if kind == "drawer":
			var close: Rect2 = row["close"]
			var area := Rect2((row["rect"] as Rect2).position + close.position, close.size)
			if area.has_point(local):
				return "bar:close:%s" % str(row.get("slot_key", ""))
			continue
		if kind != "trow":
			continue
		var action: Dictionary = row.get("action", {})
		if action.is_empty() or not bool(action.get("enabled", false)):
			continue
		if (row["rect"] as Rect2).has_point(local) \
				and _action_hit(row, local):
			return str(action.get("id", ""))
	return ""


func _head_door(local: Vector2) -> String:
	if not Rect2(Vector2.ZERO, size).has_point(local):
		return ""
	for i in range(_rows.size() - 1, -1, -1):
		var row: Dictionary = _rows[i]
		if not bool(row.get("sticky", false)):
			continue
		var table_id := str(row.get("table_id", ""))
		if table_id == "":
			continue
		var head := head_rect(row)
		if head.end.y <= 0.0 or head.position.y > size.y:
			continue
		if not head.has_point(local):
			continue
		var col := WikiTableLayout.head_column(row, local.x)
		var cols: Array = row.get("col_ids", [])
		var col_id := str(cols[col]) if col >= 0 and col < cols.size() else ""
		return "wikisort:%s:%s" % [table_id, col_id]
	return ""


func _action_hit(row: Dictionary, local: Vector2) -> bool:
	var widths: Array = row.get("widths", [])
	if widths.is_empty():
		return false
	var rect: Rect2 = row["rect"]
	var left := WikiTableLayout.cell_start(row, widths.size() - 1, rect)
	var right := rect.position.x + rect.size.x
	return local.x >= left - 4.0 and local.x <= right


func club_at(p: Vector2) -> String:
	var local := p - position
	if not Rect2(Vector2.ZERO, size).has_point(local):
		return ""
	return names.at(local)


func entity_at(p: Vector2) -> Dictionary:
	var local := p - position
	if not Rect2(Vector2.ZERO, size).has_point(local):
		return {}
	return names.entity_at(local)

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
	_pool = WikiNodePool.new(_layer, "Row", WikiNodePool.Kind.ROW)
	_sticky_pool = WikiNodePool.new(_sticky_layer, "Head", WikiNodePool.Kind.ROW)
	_sticky_bg = WikiNodePool.new(_sticky_layer, "HeadBg", WikiNodePool.Kind.RECT, true)


func _sync() -> void:
	_ensure_layer()
	clamp_scroll()
	scroll_x = clampf(scroll_x, 0.0, _hscroll_max)
	if _rows.is_empty():
		_pool.hide_from(0)
		_sticky_pool.hide_from(0)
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
		if bool(row.get("abs", false)) or str(row.get("k", "")) == "hscroll":
			row["scroll_x"] = scroll_x
		if bool(row.get("sticky", false)):
			heads.append(row)
			continue
		var rect: Rect2 = row["rect"]
		var top: float = rect.position.y - scroll
		if top + rect.size.y < 0.0 or top > size.y:
			continue
		var node := _pool.take(used) as WikiRow
		used += 1
		var shifted := Rect2(rect.position.x, top, rect.size.x, rect.size.y)
		_place(node, row, shifted, i == focus_row)
		for zone in WikiBodyLayout.name_zones(row, shifted):
			names.add_entity(zone["rect"], str(zone["id"]), str(zone.get("kind", InterestNames.CLUB)))
		for zone in WikiTableLayout.date_zones(row, top):
			hints.add(zone["rect"], zone["date"])
	_pool.hide_from(used)
	var head_used := 0
	for row in heads:
		var head := head_rect(row)
		if head.end.y <= 0.0 or head.position.y > size.y:
			continue
		var node := _sticky_pool.take(head_used) as WikiRow
		_place(node, row, head, false)
		var bg := _sticky_bg.take(head_used) as ColorRect
		bg.color = _palette.get("wash", UiChrome.C_BG) \
			if bool(_palette.get("themed", false)) else UiChrome.C_BG
		var pinned: bool = head.position.y > float(row["rect"].position.y) - scroll
		bg.visible = pinned
		bg.position = head.position
		bg.size = head.size
		head_used += 1
	_sticky_pool.hide_from(head_used)
	_sticky_bg.hide_from(head_used)


func _place(node: WikiRow, row: Dictionary, rect: Rect2, hovered: bool) -> void:
	node.followed = followed
	var rx := float(row.get("scroll_x", 0.0))
	var same: bool = is_same(node.row, row) and node.content_epoch == _epoch \
		and node.hovered == hovered and node.size == rect.size \
		and node.palette == _palette and is_equal_approx(node.scroll_x, rx)
	node.position = rect.position
	node.visible = true
	if same:
		return
	node.row = row
	node.size = rect.size
	node.content_epoch = _epoch
	node.hovered = hovered
	node.palette = _palette
	node.scroll_x = rx
	node.show_row(row, hovered, _palette)


func _process(_d: float) -> void:
	_sync()
