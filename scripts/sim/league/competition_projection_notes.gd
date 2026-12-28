class_name CompetitionProjectionNotes
extends RefCounted


static func notes(competition_id: String, rules: Dictionary) -> Array:
	var out: Array = CompetitionProjectionKorea.rule_notes(competition_id, rules)
	out.append_array(_format(rules))
	out.append_array(_turkey(competition_id, rules))
	out.append_array(_norway(competition_id, rules))
	out.append_array(_sweden(competition_id, rules))
	out.append_array(_poland(competition_id, rules))
	out.append_array(_scotland(competition_id, rules))
	out.append_array(CompetitionProjectionJapan.rule_notes(competition_id, rules))
	out.append_array(_calendar(rules))
	out.append_array(_denmark(competition_id))
	out.append_array(SwissProjection.rule_notes(competition_id, rules))
	out.append_array(IsraeliProjection.rule_notes(competition_id, rules))
	out.append_array(_italy(competition_id, rules))
	out.append_array(_bottom_tier(competition_id))
	return out


static func _format(rules: Dictionary) -> Array:
	var out: Array = []
	if int(rules.get("promotion_skip_gap", 0)) > 0:
		out.append("SERIE B · A %d-POINT GAP SKIPS THE PLAY-OFFS"
			% int(rules["promotion_skip_gap"]))
	if str(rules.get("period_rounds", "")) != "":
		out.append("EERSTE DIVISIE · FOUR PERIOD TITLES SETTLE THE PLAY-OFF FIELD")
	if int(rules.get("promedio_years", 0)) > 0:
		out.append("PRIMERA DIVISIÓN · ANNUAL TABLE PLUS %d-YEAR PROMEDIO"
			% int(rules["promedio_years"]))
	if int(rules.get("groups", 1)) > 1:
		out.append("GROUPED TIER · WHAT-IF MOVES THE CLUB INSIDE ITS OWN GROUP")
	if int(rules.get("permanence_places", 0)) > 0:
		out.append("LL4 · 13TH-PLACED CLUBS INTO A FIVE-GROUP PERMANENCE PLAY-OUT")
	return out


static func _turkey(competition_id: String, rules: Dictionary) -> Array:
	if LeagueTiers.country_of(competition_id) != "Turkey":
		return []
	var out: Array = ["TFF ART. 9 HEAD-TO-HEAD · NO DECIDER MATCH"]
	if str(rules.get("playoff_format", "")) == TurkeyPlayoff.FORMAT:
		out.append("1. LIG · 3RD–7TH LADDER · FINAL AT ATATÜRK OLYMPIC STADIUM")
	return out


static func _norway(competition_id: String, rules: Dictionary) -> Array:
	if LeagueTiers.country_of(competition_id) != "Norway":
		return []
	var out: Array = [
		"NFF · GOAL DIFFERENCE AND GOALS FOR BEFORE HEAD-TO-HEAD",
		"CALENDAR-YEAR SEASON · MARCH TO NOVEMBER · ROLLS IN DECEMBER",
	]
	if str(rules.get("playoff_format", "")) == LeagueLadderPlayoff.NORWAY:
		out.append("OBOS-LIGAEN · 3RD–6TH STEP LADDER (5V6 → 4TH → 3RD) "
			+ "· WINNER MEETS ELITESERIEN 14TH OVER TWO LEGS")
	return out


static func _sweden(competition_id: String, rules: Dictionary) -> Array:
	if LeagueTiers.country_of(competition_id) != "Sweden":
		return []
	var out: Array = [
		"SVFF · GOAL DIFFERENCE AND GOALS FOR BEFORE HEAD-TO-HEAD",
		"CALENDAR-YEAR SEASON · APRIL TO NOVEMBER · ROLLS IN DECEMBER",
		"SVFF HEMMAFOSTRADE · MATCHDAY SQUAD MIN 50% HOMEGROWN "
			+ "· MAX 9 NON-HOMEGROWN",
	]
	if competition_id == "ASV":
		out.append("ALLSVENSKAN 14TH PLAYS THE SUPERETTAN PLAY-OFF WINNER OVER TWO LEGS")
	if str(rules.get("playoff_format", "")) == LeagueLadderPlayoff.SWEDEN:
		out.append("SUPERETTAN · 3RD V 4TH PRELIMINARY → ALLSVENSKAN 14TH FINAL "
			+ "· BOTH TWO-LEGGED")
	return out


static func _poland(competition_id: String, rules: Dictionary) -> Array:
	if LeagueTiers.country_of(competition_id) != "Poland":
		return []
	var out: Array = ["PZPN HEAD-TO-HEAD · NO DECIDER MATCH"]
	if str(rules.get("playoff_format", "")) == PolishPlayoff.FORMAT:
		out.append("I LIGA · 3RD–6TH SINGLE-LEG PLAY-OFFS · HIGHER SEED HOSTS")
	return out


static func _scotland(competition_id: String, rules: Dictionary) -> Array:
	if LeagueTiers.country_of(competition_id) != "Scotland":
		return []
	var out: Array = []
	if str(rules.get("playoff_format", "")) == LeagueLadderPlayoff.SCOTTISH:
		out.append("SPFL PLAY-OFF LADDER · 2ND–4TH · FINAL VS PREMIERSHIP 11TH")
	if competition_id in ["SCH", "SL1", "SL2"]:
		out.append("SPFL LOWER PLAY-OFF · UPPER 9TH v LOWER 2ND–4TH · TWO LEGS")
		out.append("SPFL LOWER PLAY-OFF · LOWER WINNER SWAPS WITH UPPER 9TH")
	if competition_id == "SL2":
		out.append("SPFL LEAGUE TWO · CLOSED FLOOR OF 1")
	return out


static func _calendar(rules: Dictionary) -> Array:
	var out: Array = []
	var gap := FixtureBreak.span(rules)
	if not gap.is_empty():
		out.append("WINTER BREAK · %s – %s · NO LEAGUE FIXTURES" % [
			FixtureCalendar.day_label(str(gap[0])), FixtureCalendar.day_label(str(gap[1]))])
	if bool(rules.get("closed", false)):
		out.append("CLOSED LEAGUE · NO PROMOTION OR RELEGATION")
	return out


static func _denmark(competition_id: String) -> Array:
	if LeagueTiers.country_of(competition_id) != "Denmark":
		return []
	return ["6/6 FULL-POINTS SPLIT AFTER M22"]


static func _italy(competition_id: String, rules: Dictionary) -> Array:
	if LeagueTiers.country_of(competition_id) != "Italy":
		return []
	var out: Array = []
	if competition_id == "SC3":
		if LeagueItalyLadder.format(rules):
			out.append("SERIE C · 12-CLUB PLAY-OFF · SEEDS 1–4 BYE TO QUARTER-FINALS")
		out.append("SERIE C · 16TH V 19TH AND 17TH V 18TH PLAY-OUTS · TWO LEGS")
		out.append("U23 SIDES · NEVER SERIE A · NEVER THEIR PARENT'S TIER")
	if competition_id == "SD":
		out.append("SERIE D · 9 GROUP WINNERS UP · CLOSED FLOOR OF 2")
		out.append("U23 SIDES · NEVER SERIE A · NEVER THEIR PARENT'S TIER")
	return out


static func _bottom_tier(competition_id: String) -> Array:
	var below := LeagueTiers.below(competition_id)
	if below == "":
		return []
	if LeagueTiers.country_of(competition_id) == "Denmark":
		return ["2 RELEGATED TO %s" % below]
	return ["RELEGATION HANDS THE BOTTOM PLACES TO %s" % below]
