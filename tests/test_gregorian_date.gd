extends GdToolsTest


func test_gregorian_leap_years_and_month_lengths() -> void:
	assert_false(GregorianDate.leap(1900), "1900 must not be a leap year")
	assert_true(GregorianDate.leap(2000), "2000 must be a leap year")
	assert_true(GregorianDate.leap(1976), "1976 must be a leap year")
	assert_false(GregorianDate.leap(1978), "1978 must not be a leap year")
	assert_eq(GregorianDate.days_in_month(1900, 2), 28, "1900 February")
	assert_eq(GregorianDate.days_in_month(2000, 2), 29, "2000 February")
	assert_eq(GregorianDate.days_in_month(1978, 2), 28, "1978 February")
	assert_eq(GregorianDate.days_in_month(1976, 2), 29, "1976 February")
	assert_eq(GregorianDate.days_in_month(1978, 4), 30, "April")
	assert_eq(GregorianDate.days_in_month(1978, 1), 31, "January")
	assert_eq(GregorianDate.days_in_month(1978, 0), 0, "month zero")
	assert_eq(GregorianDate.days_in_month(1978, 13), 0, "month thirteen")


func test_gregorian_weekdays_hold_before_and_after_1970() -> void:
	assert_eq(GregorianDate.weekday(1975, 4, 12), 6, "1975-04-12 was Saturday")
	assert_eq(GregorianDate.weekday(1969, 7, 20), 0, "1969-07-20 was Sunday")
	assert_eq(GregorianDate.weekday(1900, 1, 1), 1, "1900-01-01 was Monday")
	assert_eq(GregorianDate.weekday(2000, 1, 1), 6, "2000-01-01 was Saturday")
	assert_eq(GregorianDate.weekday(2026, 7, 1), 3, "2026-07-01 is Wednesday")
	assert_eq(GregorianDate.weekday(2008, 12, 31), 3, "2008-12-31 was Wednesday")


func test_gregorian_parse_and_validation_reject_impossible_dates() -> void:
	assert_true(GregorianDate.valid("1975-04-12"), "a real date was rejected")
	assert_true(GregorianDate.valid("2000-02-29"), "a leap day was rejected")
	assert_true(GregorianDate.valid("2012-03-10"), "a date above the picker bounds was rejected")
	assert_false(GregorianDate.valid("1975-02-30"), "February 30 was accepted")
	assert_false(GregorianDate.valid("1900-02-29"), "a non-leap century day was accepted")
	assert_false(GregorianDate.valid("1899-12-31"), "a year before 1900 was accepted")
	assert_false(GregorianDate.valid("1975-4-12"), "an unpadded date was accepted")
	assert_false(GregorianDate.valid("abcd-ef-gh"), "letters were accepted")
	assert_false(GregorianDate.valid(""), "an empty string was accepted")
	var parsed := GregorianDate.parse("1975-04-12")
	assert_eq(int(parsed["year"]), 1975, "year")
	assert_eq(int(parsed["month"]), 4, "month")
	assert_eq(int(parsed["day"]), 12, "day")


func test_gregorian_shift_day_and_clamping() -> void:
	var next := GregorianDate.shift_day(1978, 1, 31, 1)
	assert_eq(GregorianDate.format(int(next["year"]), int(next["month"]), int(next["day"])),
		"1978-02-01", "January 31 + 1")
	var prev := GregorianDate.shift_day(2000, 3, 1, -1)
	assert_eq(GregorianDate.format(int(prev["year"]), int(prev["month"]), int(prev["day"])),
		"2000-02-29", "2000 March 1 - 1")
	var non_leap := GregorianDate.shift_day(1900, 3, 1, -1)
	assert_eq(GregorianDate.format(int(non_leap["year"]), int(non_leap["month"]),
		int(non_leap["day"])), "1900-02-28", "1900 March 1 - 1")
	var year_end := GregorianDate.shift_day(1976, 2, 29, 1)
	assert_eq(GregorianDate.format(int(year_end["year"]), int(year_end["month"]),
		int(year_end["day"])), "1976-03-01", "leap day + 1")
	assert_eq(GregorianDate.clamp_picker("1899-12-31"), "1900-01-01", "lower clamp")
	assert_eq(GregorianDate.clamp_picker("2012-03-10"), "2008-12-31", "upper clamp")
	assert_eq(GregorianDate.clamp_picker("1978-01-01"), "1978-01-01", "in-range clamp")
