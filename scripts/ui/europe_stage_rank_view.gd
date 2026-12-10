class_name EuropeStageRankView
extends RefCounted


const WIDTHS := [34.0, 140.0, 70.0, 70.0, 60.0, 60.0]


static func paint(root: Control, rect: Rect2, item: Dictionary) -> void:
	root.position = rect.position
	root.size = rect.size
	var row: Dictionary = item["row"]
	var line := rect.position.y + rect.size.y * 0.5 + 3.0
	var fields := _fields(row, str(row.get("special", "")))
	var x := rect.position.x
	for i in range(fields.size()):
		var cell := _cell(root, i)
		WikiText.fill(cell, str(fields[i]), Vector2(x, line), maxf(float(WIDTHS[i]) - 4.0, 10.0))
		WikiText.fill_color(cell, UiTheme.color(&"gold") if i == 0 else UiTheme.color(&"text"))
		cell.visible = true
		x += float(WIDTHS[i])
	root.visible = true


static func _fields(row: Dictionary, special: String) -> Array:
	var association := str(row.get("association", ""))
	if special != "":
		association = "%s · %s" % [association, special]
	return ["%02d" % int(row.get("rank", 0)), association,
		"%.2f" % float(row.get("five_year", 0.0)),
		"%.2f" % float(row.get("this_season", 0.0)),
		str(int(row.get("places_now", 0))), str(int(row.get("places_next", 0)))]


static func _cell(root: Control, index: int) -> Label:
	var cell_name := "Cell%d" % index
	var found := root.get_node_or_null(cell_name) as Label
	if found != null:
		return found
	var label := EuropeChromeParts.rank_cell()
	label.name = cell_name
	root.add_child(label)
	return label
