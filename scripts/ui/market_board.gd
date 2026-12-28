class_name MarketBoard
extends Control


var note_size := 10

var _rows: Array = []
var _labels: Array = []
var _doors: Array = []
var _fields: Array = []
var _cards: Array = []
var _outcomes: Array = []
var _packages: Array = []


func _init() -> void:
	name = "MarketBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func settle(items: Array, vp: Vector2) -> void:
	size = Vector2(maxf(vp.x, 1.0), maxf(vp.y, 1.0))
	var used := {"row": 0, "label": 0, "door": 0, "field": 0, "card": 0, "outcome": 0,
		"package": 0}
	for item in items:
		var rect: Rect2 = item["rect"]
		var kind := str(item.get("kind", ""))
		match kind:
			"caption", "note", "title":
				MarketBoardChrome.text_at(_label(used["label"]), rect, kind, item, note_size)
				used["label"] += 1
			"button":
				MarketBoardChrome.door_at(_door(used["door"]), rect, item)
				used["door"] += 1
			"field":
				MarketBoardChrome.field_at(_field(used["field"]), rect, item)
				used["field"] += 1
			"seller", "bubble":
				MarketBoardChrome.card_at(_card(used["card"]), rect, item)
				used["card"] += 1
			"outcome":
				MarketBoardOutcome.outcome_at(_outcome(used["outcome"]), rect, item)
				used["outcome"] += 1
			"package":
				MarketBoardOutcome.package_at(_package(used["package"]), rect, item)
				used["package"] += 1
			"window", "market_row", "war", "war_closed", "free_agent", "loan", "mover", \
					"bid", "term", "verdict", "check", "step":
				MarketBoardRows.paint(_row(used["row"]), rect, kind, item)
				used["row"] += 1
	BoardPool.hide_tail(_labels, used["label"])
	BoardPool.hide_tail(_rows, used["row"])
	BoardPool.hide_tail(_doors, used["door"])
	_hide_dicts(_fields, used["field"], "panel")
	_hide_dicts(_cards, used["card"], "panel")
	BoardPool.hide_tail(_outcomes, used["outcome"])
	BoardPool.hide_tail(_packages, used["package"])


func _hide_dicts(pool: Array, used: int, key: String) -> void:
	for i in range(used, pool.size()):
		var node: Control = (pool[i] as Dictionary).get(key) as Control
		if node != null:
			node.visible = false


func _card(index: int) -> Dictionary:
	while _cards.size() <= index:
		_cards.append(MarketBoardChrome.make_card(self, _cards.size()))
	return _cards[index] as Dictionary


func _label(index: int) -> Label:
	while _labels.size() <= index:
		var label := WikiText.label(self, "Text%d" % _labels.size(), note_size, false,
			UiTheme.color(&"soft"))
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_labels.append(label)
	return _labels[index] as Label


func _row(index: int) -> SheetRow:
	while _rows.size() <= index:
		var row := SheetRow.new()
		row.name = "Row%d" % _rows.size()
		add_child(row)
		_rows.append(row)
	return _rows[index] as SheetRow


func _field(index: int) -> Dictionary:
	while _fields.size() <= index:
		_fields.append(MarketBoardChrome.make_field(self, _fields.size()))
	return _fields[index] as Dictionary


func _door(index: int) -> Panel:
	while _doors.size() <= index:
		var door := Panel.new()
		door.name = "Door%d" % _doors.size()
		door.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(door, "Text", 12, true, UiTheme.color(&"text"))
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		add_child(door)
		_doors.append(door)
	return _doors[index] as Panel


func _outcome(index: int) -> Panel:
	while _outcomes.size() <= index:
		_outcomes.append(MarketBoardOutcome.make_outcome(self, _outcomes.size()))
	return _outcomes[index] as Panel


func _package(index: int) -> Panel:
	while _packages.size() <= index:
		_packages.append(MarketBoardOutcome.make_package(self, _packages.size()))
	return _packages[index] as Panel
