class_name LeaguePodiumModel
extends RefCounted


static func sections(summary: Dictionary) -> Array:
	var out: Array = summary.get("competitions", [])
	if out.is_empty() and not summary.is_empty():
		out = [summary]
	return out


static func cups_of(summary: Dictionary) -> Array:
	var list: Variant = summary.get("cups", [])
	return list if list is Array else []


static func cups_height(summary: Dictionary) -> float:
	var cups := cups_of(summary)
	if cups.is_empty():
		return 0.0
	return 26.0 + 18.0 * float(cups.size())


static func promoted_count(section: Dictionary) -> int:
	if not section.has("promotion") and (section.get("table", []) as Array).is_empty():
		var rules: Dictionary = section.get("rules", {})
		return int(rules.get("promotion_places", 0)) + int(rules.get("promotion_playoff_places", 0))
	var ladder := promotion_rows(section)
	return (ladder["automatic"] as Array).size() + (ladder["playoff"] as Array).size()


static func promotion_rows(section: Dictionary) -> Dictionary:
	var ladder: Variant = section.get("promotion", {})
	if ladder is Dictionary and not (ladder as Dictionary).is_empty():
		return {
			"automatic": (ladder as Dictionary).get("automatic", []),
			"playoff": (ladder as Dictionary).get("playoff", []),
		}
	var rows: Array = section.get("table", [])
	var rules: Dictionary = section.get("rules", {})
	var auto := int(rules.get("promotion_places", 0))
	var more := int(rules.get("promotion_playoff_places", 0))
	return {"automatic": rows.slice(0, auto), "playoff": rows.slice(auto, auto + more)}


static func playoff_lines(note: Dictionary, rules: Dictionary) -> Array:
	if str(note.get("format", "")) == ScottishLowerPlayoff.FORMAT:
		return scottish_lower_lines(note)
	if str(note.get("format", "")) == SwissBarrage.FORMAT:
		return swiss_lines(note)
	if str(note.get("format", "")) == LeagueLadderPlayoff.SWEDEN:
		return sweden_lines(note)
	if str(note.get("format", "")) == LeagueItalyLadder.FORMAT:
		return italy_lines(note)
	var raw: Variant = rules.get("playoff", {})
	var playoff: Dictionary = raw if raw is Dictionary else {}
	if playoff.has("ladder"):
		return KoreaPodiumLines.lines(note, playoff)
	if str(playoff.get("level_after_90", "")) != "higher":
		return []
	var out: Array = ["ONE LEG · THE HIGHER SEED HOSTS · LEVEL AFTER 90' → HIGHER SEED GOES UP "
		+ "· NO EXTRA TIME OR PENALTIES"]
	for round in note.get("rounds", []):
		for raw_tie in (round as Dictionary).get("ties", []):
			out.append(tie_line(raw_tie))
	return out


static func scottish_lower_lines(note: Dictionary) -> Array:
	var out: Array = [
		"SPFL LOWER PLAY-OFF · TWO LEGS",
		"UPPER 9TH v LOWER 2ND–4TH · NO AWAY GOALS",
		"EXTRA TIME THEN PENALTIES",
		"LOWER WINNER SWAPS WITH UPPER 9TH",
	]
	for round in note.get("rounds", []):
		for raw_tie in (round as Dictionary).get("ties", []):
			out.append(scottish_tie_line(raw_tie))
	var promoted := str(note.get("promoted_club_id", ""))
	if promoted != "":
		out.append("SWAP · %s GOES UP" % str(note.get("winner_club", promoted)).to_upper())
	else:
		out.append("NO SWAP · UPPER 9TH STAYS UP")
	return out


static func scottish_tie_line(tie: Dictionary) -> String:
	var line := "%s  %s (%d) %d – %d %s (%d) AGG" % [str(tie.get("label", "")),
		str(tie.get("home_name", "")), int(tie.get("home_position", 0)),
		int(tie.get("home_goals", 0)), int(tie.get("away_goals", 0)),
		str(tie.get("away_name", "")), int(tie.get("away_position", 0))]
	if int(tie.get("pens_home", -1)) >= 0:
		line += "  (%d–%d PENS)" % [int(tie.get("pens_home", 0)), int(tie.get("pens_away", 0))]
	elif bool(tie.get("extra_time", false)):
		line += "  AET"
	return line


static func swiss_lines(note: Dictionary) -> Array:
	var out: Array = ["SSL 11TH v SCL 2ND · TWO LEGS · SCL 2ND HOSTS LEG 1"]
	for raw_round in note.get("rounds", []):
		var round_row: Dictionary = raw_round
		for raw_tie in round_row.get("ties", []):
			var tie: Dictionary = raw_tie
			out.append("AGG  %s  %d – %d  %s" % [str(tie.get("home_name", "")),
				int(tie.get("home_goals", 0)), int(tie.get("away_goals", 0)),
				str(tie.get("away_name", ""))])
			for raw_leg in tie.get("legs", []):
				var leg: Dictionary = raw_leg
				out.append("LEG %d  %s  %d – %d  %s" % [int(leg.get("leg", 0)),
					str(leg.get("home_name", "")), int(leg.get("home_goals", 0)),
					int(leg.get("away_goals", 0)), str(leg.get("away_name", ""))])
			if int(tie.get("pens_home", -1)) >= 0:
				out.append("PENALTIES  %d – %d" % [int(tie.get("pens_home", 0)),
					int(tie.get("pens_away", 0))])
	var promoted := str(note.get("promoted_club_id", ""))
	if promoted != "":
		out.append("SWAP  %s GOES UP · %s GOES DOWN" % [_club_name(promoted),
			_club_name(str(note.get("relegated_club_id", "")))])
	else:
		out.append("NO SWAP  %s STAYS UP" % _club_name(
			str(note.get("winner_club_id", ""))))
	return out


static func italy_lines(note: Dictionary) -> Array:
	var out: Array = [
		"12 CLUBS · ROUND 1 → QUARTER-FINALS → SEMI-FINALS → FINAL",
		"TWO LEGS · HIGHER SEED HOSTS RETURN · LEVEL AGGREGATE → HIGHER SEED · NO PENALTIES",
	]
	for raw_round in note.get("rounds", []):
		var round_row: Dictionary = raw_round
		for raw_tie in round_row.get("ties", []):
			out.append(tie_line(raw_tie))
	var winner := str(note.get("winner_club", ""))
	if winner != "":
		out.append("WINNER  %s UP" % winner)
	return out


static func tie_line(tie: Dictionary) -> String:
	var line := "%s  %s (%d) %d – %d %s (%d)" % [str(tie.get("label", "")),
		str(tie.get("home_name", "")), int(tie.get("home_position", 0)),
		int(tie.get("home_goals", 0)), int(tie.get("away_goals", 0)),
		str(tie.get("away_name", "")), int(tie.get("away_position", 0))]
	if str(tie.get("decided_by", "")) == JapanPlayoff.LEVEL:
		line += "  · LEVEL → HIGHER SEED %s THROUGH" % str(tie.get("winner_club", ""))
	return line


static func sweden_lines(note: Dictionary) -> Array:
	var out: Array = ["SUPERETTAN 3RD v 4TH → ALLSVENSKAN 14TH · TWO LEGS"]
	for raw_round in note.get("rounds", []):
		var round_row: Dictionary = raw_round
		for raw_tie in round_row.get("ties", []):
			var tie: Dictionary = raw_tie
			out.append("%s  %s v %s" % [str(round_row.get("name", "")),
				str(tie.get("home_name", "")), str(tie.get("away_name", ""))])
			out.append("AGG  %s  %d – %d  %s" % [str(tie.get("home_name", "")),
				int(tie.get("home_goals", 0)), int(tie.get("away_goals", 0)),
				str(tie.get("away_name", ""))])
			for raw_leg in tie.get("legs", []):
				var leg: Dictionary = raw_leg
				out.append("LEG %d  %s  %d – %d  %s" % [int(leg.get("leg", 0)),
					str(leg.get("home_name", "")), int(leg.get("home_goals", 0)),
					int(leg.get("away_goals", 0)), str(leg.get("away_name", ""))])
			if int(tie.get("pens_home", -1)) >= 0:
				out.append("PENALTIES  %d – %d" % [int(tie.get("pens_home", 0)),
					int(tie.get("pens_away", 0))])
			elif bool(tie.get("extra_time", false)):
				out.append("EXTRA TIME")
	var promoted := str(note.get("promoted_club_id", ""))
	if promoted != "":
		out.append("SWAP  %s GOES UP · %s GOES DOWN" % [_club_name(promoted),
			_club_name(str(note.get("relegated_club_id", "")))])
	else:
		out.append("NO SWAP  %s STAYS UP" % _club_name(
			str(note.get("winner_club_id", ""))))
	return out


static func cups_lines(summary: Dictionary) -> Array:
	var out: Array = []
	for cup in cups_of(summary):
		var row: Dictionary = cup
		var winner_name := str(row.get("winner_name", ""))
		if winner_name == "":
			winner_name = _club_name(str(row.get("winner", "")))
		var line := "%s  ·  %s" % [str(row.get("short", row.get("id", ""))),
			winner_name]
		var runner := str(row.get("runner_up_name", ""))
		if runner == "":
			runner = _club_name(str(row.get("runner_up", "")))
		if runner != "":
			line += "  beat  %s" % runner
		var score := "%d – %d" % [int(row.get("home_goals", 0)), int(row.get("away_goals", 0))]
		if int(row.get("pens_home", -1)) >= 0:
			score += "  (%d–%d PENS)" % [int(row.get("pens_home", 0)), int(row.get("pens_away", 0))]
		elif bool(row.get("extra_time", false)):
			score += "  AET"
		if int(row.get("prize", 0)) > 0:
			score += "  ·  " + MarketCurrency.format(int(row.get("prize", 0)))
		var winner_id := str(row.get("winner", ""))
		var winner := str(row.get("winner_name", ""))
		if winner == "":
			winner = _club_name(winner_id)
		out.append({"name": str(row.get("name", row.get("id", ""))),
			"short": str(row.get("short", row.get("id", ""))), "line": line,
			"score": score, "winner": winner, "winner_id": winner_id,
			"runner": _club_name(str(row.get("runner_up", ""))) if runner == "" else runner,
			"runner_id": str(row.get("runner_up", ""))})
	return out


static func _club_name(club_id: String) -> String:
	if club_id == "":
		return ""
	var found := PLRepository.shared().club_name(club_id)
	return (found if found != "" else club_id).to_upper()


static func club_row(section: Dictionary, club_id: String) -> Dictionary:
	for row in section.get("table", []):
		if str(row["club_id"]) == club_id:
			return row
	return {}
