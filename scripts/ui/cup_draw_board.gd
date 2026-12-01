class_name CupDrawBoard
extends Control

const POT_SIZE := 9
const PAIR_SIZE := 12
const NOTE_SIZE := 11
const SETTLED_SIZE := 10
const POT_GAP := 8.0
const POT_INSET := 20.0

var _pots: Array = []
var _notes: Array = []
var _pairs: Array = []
var _settled: Label = null


func _init() -> void:
	name = "CupDrawBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_settled = WikiText.label(self, "Settled", ChromeDensity.read_size(SETTLED_SIZE), true,
		UiTheme.color(&"gold"))
	_settled.visible = false


func settle(items: Array, done: bool, vp: Vector2) -> void:
	var used := {"pot": 0, "note": 0, "pair": 0}
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"pots":
				used["pot"] = _pots_at(rect, item["pots"] as Array)
			"note":
				var note := _note(used["note"])
				used["note"] += 1
				note.text = str(item.get("label", ""))
				note.position = Vector2(rect.position.x,
					rect.position.y + 14.0 - _ascent(note, NOTE_SIZE))
				note.size = Vector2(maxf(rect.size.x, 0.0), float(NOTE_SIZE) * 1.4)
				note.visible = true
			"pair":
				var pair := _pair(used["pair"])
				used["pair"] += 1
				_show_pair(pair, rect, item["pair"] as Dictionary)
	WikiNodePool.hide_tail(_notes, used["note"])
	WikiNodePool.hide_tail(_pairs, used["pair"])
	_settled.visible = done
	if done:
		WikiText.place(_settled, Vector2(24.0, vp.y - 22.0))


func _pots_at(rect: Rect2, pots: Array) -> int:
	var used := 0
	if pots.is_empty():
		var pot := _pot(0)
		pot.pill(rect, "POTS", POT_SIZE, false, false)
		return 1
	var x := rect.position.x
	for entry in pots:
		var label := str(entry)
		var w: float = UiChrome.text_width(UiTheme.bold(), label, POT_SIZE) + POT_INSET
		var pot := _pot(used)
		used += 1
		pot.panel_pair(Rect2(x, rect.position.y, w, rect.size.y), label, "", &"gold", &"gold",
			&"panel_light", &"border", 4, POT_SIZE, POT_SIZE)
		x += w + POT_GAP
	return used


func _show_pair(pair: SheetRow, rect: Rect2, row: Dictionary) -> void:
	pair.panel_pair(rect, str(row.get("home_name", "")),
		"v  %s" % str(row.get("away_name", "")), &"text", &"soft", &"panel", &"border", 5,
		PAIR_SIZE, PAIR_SIZE)


func _note(index: int) -> Label:
	while _notes.size() <= index:
		var note := WikiText.new_label(ChromeDensity.read_size(NOTE_SIZE), false,
			UiTheme.color(&"soft"))
		note.name = "Note%d" % _notes.size()
		add_child(note)
		_notes.append(note)
	return _notes[index] as Label


func _pot(index: int) -> SheetRow:
	return WikiNodePool.borrow(_pots, self, "Pot", index, _make) as SheetRow


func _pair(index: int) -> SheetRow:
	return WikiNodePool.borrow(_pairs, self, "Pair", index, _make) as SheetRow


static func _make() -> Control:
	return SheetRow.new()


func _ascent(label: Label, px: int) -> float:
	var font: Font = label.get_theme_font("font")
	return font.get_ascent(ChromeDensity.read_size(px)) if font != null else float(px)
