class_name DebugUiTree
extends RefCounted


const SKIP_NAMES := ["DebugHost"]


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
