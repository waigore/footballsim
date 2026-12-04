class_name EuropeChromeParts
extends RefCounted


const CHIP_SIZE := 10
const TAB_ON_SIZE := 10
const TAB_OFF_SIZE := 9
const COL_SIZE := 10
const COL_DATE_SIZE := 8
const GROUP_SIZE := 10
const NOTE_SIZE := 12
const TIE_NAME_SIZE := 11
const TIE_TAIL_SIZE := 8
const ENTRANT_NAME_SIZE := 11
const ENTRANT_TAIL_SIZE := 9
const TABLE_ROW_SIZE := 9
const TABLE_NAME_SIZE := 11
const RISE := 5.0


static func pill(size: int) -> Panel:
	var panel := _panel()
	_label(panel, "Text", size, true, &"soft")
	return panel


static func chip() -> Panel:
	return pill(CHIP_SIZE)


static func tab() -> Panel:
	return pill(TAB_ON_SIZE)


static func note(size: int = NOTE_SIZE) -> Label:
	return WikiText.new_label(ChromeDensity.read_size(size), false, UiTheme.color(&"soft"))


static func col() -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label(root, "Title", COL_SIZE, true, &"gold")
	_label(root, "Date", COL_DATE_SIZE, false, &"dim")
	return root


static func group() -> Label:
	return WikiText.new_label(ChromeDensity.read_size(GROUP_SIZE), true,
		UiTheme.color(&"gold"))


static func rank() -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return root


static func rank_cell() -> Label:
	return WikiText.new_label(ChromeDensity.read_size(TABLE_ROW_SIZE), false,
		UiTheme.color(&"text"))


static func tie() -> Panel:
	var panel := _panel()
	for i in range(2):
		_label(panel, "Side%d" % i, TIE_NAME_SIZE, true, &"text")
	_label(panel, "Agg", TIE_TAIL_SIZE, false, &"soft")
	_label(panel, "Tail", TIE_TAIL_SIZE, true, &"dim")
	return panel


static func entrant() -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label(root, "Text", ENTRANT_NAME_SIZE, true, &"text")
	_label(root, "Assoc", ENTRANT_TAIL_SIZE, false, &"dim")
	_label(root, "Tail", ENTRANT_TAIL_SIZE, false, &"soft")
	return root


static func table_row() -> Panel:
	var panel := _panel()
	var accent := ColorRect.new()
	accent.name = "Accent"
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(accent)
	_label(panel, "Pos", TABLE_ROW_SIZE, false, &"dim")
	_label(panel, "Club", TABLE_NAME_SIZE, true, &"text")
	for j in range(10):
		_label(panel, "Col%d" % j, TABLE_ROW_SIZE, false, &"soft")
	return panel


static func pot(head_size: int) -> Panel:
	var panel := _panel()
	_label(panel, "Head", head_size, true, &"gold")
	var clubs := Control.new()
	clubs.name = "Clubs"
	clubs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(clubs)
	return panel


static func draw_row(name_size: int, md_size: int) -> Panel:
	var panel := _panel()
	_label(panel, "Home", name_size, true, &"text")
	_label(panel, "Between", 9, false, &"dim")
	_label(panel, "Away", name_size, true, &"text")
	_label(panel, "MD", md_size, true, &"dim")
	return panel


static func _panel() -> Panel:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return panel


static func _label(parent: Node, node_name: String, size: int, bold: bool,
		ink: StringName) -> Label:
	var label := WikiText.new_label(ChromeDensity.read_size(size), bold, UiTheme.color(ink))
	label.name = node_name
	parent.add_child(label)
	return label
