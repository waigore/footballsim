class_name KoreaPodiumLines
extends RefCounted


static func lines(note: Dictionary, playoff: Dictionary) -> Array:
	var out: Array = []
	for raw_round in note.get("rounds", []):
		var round: Dictionary = raw_round
		var cross := str(round.get("name", "")) == "PROMOTION-RELEGATION"
		out.append(cross_header(playoff.get("cross_tier", {})) if cross
			else ladder_header(playoff.get("ladder", {})))
		for raw_tie in round.get("ties", []):
			out.append(cross_line(raw_tie) if cross else LeaguePodiumModel.tie_line(raw_tie))
	return out


static func ladder_header(ladder: Dictionary) -> String:
	var legs := int(ladder.get("legs", 1))
	return "PLAY-OFFS · %s AT THE HIGHER SEED · LEVEL AFTER 90' → HIGHER SEED " % (
		"ONE LEG" if legs == 1 else "%d LEGS" % legs) + "· NO EXTRA TIME OR PENALTIES"


static func cross_header(cross: Dictionary) -> String:
	var parts: Array = ["PROMOTION-RELEGATION", "%d LEGS" % int(cross.get("legs", 2)),
		"AWAY GOALS COUNT" if bool(cross.get("away_goals", false)) else "NO AWAY GOALS"]
	if bool(cross.get("extra_time", false)):
		parts.append("EXTRA TIME THEN PENALTIES" if bool(cross.get("penalties", false))
			else "EXTRA TIME")
	if int(cross.get("foreign_cap", 0)) > 0:
		parts.append("FOREIGN CAP %d BOTH SIDES" % int(cross.get("foreign_cap", 0)))
	return " · ".join(parts)


static func cross_line(tie: Dictionary) -> String:
	var home_top := str(tie.get("home", "")) == str(tie.get("top_club_id", tie.get("home", "")))
	var line := "%s  %s (%s %d) %d – %d %s (%s %d) AGG" % [str(tie.get("label", "")),
		str(tie.get("home_name", "")), "K1" if home_top else "K2",
		int(tie.get("home_position", 0)), int(tie.get("home_goals", 0)),
		int(tie.get("away_goals", 0)), str(tie.get("away_name", "")),
		"K2" if home_top else "K1", int(tie.get("away_position", 0))]
	if int(tie.get("pens_home", -1)) >= 0:
		line += " (%d–%d PENS)" % [int(tie.get("pens_home", 0)), int(tie.get("pens_away", 0))]
	elif bool(tie.get("extra_time", false)):
		line += " AET"
	var winner := str(tie.get("winner_club", ""))
	if winner == "":
		return line
	var stays := str(tie.get("winner_club_id", "")) == str(tie.get("top_club_id", ""))
	return line + "  · %s %s" % [winner.to_upper(), "STAYS UP" if stays else "GOES UP"]
