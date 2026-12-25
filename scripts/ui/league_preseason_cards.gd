class_name LeaguePreseasonCards
extends RefCounted


const KNOCKOUT := "knockout"
const TABLE := "table"


static func preseason(season: LeagueSeason) -> Array:
	var out: Array = []
	if season == null or season.save == null:
		return out
	var grouped := FriendliesQuery.fixtures_by_tournament()
	var ids: Array = grouped.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		return sort_key(a) < sort_key(b))
	for raw in ids:
		var cid := str(raw)
		var card := _card(cid, grouped[cid])
		if not card.is_empty():
			out.append(card)
	return out


static func _card(cid: String, fixtures: Array) -> Dictionary:
	var comp := PLRepository.shared().competition(cid)
	if comp.is_empty():
		return {}
	var rules := Friendlies.rules(cid)
	var shape := KNOCKOUT if str(rules.get("shape", "")) == KNOCKOUT else TABLE
	var won := _winner(cid, shape, rules, fixtures)
	var next := _next_fixture(fixtures)
	var hint := "TAP TO READ THE BRACKET" if shape == KNOCKOUT \
		else "TAP TO READ THE STANDINGS"
	return {
		"id": cid, "name": str(comp.get("short_name", comp.get("name", cid))),
		"full": "Pre-season friendly", "complete": bool(won["complete"]),
		"pending_draw": false,
		"stage_name": _stage(cid, shape, rules, fixtures, bool(won["complete"]),
			str(next.get("stage", ""))),
		"next_date": str(next.get("kickoff", "")),
		"clubs": clubs(fixtures, rules), "winner": str(won["winner"]),
		"winner_id": str(won["winner_id"]), "hint": hint,
	}


static func _winner(cid: String, shape: String, rules: Dictionary,
		fixtures: Array) -> Dictionary:
	var complete := not fixtures.is_empty() and _pending(fixtures).is_empty()
	if shape == KNOCKOUT:
		var final_row := _final_fixture(rules, fixtures)
		var winner_id := str(final_row.get("tie_winner", ""))
		if not complete or winner_id == "":
			return {"complete": false, "winner_id": "", "winner": ""}
		return {"complete": true, "winner_id": winner_id,
			"winner": _fixture_club_name(final_row, winner_id)}
	var rows := FriendlyCupTable.from_fixtures(Friendlies.format(cid), fixtures)
	if not complete or rows.is_empty():
		return {"complete": false, "winner_id": "", "winner": ""}
	var top: Dictionary = rows[0]
	return {"complete": true, "winner_id": str(top.get("club_id", "")),
		"winner": str(top.get("club_name", ""))}


static func _final_fixture(rules: Dictionary, fixtures: Array) -> Dictionary:
	var rounds: Array = rules.get("rounds", [])
	for i in range(rounds.size() - 1, -1, -1):
		var row: Dictionary = rounds[i]
		var rid := str(row.get("id", ""))
		if rid == "TP":
			continue
		for raw in fixtures:
			var fx: Dictionary = raw
			if str(fx.get("stage", "")) == rid:
				return fx
	return {}


static func _fixture_club_name(fx: Dictionary, club_id: String) -> String:
	if club_id == str(fx.get("home_club_id", "")):
		return str(fx.get("home_name", ""))
	if club_id == str(fx.get("away_club_id", "")):
		return str(fx.get("away_name", ""))
	return ""


static func _next_fixture(fixtures: Array) -> Dictionary:
	for raw in fixtures:
		var fx: Dictionary = raw
		if str(fx.get("status", "")) == "played":
			continue
		return fx
	return {}


static func _pending(fixtures: Array) -> Array:
	var out: Array = []
	for raw in fixtures:
		if str((raw as Dictionary).get("status", "")) != "played":
			out.append(raw)
	return out


static func _stage(cid: String, shape: String, rules: Dictionary, fixtures: Array,
		complete: bool, next_stage: String) -> String:
	if complete:
		return "COMPLETE"
	if shape == KNOCKOUT:
		var label := LeagueCupView.stage_name(cid, _knockout_stage(rules, fixtures))
		if label != "":
			return label
	if next_stage != "":
		var name := Friendlies.round_name(cid, next_stage)
		if name != "":
			return name.to_upper()
	return "PRE-SEASON"


static func _knockout_stage(rules: Dictionary, fixtures: Array) -> String:
	var open := ""
	for raw in rules.get("rounds", []):
		var row: Dictionary = raw
		var rid := str(row.get("id", ""))
		var played := 0
		var count := 0
		for raw_fx in fixtures:
			var fx: Dictionary = raw_fx
			if str(fx.get("stage", "")) != rid:
				continue
			count += 1
			if str(fx.get("status", "")) == "played":
				played += 1
		if count == 0:
			return open if open != "" else rid
		if played < count:
			return rid
		open = rid
	return open


static func clubs(fixtures: Array, rules: Dictionary) -> int:
	var seen := {}
	for raw in fixtures:
		var fx: Dictionary = raw
		seen[str(fx.get("home_club_id", ""))] = true
		seen[str(fx.get("away_club_id", ""))] = true
	seen.erase("")
	if not seen.is_empty():
		return seen.size()
	return int(rules.get("teams", 0))


static func sort_key(cid: String) -> String:
	if cid == Friendlies.TOUR_AUDI:
		return "0"
	if cid == Friendlies.TOUR_EMIRATES:
		return "1"
	if cid == Friendlies.TOUR_ICC:
		return "2"
	var comp := PLRepository.shared().competition(cid)
	return "3" + str(comp.get("name", cid)).to_lower()
