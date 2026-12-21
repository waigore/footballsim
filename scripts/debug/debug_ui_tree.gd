class_name DebugUiTree
extends RefCounted


const SKIP_NAMES := ["DebugHost"]
const MAX_NODES := 300
const TREE_MAX := 1500


static func screen_rect(c: Control) -> Rect2:
	var xf := c.get_global_transform_with_canvas()
	return xf * Rect2(Vector2.ZERO, c.size)


static func shown(item: CanvasItem) -> bool:
	if not item.is_visible_in_tree():
		return false
	var layer := item.get_canvas_layer_node()
	return layer == null or layer.visible


static func hit(root: Node, p: Vector2) -> Control:
	var best: Control = null
	var best_depth := -1
	var stack: Array = [[root, 0]]
	while not stack.is_empty():
		var pair: Array = stack.pop_back()
		var node: Node = pair[0]
		var depth: int = pair[1]
		if SKIP_NAMES.has(str(node.name)):
			continue
		if node is CanvasItem and not shown(node as CanvasItem):
			continue
		if node is Control and depth >= best_depth and screen_rect(node as Control).has_point(p):
			best = node as Control
			best_depth = depth
		for child in node.get_children():
			stack.append([child, depth + 1])
	return best


static func affected(root: Node, rect: Rect2, states: Dictionary = {}) -> Array:
	var marked := {}
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if SKIP_NAMES.has(str(node.name)):
			continue
		if node is CanvasItem and not shown(node as CanvasItem):
			continue
		if node is Control and screen_rect(node as Control).intersects(rect):
			var up: Node = node
			while up != null and not marked.has(up):
				marked[up] = true
				if up == root:
					break
				up = up.get_parent()
		for child in node.get_children():
			stack.append(child)
	var out: Array = []
	_collect(root, marked, states, out)
	return out


static func tree(root: Node, limit: int = TREE_MAX) -> Array:
	var out: Array = []
	var stack: Array = [root]
	while not stack.is_empty() and out.size() < limit:
		var node: Node = stack.pop_back()
		if SKIP_NAMES.has(str(node.name)):
			continue
		if node is CanvasItem and not shown(node as CanvasItem):
			continue
		out.append(info(node))
		var kids := node.get_children()
		kids.reverse()
		stack.append_array(kids)
	return out


static func _collect(node: Node, marked: Dictionary, states: Dictionary, out: Array) -> void:
	if out.size() >= MAX_NODES:
		return
	if marked.has(node):
		out.append(info(node, states.get(node, {})))
	for child in node.get_children():
		_collect(child, marked, states, out)


static func info(node: Node, state: Dictionary = {}) -> Dictionary:
	var script: Script = node.get_script()
	var row := {"path": str(node.get_path()), "class": node.get_class(), "name": str(node.name),
		"script": script.resource_path if script != null else "",
		"visible": shown(node) if node is CanvasItem else true,
		"text": text_of(node), "children": node.get_child_count()}
	if node is Control:
		var r := screen_rect(node as Control)
		row["rect"] = [r.position.x, r.position.y, r.size.x, r.size.y]
	if not state.is_empty():
		row["state"] = state
	return row


static func text_of(node: Node) -> String:
	if node is Label or node is Button or node is LineEdit or node is RichTextLabel:
		return str(node.get("text"))
	return ""


static func describe(node: Node) -> String:
	if node == null:
		return ""
	var label := "%s:%s" % [node.get_class(), node.name]
	var text := text_of(node).strip_edges()
	if text != "":
		label += " \"%s\"" % text.left(40)
	return label
