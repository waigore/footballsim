class_name CalendarArithmetic
extends RefCounted


const SECONDS_PER_DAY := 86400


static var _days_cache: Dictionary = {}
static var _date_cache: Dictionary = {}
static var _weekday_cache: Dictionary = {}


static func days_from(date: String) -> int:
	if _days_cache.has(date):
		return int(_days_cache[date])
	var value := int(Time.get_unix_time_from_datetime_string(date + "T00:00:00")) / SECONDS_PER_DAY
	_days_cache[date] = value
	return value


static func date_from(days: int) -> String:
	if _date_cache.has(days):
		return str(_date_cache[days])
	var value := Time.get_date_string_from_unix_time(days * SECONDS_PER_DAY)
	_date_cache[days] = value
	return value


static func weekday_of(days: int) -> int:
	if _weekday_cache.has(days):
		return int(_weekday_cache[days])
	var value := int(Time.get_datetime_dict_from_unix_time(days * SECONDS_PER_DAY)["weekday"])
	_weekday_cache[days] = value
	return value


static func add_days(date: String, days: int) -> String:
	return date_from(days_from(date) + days)


static func add_years(date: String, years: int) -> String:
	if date.length() < 10 or years == 0:
		return date
	var d := Time.get_datetime_dict_from_datetime_string(date.substr(0, 10) + "T00:00:00", true)
	if d.is_empty():
		return date
	var year := int(d["year"]) + years
	var month := int(d["month"])
	var day := mini(int(d["day"]), days_in_month(year, month))
	return "%04d-%02d-%02d" % [year, month, day]


static func days_in_month(year: int, month: int) -> int:
	if month == 2:
		var leap := year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
		return 29 if leap else 28
	if month == 4 or month == 6 or month == 9 or month == 11:
		return 30
	return 31
