class_name LeagueFriendlyView
extends RefCounted


const KNOCKOUT := "knockout"
const TABLE := "table"


static func build(season: LeagueSeason, competition_id: String, touch: bool = false) -> Dictionary:
	var cid := competition_id
	var out := {
		"id": cid, "name": _short(cid), "full": _long(cid), "shape": "",
		"format_label": "", "caption": "", "host_line": "", "scoring_note": "",
		"winner": "", "winner_id": "", "complete": false, "clubs": 0,
		"next_date": "", "next_stage": "", "rounds": [], "table": [],
		"interests": [], "inactive": true, "touch": touch,
	}
	if season == null or season.save == null or not FriendliesQuery.is_tournament(cid):
		return out
	var comp := PLRepository.shared().competition(cid)
	if comp.is_empty():
		return out
	var rules := Friendlies.rules(cid)
	var shape := KNOCKOUT if str(rules.get("shape", "")) == KNOCKOUT else TABLE
	var fixtures := _fixtures(cid)
	var interest: Array = season.record.interest.interests() if season.record != null else []
	var rounds := _knockout_rounds(cid, fixtures, interest) if shape == KNOCKOUT \
		else _table_rounds(cid, rules, fixtures, interest)
	var rows := FriendlyCupTable.table(cid) if shape == TABLE else []
	var won := _winner(cid, shape, fixtures, rows, rounds)
	var clubs := _clubs(fixtures, rules)
	var format_label := "KNOCKOUT" if shape == KNOCKOUT else "MINI-TABLE"
	var next_date := ""
	var next_stage := ""
	for fx in fixtures:
		if str((fx as Dictionary).get("status", "")) != "played":
			next_date = str((fx as Dictionary).get("kickoff", ""))
			next_stage = str((fx as Dictionary).get("stage", ""))
			break
	out["name"] = str(comp.get("short_name", comp.get("name", cid)))
	out["full"] = str(comp.get("name", cid))
	out["shape"] = shape
	out["format_label"] = format_label
	out["caption"] = "%s  ·  %d CLUBS" % [format_label, clubs]
	out["host_line"] = _host_line(rules, fixtures)
	out["scoring_note"] = _scoring_note(rules, shape)
	out["winner"] = str(won["winner"])
	out["winner_id"] = str(won["winner_id"])
	out["complete"] = bool(won["complete"])
	out["clubs"] = clubs
	out["next_date"] = next_date
	out["next_stage"] = next_stage
	out["rounds"] = rounds
	out["table"] = rows
	out["interests"] = interest
	out["inactive"] = false
	return out


static func tournament_ids() -> Array:
	var out: Array = []
	for raw in Friendlies.competition_ids():
		var cid := str(raw)
		if not FriendliesQuery.is_tournament(cid) or not _has_fixture(cid):
			continue
		out.append(cid)
	out.sort_custom(func(a: String, b: String) -> bool:
		return _sort_key(a) < _sort_key(b))
	return out


static func preseason(season: LeagueSeason) -> Array:
	var out: Array = []
	if season == null or season.save == null:
		return out
	for cid in tournament_ids():
		var view := build(season, str(cid), false)
		if bool(view.get("inactive", true)):
			continue
		out.append(_card(view))
	return out


static func _card(view: Dictionary) -> Dictionary:
	var cid := str(view.get("id", ""))
	var hint := "TAP TO READ THE BRACKET" if str(view.get("shape", "")) == KNOCKOUT \
		else "TAP TO READ THE STANDINGS"
	return {
		"id": cid, "name": str(view.get("name", "")), "full": "Pre-season friendly",
		"complete": bool(view.get("complete", false)), "pending_draw": false,
		"stage_name": _card_stage(view), "next_date": str(view.get("next_date", "")),
		"clubs": int(view.get("clubs", 0)), "winner": str(view.get("winner", "")),
		"winner_id": str(view.get("winner_id", "")), "hint": hint,
	}


static func _card_stage(view: Dictionary) -> String:
	var cid := str(view.get("id", ""))
	if bool(view.get("complete", false)):
		return "COMPLETE"
	if str(view.get("shape", "")) == KNOCKOUT:
		var label := LeagueCupView.stage_name(cid, LeagueCupState.stage(cid))
		if label != "":
			return label
	var stage := str(view.get("next_stage", ""))
	if stage != "":
		var name := Friendlies.round_name(cid, stage)
		if name != "":
			return name.to_upper()
	return "PRE-SEASON"


static func _winner(cid: String, shape: String, fixtures: Array, rows: Array,
		rounds: Array) -> Dictionary:
	var complete := not fixtures.is_empty() and _pending(fixtures).is_empty()
	if shape == KNOCKOUT:
		var winner_id := _knockout_winner(rounds)
		if not complete or winner_id == "":
			return {"complete": false, "winner_id": "", "winner": ""}
		return {"complete": true, "winner_id": winner_id,
			"winner": LeagueCup.name_of(winner_id)}
	if not complete or rows.is_empty():
		return {"complete": false, "winner_id": "", "winner": ""}
	var top: Dictionary = rows[0]
	return {"complete": true, "winner_id": str(top.get("club_id", "")),
		"winner": str(top.get("club_name", ""))}


static func _knockout_winner(rounds: Array) -> String:
	for i in range(rounds.size() - 1, -1, -1):
		var row: Dictionary = rounds[i]
		if str(row.get("id", "")) == "TP":
			continue
		var ties: Array = row.get("ties", [])
		if ties.is_empty():
			return ""
		return str((ties[0] as Dictionary).get("winner", ""))
	return ""


static func _fixtures(cid: String) -> Array:
	return FriendliesQuery.tournament_fixtures(cid)


static func _pending(fixtures: Array) -> Array:
	var out: Array = []
	for fx in fixtures:
		if str((fx as Dictionary).get("status", "")) != "played":
			out.append(fx)
	return out


static func _knockout_rounds(cid: String, fixtures: Array, interest: Array) -> Array:
	var out: Array = []
	var by_id := {}
	for raw in fixtures:
		var fx: Dictionary = raw
		by_id[str(fx.get("id", ""))] = fx
	for raw in LeagueCupState.bracket(cid):
		var row: Dictionary = raw
		var rid := str(row.get("id", ""))
		var slots := LeagueCupState.fixture_slots(cid, rid)
		var ties: Array = []
		var raw_ties: Array = row.get("ties", [])
		for i in range(raw_ties.size()):
			var tie: Dictionary = raw_ties[i]
			var slot: Dictionary = slots.get(i, {})
			var played_fx := str(slot.get("played", ""))
			var fx: Dictionary = by_id.get(played_fx, {})
			var venue := str(tie.get("venue", ""))
			if venue == "" and not fx.is_empty():
				venue = str(fx.get("venue", ""))
			var played := bool(tie.get("played", false)) and played_fx != ""
			var home := str(tie.get("home", ""))
			var away := str(tie.get("away", ""))
			ties.append({
				"home": home, "away": away,
				"home_name": str(tie.get("home_name", "")),
				"away_name": str(tie.get("away_name", "")),
				"home_goals": int(tie.get("home_goals", 0)),
				"away_goals": int(tie.get("away_goals", 0)),
				"winner": str(tie.get("winner", "")),
				"pens_home": int(tie.get("pens_home", -1)),
				"pens_away": int(tie.get("pens_away", -1)),
				"extra_time": bool(tie.get("extra_time", false)),
				"venue": venue, "played": played,
				"played_fixture": played_fx if played else "",
				"legs": int(row.get("legs", 1)),
				"followed": interest.has(home) or interest.has(away),
			})
		out.append({
			"id": rid, "name": str(row.get("name", rid)).to_upper(),
			"date": str(row.get("date", "")), "count": ties.size(),
			"complete": bool(row.get("complete", false)), "selected": true, "ties": ties,
		})
	return out


static func _table_rounds(cid: String, rules: Dictionary, fixtures: Array,
		interest: Array) -> Array:
	var out: Array = []
	var seen := {}
	for raw in rules.get("rounds", []):
		var rule: Dictionary = raw
		var rid := str(rule.get("id", ""))
		if rid == "" or seen.has(rid):
			continue
		seen[rid] = true
		out.append(_fixture_round(cid, rid, str(rule.get("name", rid)),
			str(rule.get("date", "")), fixtures, interest))
	for raw in fixtures:
		var rid := str((raw as Dictionary).get("stage", ""))
		if rid == "" or seen.has(rid):
			continue
		seen[rid] = true
		out.append(_fixture_round(cid, rid, Friendlies.round_name(cid, rid), "",
			fixtures, interest))
	return out


static func _fixture_round(cid: String, rid: String, name: String, date: String,
		fixtures: Array, interest: Array) -> Dictionary:
	var ties: Array = []
	var round_date := date
	var complete := true
	for raw in fixtures:
		var fx: Dictionary = raw
		if str(fx.get("stage", "")) != rid:
			continue
		if round_date == "":
			round_date = str(fx.get("kickoff", ""))
		var played := str(fx.get("status", "")) == "played"
		if not played:
			complete = false
		var home := str(fx.get("home_club_id", ""))
		var away := str(fx.get("away_club_id", ""))
		ties.append({
			"home": home, "away": away,
			"home_name": str(fx.get("home_name", "")),
			"away_name": str(fx.get("away_name", "")),
			"home_goals": int(fx.get("home_goals", 0)),
			"away_goals": int(fx.get("away_goals", 0)),
			"winner": "", "pens_home": int(fx.get("pens_home", -1)),
			"pens_away": int(fx.get("pens_away", -1)),
			"extra_time": int(fx.get("extra_time", 0)) == 1,
			"venue": str(fx.get("venue", "")), "played": played,
			"played_fixture": str(fx.get("id", "")) if played else "",
			"legs": 1, "followed": interest.has(home) or interest.has(away),
		})
	var label := name if name != "" else Friendlies.round_name(cid, rid)
	if label == "":
		label = rid
	return {"id": rid, "name": label.to_upper(), "date": round_date,
		"count": ties.size(), "complete": complete and not ties.is_empty(),
		"selected": true, "ties": ties}


static func _host_line(rules: Dictionary, fixtures: Array) -> String:
	var host_id := str(rules.get("host_club_id", ""))
	var venue := str(rules.get("host_venue", ""))
	if venue == "":
		for raw in rules.get("rounds", []):
			var rule_venue := str((raw as Dictionary).get("venue", ""))
			if rule_venue != "":
				venue = rule_venue
				break
	if host_id != "":
		var host := LeagueCup.name_of(host_id).to_upper()
		if venue != "":
			return "HOST  %s  ·  %s" % [host, venue.to_upper()]
		return "HOST  %s" % host
	var venues: Array = []
	for raw in fixtures:
		var found := str((raw as Dictionary).get("venue", ""))
		if found != "" and not venues.has(found):
			venues.append(found)
	if venues.is_empty():
		return ""
	var shown: Array = []
	for i in range(mini(venues.size(), 3)):
		shown.append(str(venues[i]).to_upper())
	return "VENUES  " + "  ·  ".join(PackedStringArray(shown))


static func _scoring_note(rules: Dictionary, shape: String) -> String:
	if shape != TABLE:
		return ""
	var format := str(rules.get("format", ""))
	if format == Friendlies.FORMAT_EMIRATES:
		return "SCORING  WIN 3 · DRAW 1 · +1 POINT PER GOAL"
	if format == Friendlies.FORMAT_ICC:
		return "SCORING  WIN 3 · SHOOTOUT WIN 2 · SHOOTOUT LOSS 1"
	var scoring: Variant = rules.get("scoring", {})
	if not scoring is Dictionary or (scoring as Dictionary).is_empty():
		return ""
	return "SCORING  WIN %d · DRAW %d · +1 POINT PER GOAL" % [
		int((scoring as Dictionary).get("win", 3)),
		int((scoring as Dictionary).get("draw", 1))]


static func _clubs(fixtures: Array, rules: Dictionary) -> int:
	var seen := {}
	for raw in fixtures:
		var fx: Dictionary = raw
		seen[str(fx.get("home_club_id", ""))] = true
		seen[str(fx.get("away_club_id", ""))] = true
	seen.erase("")
	if not seen.is_empty():
		return seen.size()
	return int(rules.get("teams", 0))


static func _sort_key(cid: String) -> String:
	if cid == Friendlies.TOUR_AUDI:
		return "0"
	if cid == Friendlies.TOUR_EMIRATES:
		return "1"
	if cid == Friendlies.TOUR_ICC:
		return "2"
	return "3" + _long(cid).to_lower()


static func _has_fixture(cid: String) -> bool:
	return FriendliesQuery.has_fixture(cid)


static func _short(cid: String) -> String:
	var comp := PLRepository.shared().competition(cid)
	return str(comp.get("short_name", comp.get("name", cid)))


static func _long(cid: String) -> String:
	var comp := PLRepository.shared().competition(cid)
	return str(comp.get("name", cid))
