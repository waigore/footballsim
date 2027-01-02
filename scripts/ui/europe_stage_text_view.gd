class_name EuropeStageTextView
extends RefCounted


const RISE := 12.0


static func paint_column(root: Control, rect: Rect2, item: Dictionary) -> void:
	var round: Dictionary = item["round"]
	var title := root.get_node("Title") as Label
	WikiText.fill_color(title, UiTheme.color(&"gold"))
	var title_role := _role(title, EuropeChromeParts.COL_SIZE)
	var title_h: float = ChromeRhythm.box_h(title.get_theme_font("font"), title_role)
	WikiText.fill(title, str(round.get("title", "")),
		Vector2(rect.position.x, rect.position.y
			+ ChromeRhythm.ascent(title.get_theme_font("font"), title_role) + 1.0),
		maxf(rect.size.x, 0.0))
	var date := root.get_node("Date") as Label
	var label := FixtureCalendar.day_label(str(round.get("date", "")))
	date.visible = label != ""
	if label == "":
		return
	WikiText.fill_color(date, UiTheme.color(&"dim"))
	var date_role := _role(date, EuropeChromeParts.COL_DATE_SIZE)
	WikiText.fill(date, label, Vector2(rect.position.x, rect.position.y + title_h + 2.0
		+ ChromeRhythm.ascent(date.get_theme_font("font"), date_role)),
		maxf(rect.size.x, 0.0))


static func paint_group(label: Label, rect: Rect2, item: Dictionary) -> void:
	_paint(label, rect, item, &"gold")


static func paint_note(label: Label, rect: Rect2, item: Dictionary) -> void:
	_paint(label, rect, item, &"soft")


static func paint_caption(label: Label, rect: Rect2, item: Dictionary) -> void:
	_paint(label, rect, item, &"gold")


static func paint_legend(label: Label, rect: Rect2, item: Dictionary) -> void:
	_paint(label, rect, item, &"dim")


static func _paint(label: Label, rect: Rect2, item: Dictionary, ink: StringName) -> void:
	WikiText.fill_color(label, UiTheme.color(ink))
	var role := _role(label, EuropeChromeParts.NOTE_SIZE)
	var font: Font = label.get_theme_font("font")
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(rect.position.x, rect.position.y + ChromeRhythm.ascent(font, role) + 2.0),
		maxf(rect.size.x, 0.0))
	label.visible = true


static func _role(label: Label, fallback: StringName) -> StringName:
	if label != null and label.has_meta(&"typography_role"):
		return StringName(label.get_meta(&"typography_role"))
	return fallback
