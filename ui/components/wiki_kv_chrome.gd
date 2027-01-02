class_name WikiKvChrome
extends RefCounted


static func paint(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var themed := bool(palette.get("themed", false))
	var card := themed and bool(row.get("card", false))
	if card:
		var bar: Color = palette.get("bar", UiTokens.C_GOLD)
		var border := Color(bar, UiTokens.WIKI_BORDER_TINT)
		WikiText.block(parent, "CardBg", palette.get("surface", UiTokens.C_PANEL),
			Vector2.ZERO, parent.size)
		WikiText.block(parent, "CardLeft", border, Vector2.ZERO, Vector2(1.0, parent.size.y))
		WikiText.block(parent, "CardRight", border,
			Vector2(parent.size.x - 1.0, 0.0), Vector2(1.0, parent.size.y))
		if bool(row.get("card_first", false)):
			WikiText.block(parent, "CardTop", bar, Vector2.ZERO, Vector2(parent.size.x, 2.0))
		if bool(row.get("card_last", false)):
			WikiText.block(parent, "CardBottom", border,
				Vector2(0.0, parent.size.y - 1.0), Vector2(parent.size.x, 1.0))
	if bool(row.get("wrap", false)):
		_wrap(parent, row)
		return
	var items: Array = row["items"]
	var cols := maxi(int(row["cols"]), 1)
	var gutter := float(row.get("gutter", ResponsiveGrid.GUTTER))
	var cw: float = ResponsiveGrid.cell_width(parent.size.x, cols, gutter)
	var big_ink: Color = palette.get("ink", UiTheme.color(&"text")) if card \
		else UiTheme.color(&"text")
	var pad_x: float = WikiText.grow_pad(&"caption")
	for i in range(items.size()):
		var item: Array = items[i]
		var cell_left: float = ResponsiveGrid.cell_x(i, cols, cw, gutter, 0.0)
		var shift: float = maxf(4.0 if i % cols == 0 else 0.0, pad_x)
		var x: float = cell_left + shift
		var big: bool = item.size() > 2 and bool(item[2])
		var spec: Dictionary = WikiStatCues.kv_spec(row, i, cw)
		var value_role: StringName = &"subhead" if big else &"body"
		var room: float = maxf(cw - 4.0 - shift, 1.0)
		var value_text := str(item[1])
		if not spec.is_empty() and not bool(spec["narrow"]):
			room = maxf(cw - 4.0 - shift - float(spec["width"]) - 8.0, 1.0)
			value_text = WikiChrome.fit(UiTheme.bold(), value_text, value_role, room)
		var val_base: float = WikiBodyLayout.kv_value_base(value_role)
		WikiRowPaint.text(parent, "Key%d" % i, &"caption", true, UiTheme.color(&"dim"),
			str(item[0]), Vector2(x, WikiBodyLayout.kv_label_base()),
			maxf(cw - 4.0 - shift, 1.0))
		WikiRowPaint.text(parent, "Val%d" % i, value_role, true,
			big_ink if big else UiTheme.color(&"text"), value_text,
			Vector2(x, val_base), room)
		if not spec.is_empty():
			if bool(spec["narrow"]):
				var cue_base: float = val_base \
					+ ChromeRhythm.descent(UiTheme.bold(), value_role) + 2.0 \
					+ ChromeRhythm.ascent(UiTheme.bold(), &"caption")
				WikiRowPaint.text(parent, "Cue%d" % i, &"caption", true, spec["ink"],
					str(spec["text"]), Vector2(x, cue_base), maxf(cw - 4.0 - shift, 1.0))
			else:
				WikiRowPaint.text_right(parent, "Cue%d" % i, &"caption", true, spec["ink"],
					str(spec["text"]), cell_left + cw - 4.0, val_base)


static func _wrap(parent: Control, row: Dictionary) -> void:
	var items: Array = row["items"]
	var cols := maxi(int(row.get("cols", ResponsiveGrid.MAX_COLS)), 1)
	var gutter := float(row.get("gutter", ResponsiveGrid.GUTTER))
	var stack := bool(row.get("stack", false))
	var cw: float = ResponsiveGrid.cell_width(parent.size.x, cols, gutter)
	var pad_x: float = WikiText.grow_pad(&"caption")
	for i in range(items.size()):
		var item: Array = items[i]
		var label := str(item[0])
		var value := str(item[1])
		var big: bool = item.size() > 2 and bool(item[2])
		var desc := str(item[3]) if item.size() > 3 else ""
		var cell_left: float = ResponsiveGrid.cell_x(i, cols, cw, gutter, 0.0)
		var shift: float = maxf(4.0 if i % cols == 0 else 0.0, pad_x)
		var x: float = cell_left + shift
		var room: float = maxf(cw - 4.0 - shift, 1.0)
		var spec: Dictionary = WikiStatCues.kv_spec(row, i, cw)
		var value_room := room
		if not spec.is_empty() and not bool(spec["narrow"]):
			value_room = maxf(cw - 4.0 - shift - float(spec["width"]) - 8.0, 1.0)
		if stack:
			var title := "%s · %s" % [label, value]
			var title_lines := WikiWrap.lines(UiTheme.bold(), title, &"caption", value_room)
			var title_h := float(title_lines) * WikiBodyLayout.kv_label_h()
			var title_node := WikiText.wrapped(parent, "Key%d" % i, &"caption", true,
				UiTheme.color(&"text"), title, Vector2(x, 0.0), Vector2(value_room, title_h))
			var desc_top := title_h
			if not spec.is_empty():
				if bool(spec["narrow"]):
					WikiRowPaint.text(parent, "Cue%d" % i, &"caption", true, spec["ink"],
						str(spec["text"]),
						Vector2(x, desc_top + ChromeRhythm.ascent(UiTheme.bold(), &"caption")),
						room)
					desc_top += WikiBodyLayout.kv_desc_line()
				else:
					WikiRowPaint.text_right(parent, "Cue%d" % i, &"caption", true, spec["ink"],
						str(spec["text"]), cell_left + cw - 4.0,
						title_node.position.y + WikiText.ascent(title_node, &"caption"))
			if desc != "":
				var desc_lines := WikiWrap.lines(UiTheme.medium(), desc, &"caption", room)
				WikiText.wrapped(parent, "Desc%d" % i, &"caption", false,
					UiTheme.color(&"dim"), desc, Vector2(x, desc_top),
					Vector2(room, float(desc_lines) * WikiBodyLayout.kv_desc_line()))
			continue
		WikiRowPaint.text(parent, "Key%d" % i, &"caption", true, UiTheme.color(&"dim"), label,
			Vector2(x, WikiBodyLayout.kv_label_base()), room)
		var value_role: StringName = &"subhead" if big else &"body"
		var value_lines := WikiWrap.lines(UiTheme.bold(), value, value_role, value_room)
		var value_h := float(value_lines) * WikiBodyLayout.kv_value_line()
		var val_node := WikiText.wrapped(parent, "Val%d" % i, value_role, true,
			UiTheme.color(&"text"), value, Vector2(x, WikiBodyLayout.kv_label_h()),
			Vector2(value_room, value_h))
		var desc_top := WikiBodyLayout.kv_label_h() + value_h
		if not spec.is_empty():
			if bool(spec["narrow"]):
				WikiRowPaint.text(parent, "Cue%d" % i, &"caption", true, spec["ink"],
					str(spec["text"]),
					Vector2(x, desc_top + ChromeRhythm.ascent(UiTheme.bold(), &"caption")), room)
				desc_top += WikiBodyLayout.kv_desc_line()
			else:
				WikiRowPaint.text_right(parent, "Cue%d" % i, &"caption", true, spec["ink"],
					str(spec["text"]), cell_left + cw - 4.0,
					val_node.position.y + WikiText.ascent(val_node, value_role))
		if desc != "":
			var desc_lines := WikiWrap.lines(UiTheme.medium(), desc, &"caption", room)
			WikiText.wrapped(parent, "Desc%d" % i, &"caption", false,
				UiTheme.color(&"dim"), desc, Vector2(x, desc_top),
				Vector2(room, float(desc_lines) * WikiBodyLayout.kv_desc_line()))
