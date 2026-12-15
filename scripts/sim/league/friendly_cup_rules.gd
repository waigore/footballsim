class_name FriendlyCupRules
extends RefCounted


static func build(style: String, label: String, country: String, host_club: String,
		venue: String, dates: Array, tour: bool) -> Dictionary:
	var rules := {
		"kind": "friendly", "format": style, "season_label": label,
		"country": country, "host_club_id": host_club, "host_venue": venue,
		"hosted": false, "tour": tour,
		"bench": {"named": 9, "changes": 5, "stoppages": 3,
			"et_extra_sub": false, "et_extra_opportunity": false},
		"entrants": {}, "europe": {},
	}
	if style == Friendlies.FORMAT_AUDI:
		rules["rounds"] = [
			{"id": "SF", "name": "Semi-finals", "date": str(dates[0]), "ties": 2,
				"legs": 1, "extra_time": false, "decider": "pens",
				"host": "neutral", "venue": venue, "regional": false},
			{"id": "F", "name": "Final", "date": str(dates[1]), "ties": 1,
				"legs": 1, "extra_time": false, "decider": "pens",
				"host": "neutral", "venue": venue, "regional": false},
			{"id": "TP", "name": "Third place", "date": str(dates[1]), "ties": 1,
				"legs": 1, "extra_time": false, "decider": "pens",
				"host": "neutral", "venue": venue, "regional": false},
		]
	elif style == Friendlies.FORMAT_EMIRATES:
		rules["rounds"] = [
			{"id": "D1", "name": "Day one", "date": str(dates[0]), "ties": 2,
				"legs": 1, "extra_time": false, "decider": "",
				"host": "neutral", "venue": venue, "regional": false},
			{"id": "D2", "name": "Day two", "date": str(dates[1]), "ties": 2,
				"legs": 1, "extra_time": false, "decider": "",
				"host": "neutral", "venue": venue, "regional": false},
		]
		rules["scoring"] = {"win": 3, "draw": 1, "goal_bonus": 1}
		rules["teams"] = 4
	else:
		rules["rounds"] = [
			{"id": "R1", "name": "Matchday 1", "date": str(dates[0]), "ties": 4,
				"legs": 1, "extra_time": false, "decider": "pens",
				"host": "neutral", "venue": venue, "regional": false},
			{"id": "R2", "name": "Matchday 2", "date": str(dates[1]), "ties": 4,
				"legs": 1, "extra_time": false, "decider": "pens",
				"host": "neutral", "venue": venue, "regional": false},
			{"id": "R3", "name": "Matchday 3", "date": str(dates[2]), "ties": 4,
				"legs": 1, "extra_time": false, "decider": "pens",
				"host": "neutral", "venue": venue, "regional": false},
		]
		rules["scoring"] = {"win": 3, "pens_win": 2, "pens_loss": 1}
		rules["teams"] = 8
		rules["multi_venue"] = true
	return rules
