class_name UiRobotAuditScroll
extends RefCounted

const SCROLL_STEP_RATIO := 0.75
const STOP_EPS := 0.5


static func sweep(screen_id: String, root_control: Control, audit_fn: Callable,
		capture_fn: Callable = Callable()) -> Array:
	var out: Array = []
	if root_control == null:
		return out
	for raw in UiRobotAuditGeom.visible_controls(root_control):
		if not is_instance_valid(raw):
			continue
		if not (raw is Control):
			continue
		var surface := raw as Control
		if surface.size.y <= 0.5:
			continue
		var max_range := _scroll_range(surface)
		if max_range < 0.0:
			continue
		var step := maxf(1.0, floor(SCROLL_STEP_RATIO * surface.size.y))
		var stops: Array = [0.0]
		var at := step
		while at < max_range - STOP_EPS:
			stops.append(at)
			at += step
		if max_range > STOP_EPS:
			stops.append(max_range)
		for stop in stops:
			if not is_instance_valid(surface):
				break
			_set_scroll(surface, float(stop))
			await _settle()
			if not audit_fn.is_valid():
				continue
			var findings: Array = audit_fn.call()
			if capture_fn.is_valid():
				capture_fn.call(findings)
			for f in findings:
				if not (f is Dictionary):
					continue
				var row: Dictionary = (f as Dictionary).duplicate()
				row["detail"] = "%s offset=%.0f" % [str(row.get("detail", "")), float(stop)]
				out.append(row)
		if is_instance_valid(surface):
			_set_scroll(surface, 0.0)
			await _settle()
	return out


static func _scroll_range(surface: Control) -> float:
	if surface is ScrollContainer:
		var bar := (surface as ScrollContainer).get_v_scroll_bar()
		if bar == null:
			return -1.0
		return maxf(0.0, bar.max_value - bar.page)
	if not surface.has_method("max_scroll"):
		return -1.0
	if not _has_property(surface, "scroll"):
		return -1.0
	return maxf(0.0, float(surface.call("max_scroll")))


static func _set_scroll(surface: Control, value: float) -> void:
	if surface is ScrollContainer:
		(surface as ScrollContainer).scroll_vertical = int(round(value))
		return
	if surface.has_method("scroll_to"):
		surface.call("scroll_to", value)
		return
	if surface.has_method("scroll_by"):
		var current := float(surface.get("scroll"))
		surface.call("scroll_by", value - current)
		return
	surface.set("scroll", value)
	if surface.has_method("refresh"):
		surface.call("refresh")


static func _has_property(node: Node, prop: String) -> bool:
	for entry in node.get_property_list():
		if str(entry.get("name", "")) == prop:
			return true
	return false


static func _settle() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	await tree.process_frame
	await tree.process_frame
