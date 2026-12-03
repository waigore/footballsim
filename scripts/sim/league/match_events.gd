class_name MatchEvents
extends RefCounted


const GOAL_SHARE := {
	"ST": 0.44, "LW": 0.15, "RW": 0.15, "CAM": 0.11,
	"LDM": 0.035, "RDM": 0.035, "CDM": 0.035, "CM": 0.05,
	"LB": 0.015, "RB": 0.015, "LCB": 0.005, "RCB": 0.005,
	"CB": 0.005, "LM": 0.03, "RM": 0.03, "GK": 0.001,
}

const ASSIST_SHARE := {
	"ST": 0.12, "LW": 0.18, "RW": 0.18, "CAM": 0.20,
	"LDM": 0.08, "RDM": 0.08, "CDM": 0.08, "CM": 0.10,
	"LB": 0.06, "RB": 0.06, "LCB": 0.01, "RCB": 0.01,
	"CB": 0.01, "LM": 0.05, "RM": 0.05, "GK": 0.01,
}

const CARD_SHARE := {
	"ST": 0.03, "LW": 0.04, "RW": 0.04, "CAM": 0.07,
	"LDM": 0.16, "RDM": 0.16, "CDM": 0.16, "CM": 0.12,
	"LB": 0.09, "RB": 0.09, "LCB": 0.13, "RCB": 0.13,
	"CB": 0.13, "LM": 0.03, "RM": 0.03, "GK": 0.01,
}


const YELLOWS_PER_SIDE := 1.8
const RED_CHANCE := 0.04

const ASSIST_CHANCE := 0.62


const PENALTY_SHARE := 0.12

const OWN_GOAL_SHARE := 0.035

const OWN_GOAL_ROLE_SHARE := {
	"GK": 0.04, "LCB": 0.20, "RCB": 0.20, "CB": 0.20,
	"LB": 0.15, "RB": 0.15,
}

const OWN_GOAL_ASSIST_SHARE := {
	"ST": 0.12, "LW": 0.18, "RW": 0.18, "CAM": 0.20,
	"LM": 0.05, "RM": 0.05, "CM": 0.10, "LDM": 0.04, "RDM": 0.04, "CDM": 0.04,
}

const MATCH_MINUTES := 90

const EXTRA_MINUTES := 30


static func side(seed: int, fixture_id: String, club_id: String, xi: Array, goals: int,
		extra_goals: int = 0) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var out: Array = []


	var exit_rows: Array = []
	if rng.randf() < RED_CHANCE:
		var minute := _minute(rng)
		var sent_off := pick(xi, CARD_SHARE, "def", rng)
		if not sent_off.is_empty():
			exit_rows.append(_row(fixture_id, minute, "red", sent_off, club_id))


	if rng.randf() < SeasonAvailability.INJURY_RATE:
		var minute := _minute(rng)
		var hurt := pick(xi, CARD_SHARE, "phy", rng)
		if not hurt.is_empty():
			exit_rows.append(_row(fixture_id, minute, "injury", hurt, club_id))


	collapse_exits(exit_rows)
	var gone := _minutes(exit_rows)
	var bookings: Array = []
	_draw_bookings(rng, fixture_id, club_id, xi, exit_rows, gone, bookings)
	var extra := clampi(extra_goals, 0, maxi(goals, 0))
	var regulation := maxi(goals, 0) - extra
	for i in range(regulation):
		_draw_goal(rng, fixture_id, club_id, xi, gone, _minute(rng), false, out)
	for i in range(extra):
		_draw_goal(rng, fixture_id, club_id, xi, gone, _minute_extra(rng), true, out)
	out.append_array(bookings)
	out.append_array(exit_rows)
	out.sort_custom(func(a, b): return int(a["minute"]) < int(b["minute"]))
	return out


static func _draw_bookings(rng: RandomNumberGenerator, fixture_id: String, club_id: String,
		xi: Array, exit_rows: Array, gone: Dictionary, out: Array) -> void:
	var exited := {}
	for row in exit_rows:
		exited[str(row["player_id"])] = true
	var first := {}
	var sent := {}
	var count := clampi(int(round(YELLOWS_PER_SIDE + (rng.randf() - 0.5) * 2.0)), 0, 6)
	for i in range(count):
		var minute := _minute(rng)
		var booked := pick(xi, CARD_SHARE, "def", rng, "", gone, minute)
		if booked.is_empty():
			continue
		var id := str(booked["id"])
		if exited.has(id) or sent.has(id):
			continue
		if not first.has(id):
			first[id] = _row(fixture_id, minute, "yellow", booked, club_id)
			continue
		var after := _second_minute(rng, int(first[id]["minute"]), minute)
		if after < 0:
			continue
		var red := _row(fixture_id, after, "red", booked, club_id)
		red["second_yellow"] = true
		exit_rows.append(red)
		gone[id] = after
		sent[id] = true
	for id in first.keys():
		out.append(first[id])


static func _second_minute(rng: RandomNumberGenerator, first_minute: int, drawn: int) -> int:
	if first_minute >= MATCH_MINUTES:
		return -1
	var low := first_minute + 1
	if drawn >= low:
		return drawn
	return rng.randi_range(low, MATCH_MINUTES)


static func _minutes(exit_rows: Array) -> Dictionary:
	var out := {}
	for row in exit_rows:
		var id := str(row["player_id"])
		out[id] = mini(int(out.get(id, 2147483647)), int(row["minute"]))
	return out


static func collapse_exits(exit_rows: Array) -> Array:
	var earliest := {}
	for row in exit_rows:
		var id := str(row.get("player_id", ""))
		if not earliest.has(id) or int(row.get("minute", 0)) < int(earliest[id]):
			earliest[id] = int(row.get("minute", 0))
	var out: Array = []
	for row in exit_rows:
		var id := str(row.get("player_id", ""))
		row["minute"] = int(earliest[id])
		out.append(row)
	return out


static func _draw_goal(rng: RandomNumberGenerator, fixture_id: String, club_id: String,
		xi: Array, gone: Dictionary, minute: int, extra: bool, out: Array) -> void:
	var scorer := pick(xi, GOAL_SHARE, "sho", rng, "", gone, minute)
	if scorer.is_empty():
		minute = _on_pitch_minute(xi, gone, extra)
		if minute < 0:
			return
		scorer = pick(xi, GOAL_SHARE, "sho", rng, "", gone, minute)
		if scorer.is_empty():
			return
	var row := _row(fixture_id, minute, "goal", scorer, club_id)
	if rng.randf() < PENALTY_SHARE:
		row["penalty"] = true
		out.append(row)
		return
	var assist_row := {}
	if rng.randf() < ASSIST_CHANCE:
		var helper := pick(xi, ASSIST_SHARE, "pas", rng, str(scorer["id"]), gone, minute)
		if not helper.is_empty():
			row["assist_id"] = str(helper["id"])
			row["assist_name"] = str(helper.get("name", ""))
			assist_row = _row(fixture_id, minute, "assist", helper, club_id)
	out.append(row)
	if not assist_row.is_empty():
		out.append(assist_row)


static func scored(events: Array, club_id: String) -> int:
	var count := 0
	for e in events:
		if str(e.get("kind", "")) == "goal" and str(e.get("club_id", "")) == club_id:
			count += 1
	return count


static func reduce_score(score: Vector2i, events: Array, home: String, away: String) -> Vector2i:
	return Vector2i(mini(score.x, scored(events, home)), mini(score.y, scored(events, away)))


static func promote_own_goals(events: Array, seed: int, fixture_id: String,
		home: String, away: String, home_xi: Array, away_xi: Array) -> Array:
	if OWN_GOAL_SHARE <= 0.0 or events.is_empty():
		return events
	var rng := RandomNumberGenerator.new()
	rng.seed = _own_goal_seed(seed, fixture_id)
	var gone := _all_exits(events)
	var count := _own_goal_count(rng, events)
	if count <= 0:
		return events
	var own: Dictionary = {}
	for i in range(count):
		var spot := _pick_own_goal_goal(rng, events, own)
		if spot < 0:
			continue
		var gaining := str((events[spot] as Dictionary).get("club_id", ""))
		var conceding := away if gaining == home else home
		var conceding_xi: Array = away_xi if conceding == away else home_xi
		var gaining_xi: Array = home_xi if gaining == home else away_xi
		var minute := int((events[spot] as Dictionary).get("minute", 0))
		var defender := pick(_roles(conceding_xi, OWN_GOAL_ROLE_SHARE), OWN_GOAL_ROLE_SHARE,
			"def", rng, "", gone, minute)
		if defender.is_empty():
			continue
		var row := _row(fixture_id, minute, "goal", defender, gaining)
		row["own_goal"] = true
		var helper := pick(_roles(gaining_xi, OWN_GOAL_ASSIST_SHARE), OWN_GOAL_ASSIST_SHARE,
			"pas", rng, str(defender["id"]), gone, minute)
		if not helper.is_empty():
			row["assist_id"] = str(helper["id"])
			row["assist_name"] = str(helper.get("name", ""))
		own[spot] = row
	if own.is_empty():
		return events
	var replaced_assist := {}
	for spot in own.keys():
		var old: Dictionary = events[int(spot)]
		if str(old.get("assist_id", "")) != "":
			replaced_assist[_assist_key(int(old.get("minute", 0)),
				str(old.get("club_id", "")), str(old.get("assist_id", "")))] = true
	var out: Array = []
	for i in range(events.size()):
		var event: Dictionary = events[i]
		if own.has(i):
			var replacement: Dictionary = own[i]
			out.append(replacement)
			if str(replacement.get("assist_id", "")) != "":
				out.append(_assist_row(fixture_id, replacement))
			continue
		if str(event.get("kind", "")) == "assist" and replaced_assist.has(
				_assist_key(int(event.get("minute", 0)), str(event.get("club_id", "")),
					str(event.get("player_id", "")))):
			continue
		out.append(event)
	return out


static func _own_goal_count(rng: RandomNumberGenerator, events: Array) -> int:
	var goals := 0
	for e in events:
		if str(e.get("kind", "")) == "goal" and not bool(e.get("penalty", false)):
			goals += 1
	var count := 0
	for i in range(goals):
		if rng.randf() < OWN_GOAL_SHARE:
			count += 1
	return count


static func _assist_row(fixture_id: String, goal: Dictionary) -> Dictionary:
	return {
		"fixture_id": fixture_id,
		"minute": int(goal.get("minute", 0)),
		"kind": "assist",
		"player_id": str(goal.get("assist_id", "")),
		"club_id": str(goal.get("club_id", "")),
		"detail": str(goal.get("assist_name", "")),
		"player_name": str(goal.get("assist_name", "")),
	}


static func _assist_key(minute: int, club_id: String, player_id: String) -> String:
	return "%d|%s|%s" % [minute, club_id, player_id]


static func _pick_own_goal_goal(rng: RandomNumberGenerator, events: Array,
		used: Dictionary) -> int:
	var shared := {}
	for e in events:
		if str((e as Dictionary).get("kind", "")) != "goal":
			continue
		var key := _goal_key(e)
		shared[key] = int(shared.get(key, 0)) + 1
	var spots: Array = []
	for i in range(events.size()):
		var e: Dictionary = events[i]
		if str(e.get("kind", "")) != "goal" or used.has(i):
			continue
		if bool(e.get("penalty", false)):
			continue
		if int(shared.get(_goal_key(e), 0)) > 1:
			continue
		spots.append(i)
	if spots.is_empty():
		return -1
	return int(spots[rng.randi_range(0, spots.size() - 1)])


static func _goal_key(event: Dictionary) -> String:
	return "%d|%s" % [int(event.get("minute", 0)), str(event.get("club_id", ""))]


static func _roles(xi: Array, shares: Dictionary) -> Array:
	var out: Array = []
	for p in xi:
		if shares.has(str((p as Dictionary).get("role", ""))):
			out.append(p)
	return out


static func _all_exits(events: Array) -> Dictionary:
	var out := {}
	for e in events:
		var kind := str(e.get("kind", ""))
		if kind != "red" and kind != "injury":
			continue
		var id := str(e.get("player_id", ""))
		if not out.has(id):
			out[id] = int(e.get("minute", 0))
	return out


static func _own_goal_seed(seed: int, fixture_id: String) -> int:
	var h := 0
	for i in range(fixture_id.length()):
		h = int((h * 31 + fixture_id.unicode_at(i)) % 2147483647)
	return (seed * 13 + h * 17 + 991) % 2147483647


static func _on_pitch_minute(xi: Array, gone: Dictionary, extra: bool) -> int:
	var lo := MATCH_MINUTES + 1 if extra else 1
	var hi := MATCH_MINUTES + EXTRA_MINUTES if extra else MATCH_MINUTES
	var latest := -1
	for p in xi:
		var id := str(p.get("id", ""))
		if id == "":
			continue
		if not gone.has(id):
			return hi
		latest = maxi(latest, int(gone[id]))
	if latest <= lo:
		return -1
	return mini(latest - 1, hi)


static func pick(xi: Array, shares: Dictionary, ability: String, rng: RandomNumberGenerator,
		skip_id: String = "", gone: Dictionary = {}, minute: int = 0) -> Dictionary:
	var weights: Array = []
	var total := 0.0
	for p in xi:
		var id := str(p.get("id", ""))
		if id == "" or id == skip_id or _off(gone, id, minute):
			weights.append(0.0)
			continue
		var role := str(p.get("role", ""))
		var share := float(shares.get(role, 0.01))
		var skill := float(p.get(ability, 50))
		var w := share * (0.55 + skill / 100.0)
		weights.append(w)
		total += w
	if total <= 0.0:
		return {}
	var roll := rng.randf() * total
	var acc := 0.0
	var last := -1
	for i in range(weights.size()):
		if float(weights[i]) <= 0.0:
			continue
		last = i
		acc += float(weights[i])
		if roll <= acc:
			return xi[i]
	if last < 0:
		return {}
	return xi[last]


static func _off(gone: Dictionary, id: String, minute: int) -> bool:
	return gone.has(id) and int(gone[id]) <= minute

static func _minute(rng: RandomNumberGenerator) -> int:
	return rng.randi_range(1, MATCH_MINUTES)


static func _minute_extra(rng: RandomNumberGenerator) -> int:
	return rng.randi_range(MATCH_MINUTES + 1, MATCH_MINUTES + EXTRA_MINUTES)


static func _row(fixture_id: String, minute: int, kind: String, player: Dictionary, club_id: String) -> Dictionary:
	return {
		"fixture_id": fixture_id,
		"minute": minute,
		"kind": kind,
		"player_id": str(player.get("id", "")),
		"club_id": club_id,
		"detail": str(player.get("name", "")),
		"player_name": str(player.get("name", "")),
	}
