class_name KnockoutConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["knockout"]

const ID_ONE := "C-KO-01"
const ID_RULE := "C-KO-02"
const ID_READ := "C-KO-03"
const ID_TAKERS := "C-KO-04"

static var assert_on_breach := false


static func scan(scope: String, _ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if PLDatabase.get_db() == null:
		return _finish(scope, [])
	var found: Array = []
	found.append_array(_aggregate_owned())
	found.append_array(_rule_respected())
	found.append_array(_readings_agree())
	return _finish(scope, found)


static func _knockout_rows() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE stage <> '' "
			+ "ORDER BY competition_id, stage, id;"):
		var cid := str(row.get("competition_id", ""))
		if LeagueCup.is_cup(cid) or (LeagueUefa.is_continental(cid)
				and str(row.get("stage", "")) != LeagueUefa.LEAGUE_STAGE):
			out.append(row)
	return out


static func _round(cid: String, stage: String) -> Dictionary:
	var rule := LeagueCup.round_rule(cid, stage)
	if rule.is_empty() and LeagueUefa.is_continental(cid):
		rule = LeagueUefa.round_rule(cid, stage)
	return rule


static func _legs(rule: Dictionary) -> int:
	return maxi(int(rule.get("legs", 1)), 1)


static func _deciding(row: Dictionary, rule: Dictionary) -> bool:
	return int(row.get("leg", 1)) >= _legs(rule)


static func _aggregate(cid: String, stage: String, tie_index: int) -> Vector2i:
	var tie := LeagueCupTie.one(cid, stage, tie_index)
	if tie.is_empty():
		return Vector2i.ZERO
	var home := str(tie.get("home_club_id", ""))
	var goals := [0, 0]
	for row in PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE competition_id = ? AND stage = ? "
			+ "AND status = 'played' ORDER BY id;", [cid, stage]):
		if LeagueCupTie.tie_index_of(str(row.get("id", ""))) != tie_index:
			continue
		if str(row.get("home_club_id", "")) == home:
			goals[0] = int(goals[0]) + int(row.get("home_goals", 0))
			goals[1] = int(goals[1]) + int(row.get("away_goals", 0))
		else:
			goals[0] = int(goals[0]) + int(row.get("away_goals", 0))
			goals[1] = int(goals[1]) + int(row.get("home_goals", 0))
	return Vector2i(int(goals[0]), int(goals[1]))


static func _aggregate_owned() -> Array:
	var found: Array = []
	var seen := {}
	for row in _knockout_rows():
		var cid := str(row.get("competition_id", ""))
		var stage := str(row.get("stage", ""))
		var tie_index := LeagueCupTie.tie_index_of(str(row.get("id", "")))
		var key := "%s|%s|%d" % [cid, stage, tie_index]
		if seen.has(key):
			continue
		seen[key] = true
		var tie := LeagueCupTie.one(cid, stage, tie_index)
		if tie.is_empty():
			continue
		var agg := _aggregate(cid, stage, tie_index)
		if agg.x != int(tie.get("home_goals", 0)) or agg.y != int(tie.get("away_goals", 0)):
			found.append(breach(ID_ONE, "%s %s tie %d holds %d-%d but its legs total %d-%d"
				% [cid, stage, tie_index, int(tie.get("home_goals", 0)),
					int(tie.get("away_goals", 0)), agg.x, agg.y]))
	return found


static func _rule_respected() -> Array:
	var found: Array = []
	for row in _knockout_rows():
		var cid := str(row.get("competition_id", ""))
		var stage := str(row.get("stage", ""))
		var rule := _round(cid, stage)
		if rule.is_empty():
			continue
		var pens := int(row.get("pens_home", -1))
		var played_et := int(row.get("extra_time", 0)) == 1
		var decided := pens >= 0 or played_et
		if not decided:
			continue
		if not _deciding(row, rule):
			found.append(breach(ID_RULE, "%s %s is not a deciding leg but carries a decider"
				% [cid, str(row.get("id", ""))]))
			continue
		if played_et and not bool(rule.get("extra_time", true)):
			found.append(breach(ID_RULE, "%s %s played extra time in a pens-only round"
				% [cid, str(row.get("id", ""))]))
		if pens >= 0 and not played_et and bool(rule.get("extra_time", true)):
			found.append(breach(ID_RULE, "%s %s took kicks without the extra time the round allows"
				% [cid, str(row.get("id", ""))]))
		if pens >= 0 and not _level_before(row, cid, stage, rule):
			found.append(breach(ID_RULE, "%s %s played a decider with an unlevel aggregate"
				% [cid, str(row.get("id", ""))]))
	return found


static func _level_before(row: Dictionary, cid: String, stage: String,
		rule: Dictionary) -> bool:
	if not _deciding(row, rule):
		return false
	var tie_index := LeagueCupTie.tie_index_of(str(row.get("id", "")))
	var tie := LeagueCupTie.one(cid, stage, tie_index)
	if tie.is_empty():
		return true
	var home := str(tie.get("home_club_id", ""))
	var before := [0, 0]
	for leg in PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE competition_id = ? AND stage = ? "
			+ "AND status = 'played' ORDER BY id;", [cid, stage]):
		if str(leg.get("id", "")) == str(row.get("id", "")):
			continue
		if LeagueCupTie.tie_index_of(str(leg.get("id", ""))) != tie_index:
			continue
		if str(leg.get("home_club_id", "")) == home:
			before[0] = int(before[0]) + int(leg.get("home_goals", 0))
			before[1] = int(before[1]) + int(leg.get("away_goals", 0))
		else:
			before[0] = int(before[0]) + int(leg.get("away_goals", 0))
			before[1] = int(before[1]) + int(leg.get("home_goals", 0))
	return int(before[0]) == int(before[1])


static func _readings_agree() -> Array:
	var found: Array = []
	for row in _knockout_rows():
		var cid := str(row.get("competition_id", ""))
		var stage := str(row.get("stage", ""))
		var rule := _round(cid, stage)
		if rule.is_empty() or not _deciding(row, rule):
			continue
		var tie_index := LeagueCupTie.tie_index_of(str(row.get("id", "")))
		var tie := LeagueCupTie.one(cid, stage, tie_index)
		if tie.is_empty():
			continue
		var pens_home := int(row.get("pens_home", -1))
		var pens_away := int(row.get("pens_away", -1))
		if pens_home != int(tie.get("pens_home", -1)) or pens_away != int(tie.get("pens_away", -1)):
			found.append(breach(ID_READ, "%s %s reads pens %d-%d but the tie reads %d-%d"
				% [cid, str(row.get("id", "")), pens_home, pens_away,
					int(tie.get("pens_home", -1)), int(tie.get("pens_away", -1))]))
		var winner := str(tie.get("winner_club_id", ""))
		var read := str(row.get("tie_winner", ""))
		if winner != "" and read != "" and winner != read:
			found.append(breach(ID_READ, "%s %s names %s but the tie names %s"
				% [cid, str(row.get("id", "")), read, winner]))
		var et := 1 if int(row.get("extra_time", 0)) == 1 else 0
		if et != int(tie.get("extra_time", 0)) and winner != "":
			found.append(breach(ID_READ, "%s %s disagrees on extra time"
				% [cid, str(row.get("id", ""))]))
	return found


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func deferred() -> Array:
	return DEFERRED.duplicate()


static func registry_counts() -> Dictionary:
	var out := {"total": 0, "checked": 0, "deferred": 0}
	var text := FileAccess.get_file_as_string("res://data/knockout_constraints.json")
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return out
	for entry in (parsed as Dictionary).get("predicates", []):
		if not entry is Dictionary:
			continue
		out["total"] = int(out["total"]) + 1
		var tiers: Array = (entry as Dictionary).get("tiers", [])
		var model_ahead := tiers.has("C") and not tiers.has("A") \
			and (entry as Dictionary).get("deferred") is Dictionary
		if tiers.is_empty() or model_ahead:
			out["deferred"] = int(out["deferred"]) + 1
		else:
			out["checked"] = int(out["checked"]) + 1
	return out


static func checked_ids() -> Array:
	return [ID_ONE, ID_RULE, ID_READ]


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := _unique(found)
	if not unique.is_empty():
		ConstraintBreaches.record("knockout", unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "knockout constraint breach: %s" % JSON.stringify(unique[0]))
	var counts := registry_counts()
	return {
		"ok": unique.is_empty(), "scope": scope, "checked": int(counts["checked"]),
		"deferred": int(counts["deferred"]), "total": int(counts["total"]),
		"breaches": unique, "count": unique.size(),
	}


static func _unique(found: Array) -> Array:
	var out: Array = []
	var seen := {}
	for item in found:
		var key := "%s|%s" % [str(item.get("id", "")), str(item.get("detail", ""))]
		if seen.has(key):
			continue
		seen[key] = true
		out.append(item)
	return out