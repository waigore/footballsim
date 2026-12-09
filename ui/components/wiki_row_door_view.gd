class_name WikiRowDoorView
extends RefCounted


static func paint_chip(canvas: WikiRowCanvas, data: Dictionary, hovered: bool) -> void:
	var accent := Color(str(data["accent"])) if str(data["accent"]) != "" \
		else Color(0.35, 0.45, 0.5)
	canvas.block("Bg", WikiRowCanvas.chip_bg(hovered), Vector2.ZERO, canvas.size)
	canvas.block("Stripe", accent, Vector2.ZERO, Vector2(4.0, canvas.size.y))
	var chip_id := str((data.get("target", {}) as Dictionary).get("id", ""))
	var ink: Color = UiTheme.color(&"gold") if canvas.followed.has(chip_id) \
		else UiTheme.color(&"text")
	var tex: Texture2D = data.get("flag", null) as Texture2D
	var lead: float = EntityLabel.flag_at(canvas.root, 0,
		Vector2(10.0, (canvas.size.y - 12.0) * 0.5), 12.0, tex)
	EntityLabel.settle_flags(canvas.root, 1 if tex != null else 0)
	var shown := WikiChrome.fit(UiTheme.bold(), str(data["text"]), 13,
		canvas.size.x - 22.0 - lead)
	canvas.text("Label", 13, true, ink, shown, Vector2(14.0 + lead, 19.0),
		canvas.size.x - 22.0 - lead)


static func paint_door(canvas: WikiRowCanvas, data: Dictionary, hovered: bool) -> void:
	var accent := Color(str(data.get("accent", ""))) if str(data.get("accent", "")) != "" \
		else WikiChrome.GOLD
	var on := bool(data.get("on", false))
	if on:
		canvas.panel("Fill", Color(accent, 0.16), Vector2.ZERO, canvas.size, 0,
			Color(accent, 0.55), 1)
	else:
		canvas.panel("Fill", WikiRowCanvas.chip_bg(hovered), Vector2.ZERO,
			canvas.size, 0, Color(1, 1, 1, 0.07), 1)
	var ink: Color = accent if on or hovered else Color(0.62, 0.71, 0.76)
	var font: Font = UiTheme.bold()
	var text := str(data.get("text", ""))
	var w: float = WikiText.width(font, text, 11)
	canvas.text("Label", 11, true, ink, text,
		Vector2((canvas.size.x - w) * 0.5, canvas.size.y * 0.66), canvas.size.x)
