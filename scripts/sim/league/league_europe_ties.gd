class_name LeagueEuropeTies
extends RefCounted


static func qualifying(competition_id: String, interests: Array = []) -> Array:
	var out: Array = []
	var states := LeagueUefa.stage_states(competition_id)
	var drops := _drops_index(LeagueUefa.IDS)
	for rid in LeagueUefa.round_ids(competition_id):
		var round_id := str(rid)
		if round_id == LeagueUefa.LEAGUE_STAGE or LeagueEurope.KO_ROUNDS.has(round_id):
			continue
		if not bool((states.get(round_id, {}) as Dictionary).get("has", false)):
			continue
		var ties := rows(competition_id, round_id,
			_drop_map(competition_id, round_id, drops),
			_arrivals(competition_id, round_id, drops), interests)
		if ties.is_empty():
			continue
		var rule := LeagueUefa.round_rule(competition_id, round_id)
		out.append({"id": round_id, "title": LeagueEurope.round_title(competition_id, round_id),
			"date": str(rule.get("date", "")), "legs": int(rule.get("legs", 2)),
			"complete": bool((states.get(round_id, {}) as Dictionary).get("complete", false)),
			"ties": ties})
	return out


static func bracket(competition_id: String, interests: Array = []) -> Array:
	var out: Array = []
	var states := LeagueUefa.stage_states(competition_id)
	for round_id in LeagueEurope.KO_ROUNDS:
		if not bool((states.get(round_id, {}) as Dictionary).get("has", false)):
			continue
		var rule := LeagueUefa.round_rule(competition_id, round_id)
		out.append({"id": round_id, "title": LeagueEurope.round_title(competition_id, round_id),
			"date": str(rule.get("date", "")), "legs": int(rule.get("legs", 1)),
			"complete": bool((states.get(round_id, {}) as Dictionary).get("complete", false)),
			"ties": rows(competition_id, round_id, {}, {}, interests)})
	return out


static func rows(competition_id: String, round_id: String, drops: Dictionary,
		arrivals_by_club: Dictionary, interests: Array = []) -> Array:
	var followed := InterestSet.set_of(interests)
	var out: Array = []
	var ties := PLDatabase.rows(
			"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = ? ORDER BY tie_index;",
			[competition_id, round_id])
	var legs_of := _legs_map(competition_id, round_id, ties)
	for row in ties:
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var winner := str(row["winner_club_id"])
		var tie_index := int(row["tie_index"])
		var legs: Array = legs_of.get(tie_index, [])
		var played := winner != ""
		var home_goals := int(row["home_goals"])
		var away_goals := int(row["away_goals"])
		out.append({
			"index": tie_index, "home": home, "away": away,
			"home_name": LeagueUefa.club_name(home), "away_name": LeagueUefa.club_name(away),
			"home_goals": home_goals, "away_goals": away_goals, "winner": winner,
			"pens_home": int(row["pens_home"]), "pens_away": int(row["pens_away"]),
			"extra_time": int(row["extra_time"]) == 1, "played": played, "legs": legs,
			"fixture": open_leg(legs), "report_leg": last_played(legs),
			"watched": watched(legs),
			"followed": followed.has(home) or followed.has(away),
			"agg": agg(home, away, home_goals, away_goals, played),
			"drop": {} if not played or winner == "" else _one(drops, away if winner == home else home),
			"arrival": _arrival(arrivals_by_club, home, away),
		})
	return out


static func _one(drops: Dictionary, club_id: String) -> Dictionary:
	return (drops.get(club_id, {}) as Dictionary).duplicate()


static func _arrival(arrivals_by_club: Dictionary, home: String, away: String) -> Dictionary:
	for club_id in [home, away]:
		if arrivals_by_club.has(club_id):
			var row: Dictionary = (arrivals_by_club[club_id] as Dictionary).duplicate()
			row["club"] = club_id
			return row
	return {}


static func agg(home: String, away: String, home_goals: int, away_goals: int,
		played: bool) -> String:
	if not played:
		return "—"
	if home_goals == away_goals:
		return "%d–%d" % [home_goals, away_goals]
	return "%d–%d" % [home_goals, away_goals] if home_goals > away_goals \
		else "%d–%d" % [away_goals, home_goals]


static func legs(competition_id: String, round_id: String, tie_index: int) -> Array:
	return _legs_from(_leg_rows(competition_id, round_id, [tie_index]), competition_id,
		round_id, tie_index)


static func _legs_map(competition_id: String, round_id: String, ties: Array) -> Dictionary:
	var indices: Array = []
	for row in ties:
		indices.append(int((row as Dictionary).get("tie_index", 0)))
	var found := _leg_rows(competition_id, round_id, indices)
	var out := {}
	for raw in indices:
		var tie_index := int(raw)
		out[tie_index] = _legs_from(found, competition_id, round_id, tie_index)
	return out


static func _leg_rows(competition_id: String, round_id: String, indices: Array) -> Dictionary:
	var ids: Array = []
	for raw in indices:
		for leg in range(1, 3):
			ids.append("uefa-%s-%s-%02d-%d" % [competition_id, round_id, int(raw), leg])
	var found := {}
	if ids.is_empty():
		return found
	for row in PLDatabase.select_in("SELECT * FROM league_fixture WHERE", "id", ids):
		found[str(row["id"])] = row
	return found


static func _legs_from(found: Dictionary, competition_id: String, round_id: String,
		tie_index: int) -> Array:
	var out: Array = []
	for leg in range(1, 3):
		var fixture_id := "uefa-%s-%s-%02d-%d" % [competition_id, round_id, tie_index, leg]
		var row: Dictionary = found.get(fixture_id, {})
		if row.is_empty():
			continue
		out.append({"id": fixture_id, "home": str(row["home_club_id"]),
			"away": str(row["away_club_id"]), "home_goals": int(row["home_goals"]),
			"away_goals": int(row["away_goals"]), "played": str(row["status"]) == "played",
			"watched": int(row["watched"]), "leg": leg, "kickoff": str(row["kickoff"])})
	return out


static func open_leg(legs_in: Array) -> String:
	for leg in legs_in:
		if not bool((leg as Dictionary)["played"]):
			return str((leg as Dictionary)["id"])
	if legs_in.is_empty():
		return ""
	return str((legs_in[legs_in.size() - 1] as Dictionary)["id"])


static func last_played(legs_in: Array) -> String:
	var out := ""
	for leg in legs_in:
		if bool((leg as Dictionary)["played"]):
			out = str((leg as Dictionary)["id"])
	return out


static func watched(legs_in: Array) -> int:
	for leg in legs_in:
		if not bool((leg as Dictionary)["played"]):
			return int((leg as Dictionary).get("watched", 0))
	return 0


static func drop_map(competition_id: String, round_id: String) -> Dictionary:
	var index := _drops_index(LeagueUefa.IDS)
	var mapped := _drop_map(competition_id, round_id, index)
	var out := {}
	for club_id in mapped:
		var rule: Dictionary = mapped[club_id]
		out[str(club_id)] = rule.duplicate()
	return out


static func arrivals(competition_id: String, round_id: String) -> Dictionary:
	return _arrivals(competition_id, round_id, _drops_index(LeagueUefa.IDS))


static func _drops_index(sources: Array) -> Dictionary:
	var losers := LeagueContinentalDrops.losers_by_round(sources)
	var out := {}
	for raw in sources:
		var source := str(raw)
		var by_round := {}
		for rid in LeagueUefa.round_ids(source):
			var round_id := str(rid)
			var rules := LeagueUefa.drops(source, round_id)
			if rules.is_empty():
				continue
			var out_goers: Array = (losers.get(source, {}) as Dictionary).get(
				round_id, [])
			var map := {}
			var at := 0
			for rule in rules:
				for i in range(int((rule as Dictionary).get("count", 0))):
					if at >= out_goers.size():
						break
					map[str(out_goers[at])] = (rule as Dictionary).duplicate()
					at += 1
			if not map.is_empty():
				by_round[round_id] = map
		out[source] = by_round
	return out


static func _drop_map(competition_id: String, round_id: String, index: Dictionary) -> Dictionary:
	return ((index.get(competition_id, {}) as Dictionary).get(round_id, {}) as Dictionary)


static func _arrivals(competition_id: String, round_id: String, index: Dictionary) -> Dictionary:
	var out := {}
	for source in LeagueUefa.IDS:
		var by_round: Dictionary = index.get(str(source), {})
		for rid in LeagueUefa.round_ids(str(source)):
			var drops: Dictionary = by_round.get(str(rid), {})
			for club_id in drops:
				var rule: Dictionary = drops[club_id]
				if str(rule.get("to", "")) != competition_id:
					continue
				if str(rule.get("round", "")) != round_id:
					continue
				out[str(club_id)] = {"competition": str(source), "round": str(rid)}
	return out


static func drop_label(rule: Dictionary) -> String:
	if rule.is_empty():
		return ""
	return "↓ %s %s" % [str(rule.get("to", "")), LeagueEurope.badge(str(rule.get("round", "")))]


static func arrival_label(arrival: Dictionary) -> String:
	if arrival.is_empty():
		return ""
	return "← %s %s" % [str(arrival.get("competition", "")),
		LeagueEurope.badge(str(arrival.get("round", "")))]
