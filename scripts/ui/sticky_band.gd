class_name StickyBand
extends RefCounted


var layer: Control = null

var _nodes: Array = []
var _bgs: Array = []
var _records: Array = []


func _init(host: Control, node_name: String = "Heads") -> void:
	layer = Control.new()
	layer.name = node_name
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	host.add_child(layer)


func clear() -> void:
	_records.clear()


func place(rect: Rect2, table_end: float) -> Panel:
	var index := _records.size()
	var bg := _bg(index)
	bg.position = rect.position
	bg.size = rect.size
	bg.visible = true
	var node := _node(index)
	node.position = rect.position
	node.size = rect.size
	node.visible = true
	_records.append({"node": node, "bg": bg, "rect": rect, "table_end": table_end})
	return node


func settle() -> void:
	_hide_tail(_nodes, _records.size())
	_hide_tail(_bgs, _records.size())


func sync(scroll: float, hscroll: float, clip_top: float) -> void:
	layer.position = Vector2(-hscroll, 0.0)
	for rec in _records:
		var rect: Rect2 = rec["rect"]
		var lift: float = clampf(scroll + clip_top - rect.position.y, 0.0,
			maxf(float(rec["table_end"]) - rect.end.y, 0.0))
		var at := Vector2(rect.position.x, rect.position.y + lift)
		(rec["node"] as Control).position = at
		(rec["bg"] as ColorRect).position = at


func rects() -> Array:
	var out: Array = []
	for rec in _records:
		var node := rec["node"] as Control
		if node.visible:
			out.append(Rect2(node.position + layer.position, node.size))
	return out


func _node(index: int) -> Panel:
	while _nodes.size() <= index:
		var panel := EuropeChromeParts.table_row()
		panel.name = "Head%d" % _nodes.size()
		layer.add_child(panel)
		_nodes.append(panel)
	return _nodes[index] as Panel


func _bg(index: int) -> ColorRect:
	while _bgs.size() <= index:
		var bg := ColorRect.new()
		bg.name = "Band%d" % _bgs.size()
		bg.color = UiChrome.C_BG
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(bg)
		_bgs.append(bg)
	return _bgs[index] as ColorRect


static func _hide_tail(pool: Array, used: int) -> void:
	for i in range(used, pool.size()):
		(pool[i] as Control).visible = false
