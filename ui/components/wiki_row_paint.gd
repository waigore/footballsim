class_name WikiRowPaint
extends RefCounted


static func accent(row: Dictionary, fallback: Color) -> Color:
	var raw := str(row.get("accent", ""))
	return Color(raw) if raw != "" else fallback


static func muted() -> Color:
	return Color(0.62, 0.72, 0.78)


static func base_bg(palette: Dictionary) -> Color:
	if bool(palette.get("themed", false)):
		return palette.get("wash", UiChrome.C_BG)
	return UiChrome.C_BG


static func fill() -> Color:
	return UiTheme.color(&"uecl")


static func band_colour(value: int) -> Color:
	var band := AttrView.band(value)
	if band == "elite":
		return UiTheme.color(&"gold")
	if band == "strong":
		return UiTheme.color(&"live")
	if band == "solid":
		return UiTheme.color(&"text")
	return UiTheme.color(&"danger")


static func delta_colour(delta: int) -> Color:
	if delta > 0:
		return UiTheme.color(&"live")
	if delta < 0:
		return UiTheme.color(&"danger")
	return UiTheme.color(&"dim")


static func value_items(meta: Dictionary, fallback: String, value_role: Variant = &"body") -> Array:
	if meta.is_empty():
		return [{"kind": "val", "text": fallback, "role": &"meta", "bold": true,
			"colour": UiTheme.color(&"text")}]
	var value_text: String = str(int(meta.get("value", 0))) if meta.has("value") else fallback
	var items: Array = [{"kind": "val", "text": value_text, "role": value_role, "bold": true,
		"colour": band_colour(int(meta.get("value", 0))) if meta.has("value") \
			else UiTheme.color(&"text")}]
	if meta.has("compared"):
		items.append({"kind": "cmp", "text": "vs %d" % int(meta.get("compared", 0)),
			"role": &"meta", "bold": false, "colour": UiTheme.color(&"soft")})
		var delta := int(meta.get("delta", 0))
		items.append({"kind": "delta", "text": AttrView.delta_text(delta), "role": &"label",
			"bold": true, "colour": delta_colour(delta)})
	var cue := str(meta.get("cue", ""))
	if cue != "":
		items.append({"kind": "cue", "text": cue if cue.begins_with("·") else "· " + cue,
			"role": &"caption", "bold": true,
			"colour": UiTheme.color(&"gold") if bool(meta.get("cue_open", false)) \
				else UiTheme.color(&"dim")})
	return items


static func item_role(item: Dictionary) -> StringName:
	return StringName(item.get("role", &"caption"))


static func item_width(item: Dictionary) -> float:
	var role := item_role(item)
	var font: Font = UiTypography.font(role)
	return font.get_string_size(str(item.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiTypography.size(role)).x


static func items_width(items: Array) -> float:
	var total := 0.0
	for i in range(items.size()):
		total += item_width(items[i] as Dictionary)
	return total + 8.0 * float(maxi(items.size() - 1, 0))


static func item_names(items: Array, prefix: String, suffix: String) -> Array:
	var table := {"val": "Val", "cmp": "Cmp", "delta": "Delta", "cue": "Cue"}
	var out: Array = []
	for raw in items:
		var kind := str((raw as Dictionary).get("kind", "val"))
		out.append(prefix + str(table.get(kind, "Item")) + suffix)
	return out


static func draw_items(parent: Node, items: Array, right_x: float, baseline: float,
		prefix: String, suffix: String, room_before: float = 10.0) -> float:
	var total := items_width(items)
	var names := item_names(items, prefix, suffix)
	var x := right_x - total
	for i in range(items.size()):
		var item: Dictionary = items[i]
		var w := item_width(item)
		text(parent, str(names[i]), item_role(item), bool(item.get("bold", true)),
			item.get("colour", UiTheme.color(&"text")), str(item.get("text", "")),
			Vector2(x, baseline), maxf(w, 1.0))
		x += w + 8.0
	return right_x - total - room_before


static func chip_accent() -> Color:
	return UiTheme.color(&"chip_accent")


static func chip(dim: Variant) -> Color:
	var base := UiTheme.color(&"panel_light")
	if dim is bool:
		return Color(base.r, base.g, base.b, 1.0 if dim else 0.95)
	return Color(base.r, base.g, base.b, float(dim))


static func text(parent: Node, node_name: String, px: Variant, bold: bool, ink: Color,
		s: String, baseline: Vector2, room: float) -> void:
	WikiText.fill(WikiText.label(parent, node_name, px, bold, ink), s, baseline, room)


static func text_right(parent: Node, node_name: String, px: Variant, bold: bool, ink: Color,
		s: String, right_x: float, baseline_y: float) -> void:
	WikiText.right(WikiText.label(parent, node_name, px, bold, ink), s, right_x, baseline_y)
