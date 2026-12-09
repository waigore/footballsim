class_name WikiRowHeadingView
extends RefCounted


static func paint_section(canvas: WikiRowCanvas, data: Dictionary) -> void:
	var h: float = WikiBody.SECTION_COMPACT_H if canvas.size.y <= WikiBody.SECTION_COMPACT_H \
		else WikiBody.SECTION_H
	canvas.block("Accent", UiTheme.color(&"gold"),
		Vector2(0.0, h * 0.4), Vector2(3.0, 12.0))
	canvas.text("Label", 11, true, UiTheme.color(&"dim"), str(data["text"]),
		Vector2(12.0, h * 0.74), canvas.size.x - 12.0)
	canvas.block("Rule", Color(1, 1, 1, 0.07), Vector2(0.0, h - 2.0),
		Vector2(canvas.size.x, 1.0))


static func paint_note(canvas: WikiRowCanvas, data: Dictionary) -> void:
	var body := str(data["text"])
	if body.length() > 130:
		body = body.substr(0, 129) + "…"
	canvas.text("Label", 10, false, UiTheme.color(&"dim"), body, Vector2(0.0, 16.0),
		canvas.size.x)
