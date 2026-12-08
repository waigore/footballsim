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


static func cups_lines(summary: Dictionary) -> Array:
	var out: Array = []
	for cup in cups_of(summary):
		var row: Dictionary = cup
		var line := "%s  ·  %s" % [str(row.get("short", row.get("id", ""))),
			str(row.get("winner_name", row.get("winner", "")))]
		var runner := str(row.get("runner_up_name", row.get("runner_up", "")))
		if runner != "":
			line += "  beat  %s" % runner
		var score := "%d – %d" % [int(row.get("home_goals", 0)), int(row.get("away_goals", 0))]
		if int(row.get("pens_home", -1)) >= 0:
			score += "  (%d–%d PENS)" % [int(row.get("pens_home", 0)), int(row.get("pens_away", 0))]
		elif bool(row.get("extra_time", false)):
			score += "  AET"
		if int(row.get("prize", 0)) > 0:
			score += "  ·  " + MarketCurrency.format(int(row.get("prize", 0)))
		out.append({"name": str(row.get("name", row.get("id", ""))),
			"short": str(row.get("short", row.get("id", ""))), "line": line,
			"score": score, "winner": str(row.get("winner_name", row.get("winner", ""))),
			"winner_id": str(row.get("winner", "")),
			"runner": runner, "runner_id": str(row.get("runner_up", ""))})
	return out


static func club_row(section: Dictionary, club_id: String) -> Dictionary:
	for row in section.get("table", []):
		if str(row["club_id"]) == club_id:
			return row
	return {}
