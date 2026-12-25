extends GdToolsTest


func test_gregorian_leap_years_and_month_lengths() -> void:
	assert_true(GregorianDate.is_leap(1976))
	assert_true(GregorianDate.is_leap(2000))
	assert_false(GregorianDate.is_leap(1900))
	assert_false(GregorianDate.is_leap(1975))
	assert_eq(GregorianDate.days_in_month(1900, 2), 28)
	assert_eq(GregorianDate.days_in_month(2000, 2), 29)
	assert_eq(GregorianDate.days_in_month(1976, 2), 29)
	assert_eq(GregorianDate.days_in_month(1978, 2), 28)
	assert_eq(GregorianDate.days_in_month(1978, 4), 30)
	assert_eq(GregorianDate.days_in_month(1978, 12), 31)
	assert_eq(GregorianDate.days_in_month(1978, 0), 0)


func test_gregorian_weekdays_use_integer_arithmetic_before_1970() -> void:
	assert_eq(GregorianDate.weekday(1900, 1, 1), 1)
	assert_eq(GregorianDate.weekday(1970, 1, 1), 4)
	assert_eq(GregorianDate.weekday(2000, 1, 1), 6)
	assert_eq(GregorianDate.weekday(1976, 2, 29), 0)
	assert_eq(GregorianDate.weekday(1978, 1, 1), 0)
	assert_eq(GregorianDate.weekday(1975, 4, 12), 6)


func test_gregorian_parse_validate_and_format() -> void:
	assert_eq(GregorianDate.parse("1975-04-12"),
		{"year": 1975, "month": 4, "day": 12})
	assert_eq(GregorianDate.parse("1975-02-30"), {})
	assert_eq(GregorianDate.parse("1975-2-3"), {})
	assert_eq(GregorianDate.parse(""), {})
	assert_eq(GregorianDate.iso(1975, 4, 12), "1975-04-12")
	assert_eq(GregorianDate.pretty("1975-04-12"), "12 Apr 1975")
	assert_eq(GregorianDate.month_label(1), "January")
	assert_eq(GregorianDate.month_label(12), "December")
	assert_eq(GregorianDate.weekday_for(0), "Su")
	assert_eq(GregorianDate.weekday_for(6), "Sa")
	assert_false(GregorianDate.valid(1900, 2, 29))
	assert_true(GregorianDate.valid(2000, 2, 29))


func test_gregorian_day_steps_clamp_and_roll_over() -> void:
	assert_eq(GregorianDate.add_days(1975, 4, 12, 1, 1900, 2008), [1975, 4, 13])
	assert_eq(GregorianDate.add_days(1978, 2, 28, 1, 1900, 2008), [1978, 3, 1])
	assert_eq(GregorianDate.add_days(1976, 2, 29, 1, 1900, 2008), [1976, 3, 1])
	assert_eq(GregorianDate.add_days(1978, 1, 1, -1, 1900, 2008), [1977, 12, 31])
	assert_eq(GregorianDate.add_days(1900, 1, 1, -1, 1900, 2008), [1900, 1, 1])
	assert_eq(GregorianDate.add_days(2008, 12, 31, 1, 1900, 2008), [2008, 12, 31])
	assert_eq(GregorianDate.clamp_day(1978, 2, 31), 28)
	assert_eq(GregorianDate.clamp_day(1976, 2, 31), 29)
