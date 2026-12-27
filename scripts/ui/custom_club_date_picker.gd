class_name CustomClubDatePicker
extends Control

const ROW_H := CustomClubDatePickerLayout.ROW_H
const GAP := CustomClubDatePickerLayout.GAP
const CARD_H := CustomClubDatePickerLayout.CARD_H
const CAPTION_H := CustomClubDatePickerLayout.CAPTION_H

var form: Control = null
var raw := ""
var expanded := false
var view_year := 1978
var view_month := 1
var view_day := 1
var min_year := CustomClubDatePickerActions.MIN_YEAR
var max_year := CustomClubDatePickerActions.MAX_YEAR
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


func configure(form_in: Control, row: Dictionary) -> void:
	form = form_in
	raw = str(row.get("raw", row.get("value", "")))
	expanded = bool(row.get("expanded", false))
	min_year = int(row.get("min_year", CustomClubDatePickerActions.MIN_YEAR))
	max_year = int(row.get("max_year", CustomClubDatePickerActions.MAX_YEAR))
	show_age = bool(row.get("show_age", true))
	ref_date = str(row.get("ref_date", CustomClubSquad.REFERENCE_DATE))
	year_focused = bool(row.get("year_focused", false))
	year_text = str(row.get("year_text", ""))
	var parsed := GregorianDate.parse(raw)
	var base: Array = CustomClubDatePickerActions.DEFAULT_DATE.duplicate() \
		if parsed.is_empty() else [
		int(parsed["year"]), int(parsed["month"]), int(parsed["day"])]
	view_year = int(base[0])
	view_month = int(base[1])
	view_day = int(base[2])
	layout.build(CustomClubDatePickerActions.trigger_text(raw, show_age, ref_date))


func settle(holder: Control, wide: float, tall: float, narrow_form: bool) -> void:
	layout.settle(holder, wide, tall, narrow_form)
