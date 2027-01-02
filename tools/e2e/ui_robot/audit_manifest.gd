class_name UiRobotAuditManifest
extends RefCounted

const RULE := "pose_unpopulated"


static func check(screen_id: String, root: Control, manifest: Array,
		context: Dictionary = {}) -> Array:
	var out: Array = []
	if manifest.is_empty():
		out.append(UiRobotAudit.make_finding(screen_id, RULE, "manifest",
			"expected >= 1 rendered manifest requirements, found 0"))
		return out
	var controls: Array = []
	if root != null:
		_collect(root, controls)
	for raw in manifest:
		if not (raw is Dictionary):
			continue
		var req: Dictionary = raw
		var kind := str(req.get("kind", ""))
		if kind == "context_bool":
			_check_context_bool(screen_id, req, context, out)
			continue
		if kind == "hud_records":
			_check_hud_records(screen_id, req, out)
			continue
		var minimum := int(req.get("min", 1))
		var label := str(req.get("label", _default_label(req)))
		var actual := _count(controls, req)
		if actual < minimum:
			out.append(UiRobotAudit.make_finding(screen_id, RULE, label,
				"expected >= %d rendered %s, found %d" % [minimum, label, actual]))
	return out


static func _collect(node: Node, out: Array) -> void:
	if node is Control:
		var ctrl := node as Control
		if not ctrl.visible or not ctrl.is_visible_in_tree():
			return
		if _is_rendered(ctrl):
			out.append(ctrl)
	for ch in node.get_children():
		_collect(ch, out)


static func _is_rendered(ctrl: Control) -> bool:
	if ctrl == null:
		return false
	if not ctrl.visible or not ctrl.is_visible_in_tree():
		return false
	var rect := ctrl.get_global_rect()
	if rect.size.x <= 0.5 or rect.size.y <= 0.5:
		return false
	return UiRobotAuditGeom.effective_alpha(ctrl) > UiRobotAuditGeom.ALPHA_FLOOR


static func _count(controls: Array, req: Dictionary) -> int:
	var n := 0
	for raw in controls:
		if _matches(raw as Control, req):
			n += 1
	return n


static func _matches(ctrl: Control, spec: Dictionary) -> bool:
	if not _matches_basic(ctrl, spec):
		return false
	var child_spec = spec.get("child", null)
	if child_spec is Dictionary:
		if not _descendant_matches(ctrl, child_spec as Dictionary):
			return false
	return true


static func _matches_basic(ctrl: Control, spec: Dictionary) -> bool:
	if spec.has("type") and not _is_type(ctrl, str(spec["type"])):
		return false
	if spec.has("names"):
		var names: Array = spec["names"]
		if not names.has(str(ctrl.name)):
			return false
	if spec.has("prefixes"):
		var prefixes: Array = spec["prefixes"]
		var found := false
		for prefix in prefixes:
			if str(ctrl.name).begins_with(str(prefix)):
				found = true
				break
		if not found:
			return false
	if spec.has("scope") and not _has_ancestor_type(ctrl, str(spec["scope"])):
		return false
	if bool(spec.get("nonempty", false)) and _text_of(ctrl).strip_edges() == "":
		return false
	if spec.has("contains"):
		var needle := str(spec["contains"]).to_upper()
		if not _text_of(ctrl).to_upper().contains(needle):
			return false
	return true


static func _descendant_matches(node: Node, spec: Dictionary) -> bool:
	for ch in node.get_children():
		if ch is Control:
			if _is_rendered(ch as Control) and _matches(ch as Control, spec):
				return true
			if _descendant_matches(ch, spec):
				return true
		elif _descendant_matches(ch, spec):
			return true
	return false


static func _is_type(node: Node, type_name: String) -> bool:
	match type_name:
		"Label":
			return node is Label
		"Button":
			return node is Button
		"Panel":
			return node is Panel
		"PanelContainer":
			return node is PanelContainer
		"ColorRect":
			return node is ColorRect
		"HeadlineCard":
			return node is HeadlineCard
		"StoryPill":
			return node is StoryPill
		"PlanRow":
			return node is PlanRow
		"PlanChip":
			return node is PlanChip
		"PlanRowStrip":
			return node is PlanRowStrip
		"LeaguePanelView":
			return node is LeaguePanelView
		"LeagueWatchConfirm":
			return node is LeagueWatchConfirm
		"DoorButton":
			return node is DoorButton
		"WikiScreen":
			return node is WikiScreen
		"ReportBoard":
			return node is ReportBoard
	return false


static func _has_ancestor_type(node: Node, type_name: String) -> bool:
	var cur := node.get_parent()
	while cur != null:
		if cur is Node and _is_type(cur as Node, type_name):
			return true
		cur = cur.get_parent()
	return false


static func _text_of(ctrl: Control) -> String:
	if ctrl is Label:
		return (ctrl as Label).text
	if ctrl is Button:
		return (ctrl as Button).text
	if ctrl is RichTextLabel:
		return (ctrl as RichTextLabel).text
	return ""


static func _default_label(req: Dictionary) -> String:
	if req.has("prefixes"):
		return "named %s *" % str(req.get("type", "Control"))
	if req.has("names"):
		return "named %s" % str((req["names"] as Array)[0])
	if req.has("type"):
		return "visible %s" % str(req["type"])
	return "manifest requirement"


static func _check_context_bool(screen_id: String, req: Dictionary, context: Dictionary,
		out: Array) -> void:
	var key := str(req.get("key", ""))
	var label := str(req.get("label", key))
	var actual := 1 if bool(context.get(key, false)) else 0
	if actual < 1:
		out.append(UiRobotAudit.make_finding(screen_id, RULE, label,
			"expected >= 1 rendered %s, found %d" % [label, actual]))


static func _check_hud_records(screen_id: String, req: Dictionary, out: Array) -> void:
	var minimum := int(req.get("min", 1))
	var label := str(req.get("label", "painted hud typography records"))
	var actual := 0
	for rec in UiTypography.records():
		if rec is Dictionary and str((rec as Dictionary).get("surface", "")) == "hud":
			actual += 1
	if actual < minimum:
		out.append(UiRobotAudit.make_finding(screen_id, RULE, label,
			"expected >= %d rendered %s, found %d" % [minimum, label, actual]))
