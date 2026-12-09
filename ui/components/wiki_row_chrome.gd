class_name WikiRowChrome
extends RefCounted


static func paint(parent: Control, kind: String, row: Dictionary, hovered: bool,
		followed: Dictionary) -> void:
	match kind:
		"section":
			_section(parent, row)
		"note":
			_note(parent, row)
		"kv":
			_kv(parent, row)
		"bar":
			_bar(parent, row)
		"chip":
			_chip(parent, row, hovered, followed)
		"door":
			_door(parent, row, hovered)


static func _section(parent: Control, row: Dictionary) -> void:
	var h: float = WikiBody.SECTION_COMPACT_H if parent.size.y <= WikiBody.SECTION_COMPACT_H \
		else WikiBody.SECTION_H
	WikiText.block(parent, "Accent", UiTheme.color(&"gold"),
		Vector2(0.0, h * 0.4), Vector2(3.0, 12.0))
	WikiText.filled_label(parent, "Label", 11, true, UiTheme.color(&"dim"),
		str(row["text"]), Vector2(12.0, h * 0.74), parent.size.x - 12.0)
	WikiText.block(parent, "Rule", Color(1, 1, 1, 0.07),
		Vector2(0.0, h - 2.0), Vector2(parent.size.x, 1.0))


static func _note(parent: Control, row: Dictionary) -> void:
	var text := str(row["text"])
	if text.length() > 130:
		text = text.substr(0, 129) + "…"
	WikiText.filled_label(parent, "Label", 10, false, UiTheme.color(&"dim"), text,
		Vector2(0.0, 16.0), parent.size.x)


static func _kv(parent: Control, row: Dictionary) -> void:
	var items: Array = row["items"]
	var cols := int(row["cols"])
	var cw: float = parent.size.x / float(maxi(cols, 1))
	for i in range(items.size()):
		var item: Array = items[i]
		var x: float = cw * float(i)
		var big: bool = item.size() > 2 and bool(item[2])
		WikiText.filled_label(parent, "Key%d" % i, 10, true, UiTheme.color(&"dim"),
			str(item[0]), Vector2(x, 12.0), cw - 4.0)
		WikiText.filled_label(parent, "Val%d" % i, 17 if big else 13, true,
			UiTheme.color(&"text"), str(item[1]), Vector2(x, 28.0), cw - 4.0)


static func _bar(parent: Control, row: Dictionary) -> void:
	var label := str(row["label"])
	var value := clampf(float(row["value"]), 0.0, 1.0)
	WikiText.filled_label(parent, "Label", 10, true, UiTheme.color(&"dim"), label,
		Vector2(0.0, 16.0), minf(150.0, parent.size.x))
	var bar_x: float = minf(150.0, parent.size.x * 0.30)
	var bar_w: float = maxf(parent.size.x - bar_x - 46.0, 1.0)
	WikiText.block(parent, "Track", Color(1, 1, 1, 0.07),
		Vector2(bar_x, 8.0), Vector2(bar_w, 6.0))
	WikiText.block(parent, "Fill", WikiRowInk.fill(),
		Vector2(bar_x, 8.0), Vector2(bar_w * value, 6.0))
	WikiText.right_label(parent, "Value", 12, true, UiTheme.color(&"text"),
		str(int(round(value * 100.0))), bar_x + bar_w + 8.0, 16.0)


static func _chip(parent: Control, row: Dictionary, hovered: bool,
		followed: Dictionary) -> void:
	var accent := WikiRowInk.accent(row, WikiRowInk.chip_accent())
	WikiText.block(parent, "Bg", WikiRowInk.chip(hovered), Vector2.ZERO, parent.size)
	WikiText.block(parent, "Stripe", accent, Vector2.ZERO, Vector2(4.0, parent.size.y))
	var chip_id := str((row.get("target", {}) as Dictionary).get("id", ""))
	var ink: Color = UiTheme.color(&"gold") if followed.has(chip_id) \
		else UiTheme.color(&"text")
	var tex: Texture2D = row.get("flag", null) as Texture2D
	var lead: float = EntityLabel.flag_at(parent, 0,
		Vector2(10.0, (parent.size.y - 12.0) * 0.5), 12.0, tex)
	EntityLabel.settle_flags(parent, 1 if tex != null else 0)
	var shown := WikiChrome.fit(UiTheme.bold(), str(row["text"]), 13,
		parent.size.x - 22.0 - lead)
	WikiText.filled_label(parent, "Label", 13, true, ink, shown,
		Vector2(14.0 + lead, 19.0), parent.size.x - 22.0 - lead)


static func _door(parent: Control, row: Dictionary, hovered: bool) -> void:
	var accent := WikiRowInk.accent(row, WikiChrome.GOLD)
	var on := bool(row.get("on", false))
	if on:
		WikiText.panel(parent, "Fill", Color(accent, 0.16), Vector2.ZERO, parent.size, 0,
			Color(accent, 0.55), 1)
	else:
		WikiText.panel(parent, "Fill", WikiRowInk.chip(hovered), Vector2.ZERO,
			parent.size, 0, Color(1, 1, 1, 0.07), 1)
	var ink: Color = accent if on or hovered else Color(0.62, 0.71, 0.76)
	var font: Font = UiTheme.bold()
	var text := str(row.get("text", ""))
	var w: float = WikiText.width(font, text, 11)
	WikiText.filled_label(parent, "Label", 11, true, ink, text,
		Vector2((parent.size.x - w) * 0.5, parent.size.y * 0.66), parent.size.x)
