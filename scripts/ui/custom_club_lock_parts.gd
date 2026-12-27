class_name CustomClubLockParts
extends RefCounted

const SIZE := 44.0
const GAP := 8.0
const RESERVE := 52.0
const STACKED_ROW := 296.0


static func attach(holder: Control, form: Control, row: Dictionary) -> void:
	var spec: Dictionary = row["lock"]
	var toggle := CustomClubLockToggle.new()
	toggle.name = "Lock"
	toggle.setup(bool(spec.get("locked", false)))
	holder.add_child(toggle)
	form.doors[str(spec.get("id", ""))] = toggle


static func label_x(wide: float, x0: float, has_lock: bool) -> float:
	if not has_lock:
		return x0
	return minf(x0, maxf(wide - STACKED_ROW, 0.0))


static func right_edge(wide: float, has_lock: bool) -> float:
	return wide - (RESERVE if has_lock else 0.0)


static func place(node: Control, y0: float, wide: float) -> void:
	node.position = Vector2(wide - SIZE, y0)
	node.size = Vector2(SIZE, SIZE)
