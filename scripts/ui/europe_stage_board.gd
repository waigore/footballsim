class_name EuropeStageBoard
extends Control


var names: InterestNames = null
var view := {}

var _chips: Array = []
var _tabs: Array = []
var _cols: Array = []
var _groups: Array = []
var _notes: Array = []
var _ties: Array = []
var _entrants: Array = []
var _table: Array = []
var _ranks: Array = []
var sticky: StickyBand = null
var _scroll: Control = null


func _init() -> void:
	name = "EuropeStageBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_scroll = Control.new()
	_scroll.name = "Scrolling"
	_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(_scroll)
	sticky = StickyBand.new(self)


func sync_sticky(scroll: float, hscroll: float) -> void:
	sticky.sync(scroll, hscroll, LeagueChrome.HEADER)


func sticky_rects() -> Array:
	return sticky.rects()


func settle(items: Array) -> void:
	sticky.clear()
	var used := {"chip": 0, "tab": 0, "col": 0, "group": 0, "note": 0, "tie": 0,
		"entrant": 0, "table": 0, "rank": 0}
	for item in items:
		var rect: Rect2 = item["rect"]
		var kind := str(item.get("kind", ""))
		if LeagueEuropeTable.KINDS.has(kind):
			if kind == "eu_legend":
				EuropeStageTextView.paint_legend(_note(used["note"]), rect, item)
				used["note"] += 1
				continue
			if kind == "eu_head" and bool(item.get("sticky", false)):
				var panel := sticky.place(rect, float(item.get("table_end", rect.end.y)))
				EuropeStageTableView.paint(panel, rect, item)
				continue
			EuropeStageTableView.paint(_table_row(used["table"]), rect, item)
			used["table"] += 1
			continue
		match kind:
			"chip":
				EuropeStagePillView.paint_chip(_chip(used["chip"]), rect, item)
				used["chip"] += 1
			"tab":
				EuropeStagePillView.paint_tab(_tab(used["tab"]), rect, item)
				used["tab"] += 1
			"eu_col":
				EuropeStageTextView.paint_column(_col(used["col"]), rect, item)
				used["col"] += 1
			"eu_group":
				EuropeStageTextView.paint_group(_group(used["group"]), rect, item)
				used["group"] += 1
			"eu_caption", "caption":
				EuropeStageTextView.paint_caption(_note(used["note"]), rect, item)
				used["note"] += 1
			"note":
				EuropeStageTextView.paint_note(_note(used["note"]), rect, item)
				used["note"] += 1
			"eu_tie":
				EuropeStageTieView.paint(_tie(used["tie"]), rect, item, view, names)
				used["tie"] += 1
			"eu_entrant":
				EuropeStageEntrantView.paint(_entrant(used["entrant"]), rect, item)
				used["entrant"] += 1
			"eu_rank":
				EuropeStageRankView.paint(_rank(used["rank"]), rect, item)
				used["rank"] += 1
			"door":
				EuropeStagePillView.paint_door(_chip(used["chip"]), rect, item)
				used["chip"] += 1
	WikiNodePool.hide_tail(_chips, used["chip"])
	WikiNodePool.hide_tail(_tabs, used["tab"])
	WikiNodePool.hide_tail(_cols, used["col"])
	WikiNodePool.hide_tail(_groups, used["group"])
	WikiNodePool.hide_tail(_notes, used["note"])
	WikiNodePool.hide_tail(_ties, used["tie"])
	WikiNodePool.hide_tail(_entrants, used["entrant"])
	WikiNodePool.hide_tail(_table, used["table"])
	WikiNodePool.hide_tail(_ranks, used["rank"])
	sticky.settle()


func _chip(index: int) -> Panel:
	return WikiNodePool.borrow(_chips, _scroll, "Chip", index, EuropeChromeParts.chip) as Panel


func _tab(index: int) -> Panel:
	return WikiNodePool.borrow(_tabs, _scroll, "Tab", index, EuropeChromeParts.tab) as Panel


func _col(index: int) -> Control:
	return WikiNodePool.borrow(_cols, _scroll, "Col", index, EuropeChromeParts.col) as Control


func _group(index: int) -> Label:
	return WikiNodePool.borrow(_groups, _scroll, "Group", index, EuropeChromeParts.group) as Label


func _note(index: int) -> Label:
	return WikiNodePool.borrow(_notes, _scroll, "Note", index, EuropeChromeParts.note) as Label


func _tie(index: int) -> Panel:
	return WikiNodePool.borrow(_ties, _scroll, "Tie", index, EuropeChromeParts.tie) as Panel


func _entrant(index: int) -> Control:
	return WikiNodePool.borrow(_entrants, _scroll, "Entrant", index,
		EuropeChromeParts.entrant) as Control


func _table_row(index: int) -> Panel:
	return WikiNodePool.borrow(_table, _scroll, "Table", index,
		EuropeChromeParts.table_row) as Panel


func _rank(index: int) -> Control:
	return WikiNodePool.borrow(_ranks, _scroll, "Rank", index, EuropeChromeParts.rank) as Control
