class_name WikiRowScroll
extends RefCounted


static func paint(parent: Control, row: Dictionary) -> void:
	var content := float(row.get("content_w", 0.0))
	var view := float(row.get("view_w", 0.0))
	if content <= view + 0.01:
		return
	var track_w: float = parent.size.x
	var y := 3.0
	var h := 4.0
	WikiText.block(parent, "Track", Color(1, 1, 1, 0.07), Vector2(0.0, y), Vector2(track_w, h))
	var frac := clampf(view / content, 0.08, 1.0)
	var thumb_w := track_w * frac
	var span := content - view
	var offset := clampf(float(row.get("scroll_x", 0.0)) / maxf(span, 0.001), 0.0, 1.0)
	WikiText.block(parent, "Thumb", Color(1, 1, 1, 0.36),
		Vector2((track_w - thumb_w) * offset, y), Vector2(thumb_w, h))
