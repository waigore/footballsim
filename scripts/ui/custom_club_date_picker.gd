class_name CustomClubDatePicker
extends Control

const ROW_H := CustomClubDatePickerLayout.ROW_H
const GAP := CustomClubDatePickerLayout.GAP
const CARD_H := CustomClubDatePickerLayout.CARD_H
const CAPTION_H := CustomClubDatePickerLayout.CAPTION_H
const MIN_YEAR := 1900
const MAX_YEAR := 2008
const DEFAULT_DATE := [1978, 1, 1]
const PATH := "manager/date_of_birth"

var form: Control = null
var raw := ""
var expanded := false
var view_year := 1978
var view_month := 1
var view_day := 1
var min_year := MIN_YEAR
var max_year := MAX_YEAR
var show_age := true
var ref_date := CustomClubSquad.REFERENCE_DATE
var year_focused := false
var year_text := ""
var _trigger: Panel = null
var _trigger_text: Label = null
var _trigger_arrow: Label = null
var _card: Panel = null
var _year_buttons: Dictionary = {}
var _year_panel: Panel = null
var _year_label: Label = null
var _month_buttons: Dictionary = {}
var _month_panel: Panel = null
var _month_label: Label = null
var _week_labels: Array = []
var _days: Array = []
var _done: CompactDoorButton = null
var layout: CustomClubDatePickerLayout = null


func _init() -> void:
	name = "DatePicker"
	layout = CustomClubDatePickerLayout.new(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()


static func row_height(row: Dictionary, _wide: float, narrow_form: bool = false) -> float:
	var base: float = ROW_H + (CAPTION_H if narrow_form else 0.0)
	return base + GAP + CARD_H if bool(row.get("expanded", false)) else base


static func trigger_text(value: String, with_age: bool,
		reference: String = CustomClubSquad.REFERENCE_DATE) -> String:
	var shown := value.strip_edges()
	if shown == "":
		return "Not set"
	if GregorianDate.parse(shown).is_empty():
		return shown
	var out := GregorianDate.pretty(shown)
	if with_age:
		out += "  ·  Age %d" % JobPeople.age_on(shown, reference)
	return out


static func view_of(draft: CustomClubDraft) -> Array:
	var parsed := GregorianDate.parse(draft.text_of(PATH))
	if parsed.is_empty():
		return DEFAULT_DATE.duplicate()
	return [int(parsed["year"]), int(parsed["month"]), int(parsed["day"])]


static func write_date(draft: CustomClubDraft, year: int, month: int, day: int) -> void:
	draft.write(PATH, GregorianDate.iso(year, month,
		GregorianDate.clamp_day(year, month, day)))


static func commit_year(draft: CustomClubDraft) -> bool:
	if not draft.date_year_focus:
		return false
	var text := draft.date_year_text
	draft.date_year_focus = false
	draft.date_year_fresh = false
	draft.date_year_text = ""
	if text.length() == 4 and text.is_valid_int():
		var year := clampi(int(text), MIN_YEAR, MAX_YEAR)
		var view := view_of(draft)
		write_date(draft, year, int(view[1]), int(view[2]))
		return true
	return false


static func cancel_year(draft: CustomClubDraft) -> void:
	draft.date_year_focus = false
	draft.date_year_fresh = false
	draft.date_year_text = ""


static func close(draft: CustomClubDraft) -> void:
	cancel_year(draft)
	draft.date_open = false


static func action(draft: CustomClubDraft, arg: String) -> bool:
	if arg == "toggle":
		if draft.date_open:
			commit_year(draft)
			close(draft)
		else:
			draft.date_open = true
			cancel_year(draft)
			draft.focus = ""
		return true
	if not draft.date_open:
		return false
	if arg == "done":
		commit_year(draft)
		close(draft)
		return true
	if arg == "year_focus":
		if draft.date_year_focus:
			commit_year(draft)
		else:
			var current := view_of(draft)
			draft.date_year_focus = true
			draft.date_year_text = str(int(current[0]))
			draft.date_year_fresh = true
			draft.focus = ""
		return true
	commit_year(draft)
	var view := view_of(draft)
	var year := int(view[0])
	var month := int(view[1])
	var day := int(view[2])
	match arg:
		"yminus10":
			year = clampi(year - 10, MIN_YEAR, MAX_YEAR)
		"yplus10":
			year = clampi(year + 10, MIN_YEAR, MAX_YEAR)
		"yprev":
			year = clampi(year - 1, MIN_YEAR, MAX_YEAR)
		"ynext":
			year = clampi(year + 1, MIN_YEAR, MAX_YEAR)
		"mprev":
			month = 12 if month <= 1 else month - 1
		"mnext":
			month = 1 if month >= 12 else month + 1
		_:
			if arg.begins_with("day="):
				var chosen := arg.substr(4)
				if not chosen.is_valid_int():
					return false
				day = int(chosen)
			else:
				return false
	write_date(draft, year, month, day)
	return true


static func step_day(draft: CustomClubDraft, delta: int) -> bool:
	if not draft.date_open:
		return false
	commit_year(draft)
	var view := view_of(draft)
	var next := GregorianDate.add_days(int(view[0]), int(view[1]), int(view[2]), delta,
		MIN_YEAR, MAX_YEAR)
	write_date(draft, int(next[0]), int(next[1]), int(next[2]))
	return true


static func year_key(draft: CustomClubDraft, event: InputEventKey) -> void:
	var code := event.keycode
	if code == KEY_ESCAPE:
		cancel_year(draft)
	elif code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_TAB:
		commit_year(draft)
	elif code == KEY_BACKSPACE:
		draft.date_year_fresh = false
		draft.date_year_text = draft.date_year_text.left(-1)
	elif event.unicode >= 48 and event.unicode <= 57:
		_year_digit(draft, char(event.unicode))
	elif code >= KEY_0 and code <= KEY_9:
		_year_digit(draft, str(code - KEY_0))


static func _year_digit(draft: CustomClubDraft, ch: String) -> void:
	if draft.date_year_fresh:
		draft.date_year_text = ""
		draft.date_year_fresh = false
	if draft.date_year_text.length() < 4:
		draft.date_year_text += ch


func configure(form_in: Control, row: Dictionary) -> void:
	form = form_in
	raw = str(row.get("raw", row.get("value", "")))
	expanded = bool(row.get("expanded", false))
	min_year = int(row.get("min_year", MIN_YEAR))
	max_year = int(row.get("max_year", MAX_YEAR))
	show_age = bool(row.get("show_age", true))
	ref_date = str(row.get("ref_date", CustomClubSquad.REFERENCE_DATE))
	year_focused = bool(row.get("year_focused", false))
	year_text = str(row.get("year_text", ""))
	var parsed := GregorianDate.parse(raw)
	var base: Array = DEFAULT_DATE.duplicate() if parsed.is_empty() else [
		int(parsed["year"]), int(parsed["month"]), int(parsed["day"])]
	view_year = int(base[0])
	view_month = int(base[1])
	view_day = int(base[2])
	layout.build(trigger_text(raw, show_age, ref_date))


func settle(holder: Control, wide: float, tall: float, narrow_form: bool) -> void:
	layout.settle(holder, wide, tall, narrow_form)
