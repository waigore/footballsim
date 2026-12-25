class_name GregorianDate
extends RefCounted

const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August",
	"September", "October", "November", "December"]
const SHORT := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov",
	"Dec"]
const WEEKDAYS := ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]
const DAYS := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]


static func is_leap(year: int) -> bool:
	return (year % 4 == 0 and year % 100 != 0) or year % 400 == 0


static func days_in_month(year: int, month: int) -> int:
	if month < 1 or month > 12:
		return 0
	if month == 2 and is_leap(year):
		return 29
	return int(DAYS[month - 1])


static func valid(year: int, month: int, day: int) -> bool:
	return year >= 1 and month >= 1 and month <= 12 and day >= 1 \
		and day <= days_in_month(year, month)


static func parse(text: String) -> Dictionary:
	var parts := text.strip_edges().split("-")
	if parts.size() != 3 or parts[0].length() != 4 or parts[1].length() != 2 \
			or parts[2].length() != 2:
		return {}
	if not parts[0].is_valid_int() or not parts[1].is_valid_int() or not parts[2].is_valid_int():
		return {}
	var year := int(parts[0])
	var month := int(parts[1])
	var day := int(parts[2])
	if not valid(year, month, day):
		return {}
	return {"year": year, "month": month, "day": day}


static func iso(year: int, month: int, day: int) -> String:
	return "%04d-%02d-%02d" % [year, month, day]


static func days_before_year(year: int) -> int:
	var y := year - 1
	return y * 365 + y / 4 - y / 100 + y / 400


static func weekday(year: int, month: int, day: int) -> int:
	var before := days_before_year(year)
	for i in range(month - 1):
		before += days_in_month(year, i + 1)
	before += day - 1
	return (before + 1) % 7


static func weekday_for(headers_index: int) -> String:
	return str(WEEKDAYS[clampi(headers_index, 0, 6)])


static func clamp_day(year: int, month: int, day: int) -> int:
	return clampi(day, 1, maxi(days_in_month(year, month), 1))


static func pretty(text: String) -> String:
	var parts := parse(text)
	if parts.is_empty():
		return text.strip_edges()
	return "%d %s %d" % [int(parts["day"]), str(SHORT[int(parts["month"]) - 1]),
		int(parts["year"])]


static func month_label(month: int) -> String:
	if month < 1 or month > 12:
		return ""
	return str(MONTHS[month - 1])


static func add_days(year: int, month: int, day: int, delta: int, min_year: int,
		max_year: int) -> Array:
	var y := year
	var m := month
	var d := day
	var left := absi(delta)
	var step := 1 if delta >= 0 else -1
	for _i in range(left):
		if step > 0:
			d += 1
			if d > days_in_month(y, m):
				d = 1
				m += 1
				if m > 12:
					m = 1
					y += 1
		else:
			d -= 1
			if d < 1:
				m -= 1
				if m < 1:
					m = 12
					y -= 1
				d = days_in_month(y, m)
	if y < min_year:
		return [min_year, 1, 1]
	if y > max_year:
		return [max_year, 12, 31]
	return [y, m, d]
