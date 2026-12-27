extends GdToolsTest


func _fact(items: Array, key: String) -> String:
	for item in items:
		if str((item as Array)[0]) == key:
			return str((item as Array)[1])
	return ""


func test_polish_competition_short_labels() -> void:
	var want := {"EKS": "EKSTRAKLASA", "PL1": "I LIGA", "PP": "PUCHAR POLSKI",
		"SPP": "SUPERPUCHAR POLSKI"}
	for competition_id in want:
		assert_eq(str(WikiCompetitions.SHORT.get(competition_id, "")), want[competition_id],
			"%s has no encyclopedia short label" % competition_id)


func test_polish_picker_narrow_labels() -> void:
	var want := {"EKS": "POL", "PL1": "POL2", "PP": "PP", "SPP": "SPP"}
	for competition_id in want:
		assert_eq(str(LeagueCompetitionLabels.NARROW_LABELS.get(competition_id, "")),
			want[competition_id], "%s has no narrow picker label" % competition_id)


func test_the_super_cup_sheet_reads_straight_to_penalties() -> void:
	var facts := WikiCup.facts("SPP", "F", {}, false)
	assert_eq(_fact(facts, "KIND"), "SUPERCUP", "the Superpuchar is not a supercup")
	assert_eq(_fact(facts, "LEGS"), "ONE", "the Superpuchar reads two legs")
	assert_eq(_fact(facts, "EXTRA TIME"), "PENALTIES ONLY", "the Superpuchar claims extra time")
	assert_eq(WikiCup.draw_note("SPP", "F"), "THE LEAGUE CHAMPION HOSTS AT ITS OWN GROUND",
		"the Superpuchar page does not name the champion's ground")


func test_the_puchar_polski_opens_with_all_clubs_in_one_leg_ties() -> void:
	var facts := WikiCup.facts("PP", "R1", {}, false)
	assert_eq(_fact(facts, "LEGS"), "ONE", "the Puchar Polski first round reads two legs")
	assert_eq(_fact(facts, "EXTRA TIME"), "YES", "the Puchar Polski first round lost extra time")
	assert_eq(_fact(facts, "ROUNDS"), "6", "the Puchar Polski is not six rounds")
