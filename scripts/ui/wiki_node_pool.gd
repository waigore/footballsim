class_name WikiNodePool
extends RefCounted


enum Kind { ROW, CHIP, RECT, PANEL, LABEL }

var parent: Node
var prefix := ""
var kind := Kind.RECT
var front := false
var items: Array = []


func _init(owner: Node, node_prefix: String = "", node_kind: int = Kind.RECT,
		front_of_parent: bool = false) -> void:
	parent = owner
	prefix = node_prefix
	kind = node_kind
	front = front_of_parent


func take(index: int) -> Control:
	while items.size() <= index:
		items.append(_build(items.size()))
	return items[index] as Control


static func borrow(pool: Array, parent: Node, prefix: String, index: int,
		make: Callable, front: bool = false) -> Control:
	while pool.size() <= index:
		var node := make.call() as Control
		node.name = "%s%d" % [prefix, pool.size()]
		parent.add_child(node)
		if front:
			parent.move_child(node, 0)
		pool.append(node)
	return pool[index] as Control


static func hide_tail(pool: Array, used: int) -> void:
	for i in range(used, pool.size()):
		(pool[i] as Control).visible = false


func hide_from(used: int) -> void:
	for i in range(used, items.size()):
		(items[i] as Control).visible = false


func size() -> int:
	return items.size()


func _build(index: int) -> Control:
	var node := _node()
	if prefix != "":
		node.name = "%s%d" % [prefix, index]
	parent.add_child(node)
	if front:
		parent.move_child(node, 0)
	return node


func _node() -> Control:
	match kind:
		Kind.ROW:
			return WikiRow.new()
		Kind.CHIP:
			return WikiStripChip.new()
		Kind.PANEL:
			var panel := Panel.new()
			panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
			return panel
		Kind.LABEL:
			var label := Label.new()
			label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			label.clip_text = true
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			return label
		_:
			var rect := ColorRect.new()
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			return rect
