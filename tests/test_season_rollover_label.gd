extends GdToolsTest


func test_split_year_cycles_advance_the_full_label_window() -> void:
	for cycle in [SeasonHemisphere.EUROPE, SeasonHemisphere.AUSTRALIA]:
		assert_true(SeasonHemisphere.split_year(cycle), "%s lost its split-year flag" % cycle)
		assert_eq(SeasonHemisphere.next_rollover_label(cycle, "2026-27"), "2027-28",
			"%s did not advance a split-year label" % cycle)
		assert_eq(SeasonHemisphere.next_rollover_label(cycle, "2026"), "2026",
			"%s did not keep a malformed label through SeasonCalendar" % cycle)


func test_calendar_year_cycles_advance_the_year_digit() -> void:
	for cycle in [SeasonHemisphere.SOUTH_AMERICA, SeasonHemisphere.NORWAY,
			SeasonHemisphere.SWEDEN, SeasonHemisphere.KOREA]:
		assert_false(SeasonHemisphere.split_year(cycle), "%s gained a split-year flag" % cycle)
		assert_eq(SeasonHemisphere.next_rollover_label(cycle, "2026"), "2027",
			"%s did not advance a calendar-year label" % cycle)
		assert_eq(SeasonHemisphere.next_rollover_label(cycle, "2026-27"), "2027",
			"%s did not advance the leading year of a split label" % cycle)
