class_name NewsBoardRows
extends RefCounted


static func paint(row: SheetRow, rect: Rect2, kind: String, item: Dictionary) -> void:
	match kind:
		"news_row":
			_news_row(row, rect, item)
		"news_fact":
			_fact(row, rect, item)
		"news_stage":
			_stage(row, rect, item)


static func _news_row(row: SheetRow, rect: Rect2, item: Dictionary) -> void:
	var data: Dictionary = item.get("row", item) as Dictionary
	var style := {"body": true, "left_size": &"body", "left_bold": true,
		"right_size": &"caption", "right_ink": UiTheme.color(&"dim"),
		"pickable": int(data.get("viewed", 1)) == 0, "selected": true}
	row.show_row(rect, str(data.get("headline", "")),
		str(data.get("date_label", "")), style)


static func _fact(row: SheetRow, rect: Rect2, item: Dictionary) -> void:
	var label := str(item.get("label", ""))
	var value := str(item.get("value", ""))
	var style := {}
	if bool(item.get("narrow", false)):
		style = {"body": false, "left_size": &"caption", "left_bold": true,
			"left_ink": UiTheme.color(&"gold"), "sub_left": value,
			"sub_left_ink": UiTheme.color(&"text"), "sub_size": &"meta", "sub_bold": true,
			"sub_wrap": true, "left_inset": ChromeRhythm.INSET_X,
			"right_inset": ChromeRhythm.INSET_X}
		row.show_row(rect, label, "", style)
		return
	style = {"body": false, "left_size": &"caption", "left_bold": true,
		"left_ink": UiTheme.color(&"gold"), "right_size": &"meta", "right_bold": true,
		"right_ink": UiTheme.color(&"text"), "left_inset": ChromeRhythm.INSET_X,
		"right_inset": ChromeRhythm.INSET_X}
	row.show_row(rect, label, value, style)


static func _stage(row: SheetRow, rect: Rect2, item: Dictionary) -> void:
	var current := bool(item.get("current", false))
	var style := {"body": false, "left_size": &"label", "left_bold": false,
		"left_ink": UiTheme.color(&"text"), "pickable": current, "selected": true,
		"left_inset": ChromeRhythm.INSET_X, "right_inset": ChromeRhythm.INSET_X}
	var left := "%s  %s" % [str(item.get("date_label", "")), str(item.get("text", ""))]
	row.show_row(rect, left, "", style)
