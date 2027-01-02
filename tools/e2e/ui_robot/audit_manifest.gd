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
	var min_hud_records: int = int(manifest.get("min_hud_records", 0))
	if labels.is_empty() and state_keys.is_empty() and min_labels <= 0 \
			and min_hud_records <= 0:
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
	if min_hud_records > 0:
		var painted: int = int(state.get("hud_records", 0))
		if painted < min_hud_records:
			out.append({"locator": "hud_records:%d" % min_hud_records,
				"detail": "expected at least %d painted hud typography records, found %d"
				% [min_hud_records, painted]})
	return out


static func surface_record_count(surface: StringName) -> int:
	var count := 0
	for raw in UiTypography.records():
		if not (raw is Dictionary):
			continue
		var rec_surface := StringName((raw as Dictionary).get("surface", &""))
		if rec_surface == surface or rec_surface == &"*":
			count += 1
	return count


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
		if ctrl.size.x <= 0.0 or ctrl.size.y <= 0.0:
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
