class_name MatchEvents
extends RefCounted


const GOAL_SHARE: Dictionary = MatchEventDraw.GOAL_SHARE

const ASSIST_SHARE: Dictionary = MatchEventDraw.ASSIST_SHARE

const CARD_SHARE: Dictionary = MatchEventDraw.CARD_SHARE

const OWN_GOAL_SHARE: float = MatchEventOwnGoals.OWN_GOAL_SHARE

const OWN_GOAL_ROLE_SHARE: Dictionary = MatchEventOwnGoals.OWN_GOAL_ROLE_SHARE

const OWN_GOAL_ASSIST_SHARE: Dictionary = MatchEventOwnGoals.OWN_GOAL_ASSIST_SHARE

const MATCH_MINUTES: int = MatchEventDraw.MATCH_MINUTES

const EXTRA_MINUTES: int = MatchEventDraw.EXTRA_MINUTES


static func side(seed: int, fixture_id: String, club_id: String, xi: Array, goals: int,
		extra_goals: int = 0) -> Array:
	return MatchEventDraw.side(seed, fixture_id, club_id, xi, goals, extra_goals)


static func both_sides(seed: int, fixture_id: String, home: String, away: String,
		home_xi: Array, away_xi: Array, home_goals: int, away_goals: int,
		extra: Vector2i = Vector2i.ZERO) -> Array:
	var events: Array = []
	events.append_array(side(seed + 11, fixture_id, home, home_xi, home_goals, extra.x))
	events.append_array(side(seed + 23, fixture_id, away, away_xi, away_goals, extra.y))
	return events


static func scored(events: Array, club_id: String) -> int:
	var count := 0
	for e in events:
		if str(e.get("kind", "")) == "goal" and str(e.get("club_id", "")) == club_id:
			count += 1
	return count


static func reduce_score(score: Vector2i, events: Array, home: String, away: String) -> Vector2i:
	return Vector2i(mini(score.x, scored(events, home)), mini(score.y, scored(events, away)))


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


static func promote_own_goals(events: Array, seed: int, fixture_id: String,
		home: String, away: String, home_xi: Array, away_xi: Array) -> Array:
	return MatchEventOwnGoals.promote(events, seed, fixture_id, home, away, home_xi, away_xi)


static func with_own_goals(seed: int, fixture_id: String, home: String, away: String,
		home_xi: Array, away_xi: Array, home_goals: int, away_goals: int,
		extra: Vector2i = Vector2i.ZERO) -> Array:
	var events := both_sides(seed, fixture_id, home, away, home_xi, away_xi,
		home_goals, away_goals, extra)
	return promote_own_goals(events, seed, fixture_id, home, away, home_xi, away_xi)
