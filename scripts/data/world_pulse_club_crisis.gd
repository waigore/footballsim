class_name WorldPulseClubCrisis
extends RefCounted


static func arcs(ctx: Dictionary) -> Array:
	var out: Array = []
	for raw in ctx["club_ids"]:
		var club_id := str(raw)
		var arc := _crisis_arc(ctx, club_id)
		if not arc.is_empty():
			out.append(arc)
	return out


static func _crisis_arc(ctx: Dictionary, club_id: String) -> Dictionary:
	var club: Dictionary = (ctx["clubs"] as Dictionary).get(club_id, {})
	var penalties: Array = (ctx.get("penalties_by_club", {}) as Dictionary).get(club_id, [])
	var in_arrears := int(club.get("in_arrears", 0)) != 0
	var ffp := str(club.get("ffp_state", ""))
	if penalties.is_empty() and ffp != "breach" and not in_arrears:
		return {}
	var info := WorldPulseClubs._club_info(ctx, club_id)
	var beats := _crisis_beats(ctx, club, club_id, penalties, in_arrears, ffp)
	if beats.is_empty():
		return {}
	var carried := WorldPulseBeats.carry(beats)
	var severity := "ffp_arrears"
	var urgency := "high"
	var rank := 3
	var tone := "gold"
	if not penalties.is_empty():
		severity = "ffp_points_deduction"
		urgency = "critical"
		rank = 5
		tone = "danger"
	elif ffp == "breach":
		severity = "ffp_embargo"
		urgency = "critical"
		rank = 4
		tone = "danger"
	var arc := WorldPulseClubs._shell(ctx, info, "club", "clubs", severity, urgency, rank, tone, carried)
	arc["headline"] = _crisis_headline(str(club.get("name", club_id)), severity)
	arc["subline"] = _crisis_subline(info, penalties, in_arrears, ffp)
	arc["arc_key"] = "club|%s|%s" % [severity, club_id]
	return arc


static func _crisis_beats(ctx: Dictionary, club: Dictionary, club_id: String,
		penalties: Array, in_arrears: bool, ffp: String) -> Array:
	var beats: Array = []
	var season := int(ctx["season"])
	for raw in penalties:
		var row: Dictionary = raw
		beats.append({
			"date": str(row.get("booked_on", "")), "kind": "penalty",
			"text": WorldPulseCopy.penalty_text(int(row.get("points", 0)),
				int(row.get("applied", 0)), str(row.get("reason", ""))),
			"source": "season_penalty",
			"ref": "%s|%s|%d" % [club_id, str(row.get("competition_id", "")), season],
			"points": int(row.get("points", 0)),
		})
	var updated := str(club.get("finance_updated_on", ""))
	var finance_season := int(club.get("finance_season", -1))
	if updated != "" and (finance_season == season or finance_season < 0):
		if ffp == "breach":
			beats.append({"date": updated, "kind": "embargo",
				"text": "FFP transfer embargo active", "source": "club_finance",
				"ref": club_id})
		if in_arrears:
			beats.append({"date": updated, "kind": "arrears",
				"text": "Cash in arrears", "source": "club_finance", "ref": club_id})
	beats.sort_custom(func(left, right):
		var a: Dictionary = left
		var b: Dictionary = right
		if str(a.get("date", "")) != str(b.get("date", "")):
			return str(a.get("date", "")) < str(b.get("date", ""))
		return str(a.get("text", "")) < str(b.get("text", "")))
	return beats


static func _crisis_headline(club_name: String, severity: String) -> String:
	var name := club_name.to_upper()
	match severity:
		"ffp_points_deduction":
			return "%s HIT WITH FFP DEDUCTION" % name
		"ffp_embargo":
			return "%s HIT WITH FFP EMBARGO" % name
	return "%s IN FINANCIAL ARREARS" % name


static func _crisis_subline(info: Dictionary, penalties: Array, in_arrears: bool,
		ffp: String) -> String:
	var parts: Array = []
	var position := int(info.get("position", 0))
	if position > 0:
		parts.append(WorldPulseCopy.ordinal(position).to_lower())
	var total := 0
	for raw in penalties:
		total += int((raw as Dictionary).get("points", 0))
	if ffp == "breach":
		parts.append("embargo active")
	if in_arrears:
		parts.append("arrears")
	if total > 0:
		parts.append("-%d pts" % total)
	return " · ".join(PackedStringArray(parts))


