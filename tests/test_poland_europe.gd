extends GdToolsTest


func test_poland_reads_ekstraklasa_and_puchar_polski_for_europe() -> void:
	assert_eq(str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get("POL", "")), "EKS",
		"the picks do not read Ekstraklasa")
	assert_eq(str(LeagueEuropeEntries.ASSOCIATION_LEAGUE.get("POL", "")), "EKS",
		"the entries do not read Ekstraklasa")
	assert_eq(LeagueEuropePicks.cup_of("POL", "UEL", "Q3MP"), "PP",
		"the UEL cup slot is not Puchar Polski")
	var rounds := {
		"q3": {"round": "Q3MP", "slots": 1, "slot_kind": "cup", "source": "base"},
		"q2": {"round": "Q2MP", "slots": 2, "slot_kind": "place", "source": "base"},
	}
	var places := ["A", "B", "C", "D", "E", "F"]
	var picks := LeagueEuropePicks.fill("POL", "UEL", rounds, places, {"PP": "F"},
		{"A": true, "B": true})
	assert_eq(str(picks[0].get("club", "")), "F", "the cup winner lost UEL Q3")
	assert_eq(str(picks[0].get("source", "")), "PUCHAR POLSKI WINNER",
		"the slot does not name the cup")


func test_polish_youth_read_polish_names() -> void:
	assert_eq(str(JobMint.COUNTRY_KEYS.get("POL", "")), "Poland",
		"the job mint has no Polish name pool")
	assert_eq(YouthIntake._nationality({"competition_id": "EKS", "country": "POL"}), "Poland",
		"a Polish academy intake is not Polish")
