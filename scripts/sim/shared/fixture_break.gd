class_name FixtureBreak
extends RefCounted


static func window(rules: Dictionary) -> Array:
	var gap: Dictionary = rules.get("winter_break", {})
	var start := str(rules.get("season_start", ""))
	if gap.is_empty() or start.length() < 10:
		return []
	var off := anchor(start, str(gap.get("from", "")))
	var back := anchor(start, str(gap.get("to", "")))
	if off < 0 or back < off:
		return []
	return [off, back]


static func span(rules: Dictionary) -> Array:
	var gap := window(rules)
	if gap.is_empty():
		return []
	return [CalendarArithmetic.date_from(int(gap[0])), CalendarArithmetic.date_from(int(gap[1]))]


static func covers(gap: Array, date: String) -> bool:
	if gap.is_empty():
		return false
	var day := CalendarArithmetic.days_from(date)
	return day >= int(gap[0]) and day <= int(gap[1])


static func anchor(start: String, month_day: String) -> int:
	if month_day.length() < 10:
		return -1
	var year := int(start.substr(0, 4))
	var tail := month_day.substr(4)
	if tail < start.substr(4):
		year += 1
	return CalendarArithmetic.days_from("%04d%s" % [year, tail])


static func dates(rules: Dictionary, rounds: int, midweek: int) -> Array:
	var gap := window(rules)
	var start := str(rules.get("season_start", LeagueRules.DEFAULTS["season_start"]))
	var end := str(rules.get("season_end", LeagueRules.DEFAULTS["season_end"]))
	if gap.is_empty():
		return FixtureCalendar.round_dates(start, end, rounds, midweek)
	var first := CalendarArithmetic.days_from(start)
	var last := CalendarArithmetic.days_from(end)
	var before := maxi(int(gap[0]) - first, 0)
	var after := maxi(last - int(gap[1]), 0)
	var autumn := clampi(int(round(float(rounds) * float(before) / float(maxi(before + after, 1)))),
		1, maxi(rounds - 1, 1))
	var autumn_mid := int(round(float(midweek) * float(autumn) / float(maxi(rounds, 1))))
	var out := FixtureCalendar.round_dates(start,
		CalendarArithmetic.date_from(int(gap[0]) - 1), autumn, autumn_mid)
	out.append_array(FixtureCalendar.round_dates(
		CalendarArithmetic.date_from(int(gap[1]) + 1), end, rounds - autumn, midweek - autumn_mid))
	return out
