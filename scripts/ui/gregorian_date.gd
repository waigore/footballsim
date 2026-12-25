class_name GregorianDate
extends RefCounted

const MONTHS := ["January", "February", "March", "April", "May", "June", "July",
	"August", "September", "October", "November", "December"]
const MONTHS_SHORT := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug",
	"Sep", "Oct", "Nov", "Dec"]
const MIN_YEAR := 1900
const PICKER_MAX_YEAR := 2008
const PICKER_MIN_DATE := "1900-01-01"
const PICKER_MAX_DATE := "2008-12-31"
const DEFAULT_VIEW := "1978-01-01"


static func leap(year: int) -> bool:
	return year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)


static func days_in_month(year: int, month: int) -> int:
	if month < 1 or month > 12:
		return 0
	if month == 2:
		return 29 if leap(year) else 28
	if month == 4 or month == 6 or month == 9 or month == 11:
		return 30
	return 31


static func parse(text: String) -> Dictionary:
	var out := {"ok": false, "year": 0, "month": 0, "day": 0}
	if text.length() != 10 or text[4] != "-" or text[7] != "-":
		return out
	var digits := text.substr(0, 4) + text.substr(5, 2) + text.substr(8, 2)
	for ch in digits:
		if ch < "0" or ch > "9":
			return out
	var year := int(text.substr(0, 4))
	var month := int(text.substr(5, 2))
	var day := int(text.substr(8, 2))
	if year < MIN_YEAR or month < 1 or month > 12 or day < 1:
		return out
	if day > days_in_month(year, month):
		return out
	out["ok"] = true
	out["year"] = year
	out["month"] = month
	out["day"] = day
	return out


static func valid(text: String) -> bool:
	return bool(parse(text).get("ok", false))


static func weekday(year: int, month: int, day: int) -> int:
	var offsets := [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
	var y := year - 1 if month < 3 else year
	return posmod(y + y / 4 - y / 100 + y / 400 + int(offsets[month - 1]) + day, 7)


static func format(year: int, month: int, day: int) -> String:
	return "%04d-%02d-%02d" % [year, month, day]


static func shift_day(year: int, month: int, day: int, delta: int) -> Dictionary:
	var y := year
	var m := month
	var d := day + delta
	while d < 1:
		m -= 1
		if m < 1:
			m = 12
			y -= 1
		d += days_in_month(y, m)
	while d > days_in_month(y, m):
		d -= days_in_month(y, m)
		m += 1
		if m > 12:
			m = 1
			y += 1
	return {"year": y, "month": m, "day": d}


static func clamp_picker(text: String) -> String:
	if text < PICKER_MIN_DATE:
		return PICKER_MIN_DATE
	if text > PICKER_MAX_DATE:
		return PICKER_MAX_DATE
	return text
