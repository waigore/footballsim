class_name CustomClubDatePickerActions
extends RefCounted

const MIN_YEAR := 1900
const MAX_YEAR := 2008
const DEFAULT_DATE := [1978, 1, 1]
const PATH := "manager/date_of_birth"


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
