class_name MatchEventOwnGoals
extends RefCounted


const OWN_GOAL_SHARE := 0.035

const OWN_GOAL_ROLE_SHARE := {
	"GK": 0.04, "LCB": 0.20, "RCB": 0.20, "CB": 0.20,
	"LB": 0.15, "RB": 0.15,
}

const OWN_GOAL_ASSIST_SHARE := {
	"ST": 0.12, "LW": 0.18, "RW": 0.18, "CAM": 0.20,
	"LM": 0.05, "RM": 0.05, "CM": 0.10, "LDM": 0.04, "RDM": 0.04, "CDM": 0.04,
}


static func promote(events: Array, seed: int, fixture_id: String,
		home: String, away: String, home_xi: Array, away_xi: Array) -> Array:
	if OWN_GOAL_SHARE <= 0.0 or events.is_empty():
		return events
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed(seed, fixture_id)
	var gone := _all_exits(events)
	var count := _count(rng, events)
	if count <= 0:
		return events
	var own: Dictionary = {}
	for i in range(count):
		var spot := _pick_goal(rng, events, own)
		if spot < 0:
			continue
		var gaining := str((events[spot] as Dictionary).get("club_id", ""))
		var conceding := away if gaining == home else home
		var conceding_xi: Array = away_xi if conceding == away else home_xi
		var gaining_xi: Array = home_xi if gaining == home else away_xi
		var minute := int((events[spot] as Dictionary).get("minute", 0))
		var defender := MatchEventDraw.pick(_roles(conceding_xi, OWN_GOAL_ROLE_SHARE),
			OWN_GOAL_ROLE_SHARE, "def", rng, "", gone, minute)
		if defender.is_empty():
			continue
		var row := _row(fixture_id, minute, "goal", defender, gaining)
		row["own_goal"] = true
		var helper := MatchEventDraw.pick(_roles(gaining_xi, OWN_GOAL_ASSIST_SHARE),
			OWN_GOAL_ASSIST_SHARE, "pas", rng, str(defender["id"]), gone, minute)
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


static func _count(rng: RandomNumberGenerator, events: Array) -> int:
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


static func _pick_goal(rng: RandomNumberGenerator, events: Array,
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


static func _seed(seed: int, fixture_id: String) -> int:
	var h := 0
	for i in range(fixture_id.length()):
		h = int((h * 31 + fixture_id.unicode_at(i)) % 2147483647)
	return (seed * 13 + h * 17 + 991) % 2147483647


static func _row(fixture_id: String, minute: int, kind: String, player: Dictionary,
		club_id: String) -> Dictionary:
	return {
		"fixture_id": fixture_id,
		"minute": minute,
		"kind": kind,
		"player_id": str(player.get("id", "")),
		"club_id": club_id,
		"detail": str(player.get("name", "")),
		"player_name": str(player.get("name", "")),
	}
