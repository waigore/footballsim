class_name WikiRowValues
extends RefCounted


static func delta_text(delta: int) -> String:
	if delta > 0:
		return "+%d" % delta
	return str(delta)


static func delta_colour(delta: int) -> Color:
	if delta > 0:
		return UiTheme.color(&"live")
	if delta < 0:
		return UiTheme.color(&"danger")
	return UiTheme.color(&"dim")


static func items(meta: Dictionary, value_px: int) -> Array:
	var viewed := FCRatings.half_up(float(meta.get("value", 0.0)))
	var out: Array = [
		{"kind": "Val", "text": str(viewed), "px": value_px, "bold": true,
			"ink": WikiRowPaint.band_colour(viewed)},
	]
	if meta.has("compared"):
		var compared := FCRatings.half_up(float(meta["compared"]))
		var delta: int = viewed - compared
		out.append({"kind": "Cmp", "text": "vs %d" % compared, "px": 11, "bold": false,
			"ink": UiTheme.color(&"soft")})
		out.append({"kind": "Delta", "text": delta_text(delta), "px": 11, "bold": true,
			"ink": delta_colour(delta)})
	var cue := str(meta.get("cue", ""))
	if cue != "":
		out.append({"kind": "Cue", "text": "· " + cue, "px": 10, "bold": true,
			"ink": UiTheme.color(&"dim")})
	return out


static func measure(items: Array) -> void:
	for raw in items:
		var item: Dictionary = raw
		var font: Font = UiTheme.bold() if bool(item["bold"]) else UiTheme.medium()
		item["w"] = WikiText.width(font, str(item["text"]), int(item["px"]))


static func block_width(items: Array) -> float:
	var total := 0.0
	for raw in items:
		total += float((raw as Dictionary).get("w", 0.0))
	if items.size() > 1:
		total += 8.0 * float(items.size() - 1)
	return total


static func paint(parent: Control, items: Array, prefix: String, suffix: String,
		right_x: float, baseline: float) -> float:
	var total := block_width(items)
	var x := right_x - total
	for raw in items:
		var item: Dictionary = raw
		var w := float(item.get("w", 0.0))
		WikiRowPaint.text(parent, prefix + str(item["kind"]) + suffix, int(item["px"]),
			bool(item["bold"]), item["ink"] as Color, str(item["text"]),
			Vector2(x, baseline), w + 4.0)
		x += w + 8.0
	return total
