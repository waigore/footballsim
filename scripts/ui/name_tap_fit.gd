class_name NameTapFit
extends RefCounted


const TAP_W := 28.0


static func fit(doors: Array, hosts: Array) -> Array:
	var out: Array = []
	for door in doors:
		var item: Dictionary = (door as Dictionary).duplicate()
		var rect: Rect2 = item.get("rect", Rect2())
		var host := host_of(rect, hosts)
		if not host.is_empty() and str(host.get("id", "")) == str(item.get("id", "")):
			continue
		var bounds: Rect2 = host.get("rect", Rect2()) if not host.is_empty() else Rect2()
		item["rect"] = clear(grow(rect, bounds), rect, hosts, bounds)
		out.append(item)
	return out


static func grow(rect: Rect2, bounds: Rect2 = Rect2()) -> Rect2:
	var size := Vector2(maxf(rect.size.x, TAP_W), maxf(rect.size.y, UiTokens.TAP_H))
	var pos := rect.get_center() - size * 0.5
	if bounds.size == Vector2.ZERO:
		return Rect2(pos, size)
	size = size.min(bounds.size)
	pos.x = clampf(pos.x, bounds.position.x, bounds.end.x - size.x)
	pos.y = clampf(pos.y, bounds.position.y, bounds.end.y - size.y)
	return Rect2(pos, size)


static func clear(grown: Rect2, rect: Rect2, hosts: Array, bounds: Rect2 = Rect2()) -> Rect2:
	var out := grown
	for entry in hosts:
		var other := _door_rect(entry)
		if other.size == Vector2.ZERO or other == bounds or other.encloses(out) \
				or not other.intersects(out):
			continue
		if other.get_center().x >= rect.get_center().x:
			out.position.x = maxf(minf(out.position.x, other.position.x - out.size.x),
				rect.end.x - out.size.x)
		else:
			out.position.x = minf(maxf(out.position.x, other.end.x), rect.position.x)
		if not other.intersects(out):
			continue
		if other.get_center().y >= rect.get_center().y:
			out.position.y = maxf(minf(out.position.y, other.position.y - out.size.y),
				rect.end.y - out.size.y)
		else:
			out.position.y = minf(maxf(out.position.y, other.end.y), rect.position.y)
		if bounds.size != Vector2.ZERO:
			out.position.y = clampf(out.position.y, bounds.position.y,
				bounds.end.y - out.size.y)
	return out


static func _door_rect(entry: Variant) -> Rect2:
	if not (entry is Dictionary):
		return Rect2()
	var door: Dictionary = entry
	if str(door.get("id", "")) == "" or bool(door.get("pinned", false)) \
			or not (door.get("rect") is Rect2):
		return Rect2()
	return door["rect"]


static func host_of(rect: Rect2, hosts: Array) -> Dictionary:
	var best: Dictionary = {}
	var best_area := INF
	for entry in hosts:
		var box := _door_rect(entry)
		if box.size == Vector2.ZERO or box == rect or not box.encloses(rect) \
				or box.get_area() >= best_area:
			continue
		best = entry
		best_area = box.get_area()
	return best
