class_name WorldPulsePlayers
extends RefCounted


const HOT_RATING := 7.4
const YOUNG_AGE := 23.0
const EVENT_KINDS := {"goals": "goal", "assists": "assist"}
const RACE_LABELS := {"golden_boot": "Golden Boot", "assist_race": "assist"}


static func arcs(ctx: Dictionary) -> Array:
	var out: Array = []
	out.append_array(_form_arcs(ctx))
	out.append_array(_race_arcs(ctx))
	out.append_array(_dev_arcs(ctx))
	out.append_array(_tightrope_arcs(ctx))
	return out


static func _sorted_keys(map: Dictionary) -> Array:
	var keys: Array = map.keys()
	keys.sort()
	return keys


static func _form_arcs(ctx: Dictionary) -> Array:
	var out: Array = []
	var by_player: Dictionary = ctx.get("form_rows_by_player", {})
	for raw in _sorted_keys(by_player):
		var player_id := str(raw)
		var rows: Array = by_player[raw]
		if rows.size() < 3:
			continue
		var streak := _scoring_streak(rows)
		if streak >= 3:
			out.append(_form_arc(ctx, player_id, rows, streak, "scoring_streak"))
			continue
		if _last_three_hot(rows):
			out.append(_form_arc(ctx, player_id, rows, 3, "hot_form"))
	return out


static func _scoring_streak(rows: Array) -> int:
	var count := 0
	for i in range(rows.size() - 1, -1, -1):
		if int((rows[i] as Dictionary).get("goals", 0)) <= 0:
			break
		count += 1
	return count


static func _last_three_hot(rows: Array) -> bool:
	for i in range(rows.size() - 3, rows.size()):
		if float((rows[i] as Dictionary).get("rating", 0.0)) < HOT_RATING:
			return false
	return true


static func _form_arc(ctx: Dictionary, player_id: String, rows: Array, count: int,
		severity: String) -> Dictionary:
	var used := rows.slice(rows.size() - count, rows.size())
	var latest: Dictionary = used[used.size() - 1]
	var all_beats: Array = []
	for raw in used:
		all_beats.append(_form_beat(ctx, raw as Dictionary))
	var carried := WorldPulseBeats.carry(all_beats)
	var player_name := str(latest.get("player_name", player_id))
	var headline := ""
	var subline := ""
	if severity == "scoring_streak":
		var total_goals := 0
		for raw in used:
			total_goals += int((raw as Dictionary).get("goals", 0))
		headline = "%s ON A SCORING STREAK" % player_name.to_upper()
		subline = "%d goals in %d straight matches" % [total_goals, count]
	else:
		var total_rating := 0.0
		for raw in used:
			total_rating += float((raw as Dictionary).get("rating", 0.0))
		headline = "%s IN HOT FORM" % player_name.to_upper()
		subline = "Averaged %.1f over %d matches" % [total_rating / float(maxi(count, 1)),
			count]
	var arc := _player_shell(ctx, str(latest.get("club_id", "")), player_id, player_name,
		str(latest.get("competition_id", "")), severity, "watch", 2, "live", carried)
	arc["headline"] = headline
	arc["subline"] = subline
	arc["arc_key"] = "player|%s|%s" % [severity, player_id]
	return arc


static func _form_beat(ctx: Dictionary, row: Dictionary) -> Dictionary:
	var player_id := str(row.get("player_id", ""))
	var club_id := str(row.get("club_id", ""))
	var opponent := _opponent(ctx, row, club_id)
	var text := WorldPulseCopy.form_text(int(row.get("goals", 0)),
		int(row.get("assists", 0)), float(row.get("rating", 0.0)),
		str(row.get("result", "")), str(opponent["abbr"]), int(opponent["scored"]),
		int(opponent["conceded"]))
	return {
		"date": str(row.get("kickoff", "")), "kind": "form", "text": text,
		"source": "player_form",
		"ref": "%s|%s" % [player_id, str(row.get("fixture_id", ""))],
		"player_id": player_id, "opponent_id": str(opponent["id"]),
	}


static func _opponent(ctx: Dictionary, row: Dictionary, club_id: String) -> Dictionary:
	var home_id := str(row.get("home_club_id", ""))
	var away_id := str(row.get("away_club_id", ""))
	var home := home_id == club_id
	var opponent_id := away_id if home else home_id
	var opponent: Dictionary = (ctx["clubs"] as Dictionary).get(opponent_id, {})
	var scored := int(row.get("home_goals", 0)) if home else int(row.get("away_goals", 0))
	var conceded := int(row.get("away_goals", 0)) if home else int(row.get("home_goals", 0))
	return {"id": opponent_id, "abbr": str(opponent.get("abbr", opponent_id)),
		"name": str(opponent.get("name", opponent_id)),
		"scored": scored, "conceded": conceded}


static func _race_arcs(ctx: Dictionary) -> Array:
	var out: Array = []
	var stats: Dictionary = ctx.get("race_stats", {})
	for raw_comp in _sorted_keys(stats):
		var comp := str(raw_comp)
		var bucket: Dictionary = stats[raw_comp]
		for stat_key in ["goals", "assists"]:
			var arc := _race_arc(ctx, comp, stat_key, bucket)
			if not arc.is_empty():
				out.append(arc)
	return out


static func _race_arc(ctx: Dictionary, comp: String, stat_key: String,
		bucket: Dictionary) -> Dictionary:
	var contenders: Array = bucket.get(stat_key, [])
	if contenders.size() < 2:
		return {}
	var by_player := {}
	for raw in contenders:
		by_player[str((raw as Dictionary).get("player_id", ""))] = raw
	var kind_event := str(EVENT_KINDS.get(stat_key, "goal"))
	var events: Array = []
	for raw in ctx.get("race_events", []):
		var event: Dictionary = raw
		if str(event.get("kind", "")) != kind_event:
			continue
		if str(event.get("competition_id", "")) != comp:
			continue
		if by_player.has(str(event.get("player_id", ""))):
			events.append(event)
	var changes := _lead_changes(events, contenders, by_player)
	var leader: Dictionary = contenders[0]
	var leader_id := str(leader.get("player_id", ""))
	var beats: Array = changes.get(leader_id, [])
	if beats.is_empty():
		return {}
	var carried := WorldPulseBeats.carry(beats)
	var severity := "golden_boot" if stat_key == "goals" else "assist_race"
	var arc := _player_shell(ctx, str(leader.get("club_id", "")), leader_id,
		str(leader.get("player_name", leader_id)), comp, severity, "watch", 2, "live",
		carried)
	var unit := "goals" if stat_key == "goals" else "assists"
	var gap := int(leader.get(stat_key, 0)) - int((contenders[1] as Dictionary).get(stat_key, 0))
	arc["headline"] = "%s LEADS THE %s RACE" % [
		str(leader.get("player_name", leader_id)).to_upper(),
		"GOLDEN BOOT" if stat_key == "goals" else "ASSIST"]
	arc["subline"] = "%d %s · %d clear" % [int(leader.get(stat_key, 0)), unit,
		maxi(gap, 0)]
	arc["arc_key"] = "player|%s|%s|%s" % [severity, leader_id, comp]
	return arc


static func _lead_changes(events: Array, contenders: Array,
		by_player: Dictionary) -> Dictionary:
	var totals := {}
	for raw in contenders:
		totals[str((raw as Dictionary).get("player_id", ""))] = 0
	var last_event := {}
	var changes := {}
	var previous := ""
	var index := 0
	while index < events.size():
		var day := str((events[index] as Dictionary).get("kickoff", ""))
		var leader := previous
		while index < events.size() and str((events[index] as Dictionary).get(
				"kickoff", "")) == day:
			var event: Dictionary = events[index]
			var pid := str(event.get("player_id", ""))
			totals[pid] = int(totals.get(pid, 0)) + 1
			last_event[pid] = str(event.get("id", ""))
			index += 1
		leader = _leader(totals, by_player)
		if leader != "" and leader != previous:
			if previous != "":
				if not changes.has(leader):
					changes[leader] = []
				var list: Array = changes[leader]
				list.append({
					"date": day, "kind": "race",
					"text": "%s moved ahead in the race" % str(
						(by_player[leader] as Dictionary).get("player_name",
							leader)).to_upper(),
					"source": "match_event", "ref": str(last_event.get(leader, "")),
					"player_id": leader,
				})
			previous = leader
		last_event = last_event
	return changes


static func _leader(totals: Dictionary, by_player: Dictionary) -> String:
	var best := ""
	var best_count := -1
	var best_name := ""
	for raw in _sorted_keys(totals):
		var pid := str(raw)
		var count := int(totals[pid])
		var name := str((by_player[pid] as Dictionary).get("player_name", pid))
		if count > best_count or (count == best_count and (best == "" or name < best_name)):
			best = pid
			best_count = count
			best_name = name
	return best if best_count > 0 else ""


static func _dev_arcs(ctx: Dictionary) -> Array:
	var out: Array = []
	var history: Dictionary = ctx.get("dev_history_by_player", {})
	var season_month := str(ctx.get("season_month", ""))
	for raw in _sorted_keys(history):
		var player_id := str(raw)
		var rows: Array = history[raw]
		var arc := _dev_arc(ctx, player_id, rows, season_month)
		if not arc.is_empty():
			out.append(arc)
	return out


static func _dev_arc(ctx: Dictionary, player_id: String, rows: Array,
		season_month: String) -> Dictionary:
	var beats: Array = []
	var latest: Dictionary = {}
	var previous_ovr := -1
	if not rows.is_empty():
		previous_ovr = int((rows[0] as Dictionary).get("base_ovr", 0))
	for raw in rows:
		var row: Dictionary = raw
		var current := int(row.get("ovr", 0))
		var month := str(row.get("month_key", ""))
		if season_month == "" or month >= season_month:
			if previous_ovr >= 0 and current > previous_ovr:
				beats.append({
					"date": "%s-01" % month, "kind": "development",
					"text": WorldPulseCopy.breakthrough_text(previous_ovr, current, month),
					"source": "player_development_history",
					"ref": "%s|%s" % [player_id, month],
					"player_id": player_id,
				})
				latest = row
		previous_ovr = current
	if beats.is_empty() or latest.is_empty():
		return {}
	var age := float(latest.get("age_years", 99.0))
	var peak := float(latest.get("peak_age", 27.0))
	if age > YOUNG_AGE or age >= peak:
		return {}
	var carried := WorldPulseBeats.carry(beats)
	var arc := _player_shell(ctx, str(latest.get("club_id", "")), player_id,
		str(latest.get("player_name", player_id)), str(latest.get("competition_id", "")),
		"youngster_breakthrough", "watch", 2, "live", carried)
	arc["headline"] = "%s BREAKS THROUGH" % str(
		latest.get("player_name", player_id)).to_upper()
	arc["subline"] = "OVR %d now · potential %d" % [int(latest.get("ovr", 0)),
		int(latest.get("potential", 0))]
	arc["arc_key"] = "player|youngster_breakthrough|%s" % player_id
	return arc


static func _tightrope_arcs(ctx: Dictionary) -> Array:
	var out: Array = []
	for raw in ctx.get("tightropes", []):
		var arc := _tightrope_arc(ctx, raw as Dictionary)
		if not arc.is_empty():
			out.append(arc)
	return out


static func _tightrope_arc(ctx: Dictionary, row: Dictionary) -> Dictionary:
	var player_id := str(row.get("player_id", ""))
	var comp := str(row.get("competition_id", ""))
	var club_id := str(row.get("club_id", ""))
	var events: Array = []
	for raw in ctx.get("yellow_events", []):
		var event: Dictionary = raw
		if str(event.get("player_id", "")) == player_id \
				and str(event.get("competition_id", "")) == comp:
			events.append(event)
	if events.is_empty():
		return {}
	var prior := maxi(int(row.get("yellows", 0)) - events.size(), 0)
	var all_beats: Array = []
	var count := prior
	for raw in events:
		var event: Dictionary = raw
		count += 1
		var home_abbr := str(event.get("home_abbr", ""))
		var away_abbr := str(event.get("away_abbr", ""))
		var home := str(event.get("home_club_id", "")) == club_id
		var opponent := away_abbr if home else home_abbr
		all_beats.append({
			"date": str(event.get("kickoff", "")), "kind": "yellow",
			"text": WorldPulseCopy.yellow_text(count, opponent,
				int(event.get("minute", 0))),
			"source": "match_event", "ref": str(event.get("id", "")),
			"player_id": player_id, "count": count,
		})
	var carried := WorldPulseBeats.carry(all_beats)
	var check: Dictionary = row.get("tightrope", {})
	var ban := int(check.get("ban", 1))
	var arc := _player_shell(ctx, club_id, player_id,
		str(row.get("player_name", player_id)), comp, "tightrope", "high", 3, "gold",
		carried)
	arc["headline"] = "%s ON SUSPENSION TIGHTROPE" % str(
		row.get("player_name", player_id)).to_upper()
	arc["subline"] = "%d yellows — 1 away from a %d-match ban" % [
		int(row.get("yellows", 0)), ban]
	arc["arc_key"] = "player|tightrope|%s|%s" % [player_id, comp]
	return arc


static func _player_shell(ctx: Dictionary, club_id: String, player_id: String,
		player_name: String, competition_id: String, severity: String, urgency: String,
		severity_rank: int, tone: String, carried: Dictionary) -> Dictionary:
	var info: Dictionary = (ctx.get("bands", {}) as Dictionary).get(club_id, {})
	var club: Dictionary = (ctx["clubs"] as Dictionary).get(club_id, {})
	var club_name := str(club.get("name", info.get("club_name", club_id)))
	var comp_name := str(club.get("competition_name", info.get("competition_name",
		competition_id)))
	var beats: Array = carried["beats"]
	var date := str(ctx["date"])
	if not beats.is_empty():
		date = str((beats[beats.size() - 1] as Dictionary).get("date", date))
	return {
		"arc_key": "", "family": "player", "category": "players", "severity": severity,
		"severity_label": WorldPulseCopy.severity_label(severity),
		"severity_rank": severity_rank, "urgency": urgency, "tone": tone,
		"club_id": club_id, "club_name": club_name,
		"club_abbr": str(club.get("abbr", info.get("club_abbr", club_id))),
		"competition_id": competition_id if competition_id != "" \
			else str(club.get("competition_id", "")),
		"competition_name": comp_name, "club_ids": [club_id] if club_id != "" else [],
		"manager_id": "", "manager_name": "",
		"player_id": player_id, "player_name": player_name,
		"headline": "", "subline": "", "badge": "",
		"next_fixture": (info.get("next_fixture", {}) as Dictionary).duplicate(true),
		"beats": beats, "earlier": int(carried["earlier"]),
		"beat_total": int(carried["beat_total"]), "date": date,
	}
