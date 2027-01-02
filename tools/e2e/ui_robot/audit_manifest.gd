class_name UiRobotAuditManifest
extends RefCounted


static func check(root: Control, manifest: Dictionary, state: Dictionary = {}) -> Array:
	var out: Array = []
	if manifest.is_empty():
		out.append({"locator": "manifest", "detail": "sub-pose has no node-presence manifest"})
		return out
	var labels: Array = manifest.get("labels", [])
	var state_keys: Array = manifest.get("state", [])
	var min_labels: int = int(manifest.get("min_labels", 0))
	if labels.is_empty() and state_keys.is_empty() and min_labels <= 0:
		out.append({"locator": "manifest", "detail": "empty node-presence manifest"})
		return out
	var texts: Array = visible_control_texts(root)
	for raw in labels:
		var token := str(raw)
		if token == "":
			continue
		if not has_token(texts, token):
			out.append({"locator": "label:%s" % token,
				"detail": "expected a visible control text containing '%s'" % token})
	if min_labels > 0 and texts.size() < min_labels:
		out.append({"locator": "labels:%d" % min_labels,
			"detail": "expected at least %d visible texts, saw %d" % [min_labels, texts.size()]})
	for raw in state_keys:
		var key := str(raw)
		if not bool(state.get(key, false)):
			out.append({"locator": "state:%s" % key,
				"detail": "expected live pose state '%s' was false" % key})
	return out


static func visible_control_texts(root: Control) -> Array:
	var out: Array = []
	if root == null:
		return out
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if not (node is Control):
			continue
		var ctrl: Control = node
		if not _is_shown(ctrl):
			continue
		if _effective_alpha(ctrl) <= 0.0:
			continue
		var raw_text: Variant = ctrl.get("text")
		if not (raw_text is String):
			continue
		var text := str(raw_text).strip_edges()
		if text == "":
			continue
		out.append(text)
	return out


static func _is_shown(node: Node) -> bool:
	var cur: Node = node
	while cur != null:
		if cur is CanvasItem and not (cur as CanvasItem).visible:
			return false
		cur = cur.get_parent()
	return true


static func _effective_alpha(node: Node) -> float:
	var alpha := 1.0
	var cur: Node = node
	while cur != null:
		if cur is CanvasItem:
			var ci := cur as CanvasItem
			alpha *= ci.modulate.a * ci.self_modulate.a
		cur = cur.get_parent()
	return alpha


static func has_token(texts: Array, token: String) -> bool:
	var needle := token.to_lower()
	for raw in texts:
		if str(raw).to_lower().contains(needle):
			return true
	return false
