class_name WikiTableLayout
extends RefCounted


static func fixed_widths(block: Dictionary, width: float) -> Dictionary:
	var mins: Array = block.get("min_widths", [])
	var widths: Array = []
	var total := 0.0
	for raw in mins:
		var w := float(raw)
		widths.append(w)
		total += w
	var overflow := total > width + 0.01
	if not overflow and widths.size() > 1:
		widths[1] = float(widths[1]) + (width - total)
	return {"widths": widths, "content": total, "overflow": overflow}


static func cell_width(row: Dictionary, index: int, rect: Rect2) -> float:
	var widths: Array = row["widths"]
	if bool(row.get("abs", false)):
		return float(widths[index])
	return (rect.size.x - 6.0) * float(widths[index])


static func cell_start(row: Dictionary, index: int, rect: Rect2) -> float:
	var widths: Array = row["widths"]
	if bool(row.get("abs", false)):
		var x := rect.position.x
		for i in range(mini(index, widths.size())):
			x += float(widths[i])
		if index >= int(row.get("pinned", 0)):
			x -= float(row.get("scroll_x", 0.0))
		return x
	var inner: float = rect.size.x - 6.0
	var x2: float = rect.position.x + 6.0
	for i in range(mini(index, widths.size())):
		x2 += inner * float(widths[i])
	return x2
