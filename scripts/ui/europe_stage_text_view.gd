class_name EuropeStageTextView
extends RefCounted


const RISE := 12.0


static func paint_column(root: Control, rect: Rect2, item: Dictionary) -> void:
	var round: Dictionary = item["round"]
	var title := root.get_node("Title") as Label
	WikiText.fill_color(title, UiTheme.color(&"gold"))
	WikiText.fill(title, str(round.get("title", "")),
		Vector2(rect.position.x, rect.position.y + RISE), maxf(rect.size.x, 0.0))
	var date := root.get_node("Date") as Label
	var label := FixtureCalendar.day_label(str(round.get("date", "")))
	date.visible = label != ""
	if label == "":
		return
	WikiText.fill_color(date, UiTheme.color(&"dim"))
	WikiText.fill(date, label, Vector2(rect.position.x, rect.position.y + 22.0),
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
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(rect.position.x, rect.position.y + RISE), maxf(rect.size.x, 0.0))
	label.visible = true
