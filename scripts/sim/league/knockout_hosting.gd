class_name KnockoutHosting
extends RefCounted


const ID_DRAW := "C-KO-05"
const ID_VENUE := "C-KO-06"
const ID_NEUTRAL := "C-KO-07"


static func scan() -> Array:
	var found: Array = []
	found.append_array(_draw_hosts())
	found.append_array(_neutral_venue())
	found.append_array(_neutral_edge())
	return found


static func _fresh_round(competition_id: String, round_id: String) -> Dictionary:
	var row := PLDatabase.row(
		"SELECT rules FROM competition WHERE id = ?;", [competition_id])
	if row.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(str(row.get("rules", "{}")))
	if not parsed is Dictionary:
		return {}
	for entry in (parsed as Dictionary).get("rounds", []):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == round_id:
			return entry as Dictionary
	return {}


static func _fresh_neutral(competition_id: String, round_id: String) -> bool:
	return str(_fresh_round(competition_id, round_id).get("host", "draw")) == "neutral"


static func _draw_hosts() -> Array:
	var found: Array = []
	for round_id in ["R1", "R2", "R3", "R4", "R5", "QF"]:
		var rule := _fresh_round("FAC", round_id)
		if rule.is_empty():
			continue
		if str(rule.get("host", "draw")) != "draw":
			found.append(_breach(ID_DRAW, "FA Cup %s hosts %s, not first-drawn home"
				% [round_id, str(rule.get("host", ""))]))
	for row in PLDatabase.rows(
			"SELECT * FROM cup_tie ORDER BY competition_id, round_id, tie_index;"):
		var cid := str(row.get("competition_id", ""))
		var round_id := str(row.get("round_id", ""))
		var rule := _fresh_round(cid, round_id)
		if rule.is_empty() or str(rule.get("host", "draw")) != "draw":
			continue
		var home := str(row.get("home_club_id", ""))
		var away := str(row.get("away_club_id", ""))
		var tier_home := LeagueCup.tier_of(home)
		var tier_away := LeagueCup.tier_of(away)
		if tier_home == tier_away:
			continue
		if str(CupHosting.host_order(cid, round_id, home, away)[0]) != home:
			found.append(_breach(ID_DRAW, "%s %s tie %d swapped the higher tier home"
				% [cid, round_id, int(row.get("tie_index", 0))]))
	return found


static func _neutral_venue() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT competition_id, round_id FROM cup_tie ORDER BY competition_id, round_id;"):
		var cid := str(row.get("competition_id", ""))
		var round_id := str(row.get("round_id", ""))
		if not _fresh_neutral(cid, round_id):
			continue
		if str(_fresh_round(cid, round_id).get("venue", "")) == "":
			found.append(_breach(ID_VENUE, "%s %s is neutral but names no venue"
				% [cid, round_id]))
	for row in PLDatabase.rows(
			"SELECT DISTINCT competition_id, stage FROM league_fixture WHERE stage <> '' ORDER BY id;"):
		var cid := str(row.get("competition_id", ""))
		var round_id := str(row.get("stage", ""))
		if not LeagueCup.is_cup(cid) or not _fresh_neutral(cid, round_id):
			continue
		if str(_fresh_round(cid, round_id).get("venue", "")) == "":
			found.append(_breach(ID_VENUE, "%s %s fixture round names no venue"
				% [cid, round_id]))
	return found


static func _neutral_edge() -> Array:
	var found: Array = []
	for round_row in PLDatabase.rows(
			"SELECT DISTINCT competition_id, round_id FROM cup_tie ORDER BY competition_id, round_id;"):
		var cid := str(round_row.get("competition_id", ""))
		var round_id := str(round_row.get("round_id", ""))
		if not _fresh_neutral(cid, round_id):
			continue
		var home_lambda := PoissonModel.HOME_XG * float(
			LeagueCupTie.neutral_factor("home"))
		var away_lambda := PoissonModel.AWAY_XG * float(
			LeagueCupTie.neutral_factor("away"))
		if absf(home_lambda - away_lambda) > 0.0001:
			found.append(_breach(ID_NEUTRAL, "%s %s still tilts %.3f-%.3f to the home side"
				% [cid, round_id, home_lambda, away_lambda]))
	return found


static func _breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}
