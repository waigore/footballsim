class_name KnockoutConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["watched", "decider", "readings", "shootout"]
const DOMAIN := "knockout"
const CAP := ConstraintBreaches.CAP

const ID_OWNER := "C-KO-01"
const ID_RULE := "C-KO-02"
const ID_READINGS := "C-KO-03"
const ID_TAKERS := "C-KO-04"

static var assert_on_breach := true
static var audit_enabled := false


static func scan(scope: String) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if PLDatabase.get_db() == null:
		return _finish(scope, [])
	match scope:
		"decider":
			return _finish(scope, _decider_rules())
		"readings":
			return _finish(scope, _readings())
		"shootout":
			return _finish(scope, _takers())
	return _finish(scope, _watched_rules())


static func after_tie(_fixture_id: String) -> Dictionary:
	if not audit_enabled:
		return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
			"deferred": 0, "total": 0, "scope": "watched"}
	return scan("watched")


static func _played_watched() -> Array:
	return PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE watched = 1 AND status = 'played' "
		+ "AND stage <> '' LIMIT 4000;")


static func _watched_rules() -> Array:
	var found: Array = []
	for fx in _played_watched():
		var fixture := str((fx as Dictionary).get("id", ""))
		var tie := LeagueCupTie.one(str(fx["competition_id"]), str(fx["stage"]),
			_tie_index(fixture))
		if tie.is_empty():
			continue
		var flipped := str(fx["home_club_id"]) != str(tie.get("home_club_id", ""))
		var tie_ph := int(tie.get("pens_home", -1))
		var tie_pa := int(tie.get("pens_away", -1))
		var want_ph := tie_pa if flipped else tie_ph
		var want_pa := tie_ph if flipped else tie_pa
		if want_ph != int(fx.get("pens_home", -1)) \
				or want_pa != int(fx.get("pens_away", -1)):
			found.append(breach(ID_OWNER,
				"the fixture pens disagree with the tie (%s)" % fixture))
		if str(fx.get("tie_winner", "")) != str(tie.get("winner_club_id", "")):
			found.append(breach(ID_OWNER,
				"the fixture winner disagrees with the tie (%s)" % fixture))
		if int(fx.get("extra_time", 0)) != int(tie.get("extra_time", 0)):
			found.append(breach(ID_OWNER,
				"the fixture extra time disagrees with the tie (%s)" % fixture))
	return found


static func _decider_rules() -> Array:
	var found: Array = []
	for fx in _played_watched():
		var fixture := str((fx as Dictionary).get("id", ""))
		var competition_id := str(fx["competition_id"])
		var round_id := str(fx["stage"])
		var tie := LeagueCupTie.one(competition_id, round_id, _tie_index(fixture))
		if tie.is_empty():
			continue
		var rule := LeagueCup.round_rule(competition_id, round_id)
		var legs := maxi(int(rule.get("legs", 1)), 1)
		var leg := int(fx.get("leg", 1))
		var plays_extra := LeagueTieDecider.plays_extra_time(rule, leg)
		if int(tie.get("extra_time", 0)) == 1 and not plays_extra:
			found.append(breach(ID_RULE,
				"a leg played extra time its round does not allow (%s)" % fixture))
		if leg < legs and (int(tie.get("extra_time", 0)) == 1
				or int(fx.get("extra_time", 0)) == 1):
			found.append(breach(ID_RULE, "a first leg played extra time (%s)" % fixture))
		if leg >= legs and not plays_extra and int(fx.get("pens_home", -1)) < 0 \
				and int(tie.get("home_goals", 0)) == int(tie.get("away_goals", 0)):
			found.append(breach(ID_RULE,
				"a straight-to-kicks round settled level without kicks (%s)" % fixture))
	return found


static func _readings() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT * FROM cup_tie WHERE winner_club_id <> '' LIMIT 4000;"):
		var winner := str(row.get("winner_club_id", ""))
		var home := str(row.get("home_club_id", ""))
		var away := str(row.get("away_club_id", ""))
		var label := "%s %s %d" % [str(row.get("competition_id", "")),
			str(row.get("round_id", "")), int(row.get("tie_index", 0))]
		if winner != home and winner != away:
			found.append(breach(ID_READINGS, "a tie winner is neither club (%s)" % label))
			continue
		var score := Vector2i(int(row.get("home_goals", 0)), int(row.get("away_goals", 0)))
		if score.x != score.y:
			var raised := home if score.x > score.y else away
			if raised != winner:
				found.append(breach(ID_READINGS,
					"a decided tie's winner lost its score (%s)" % label))
	return found


static func _takers() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT * FROM cup_tie WHERE pens_home >= 0 AND home_goals = away_goals LIMIT 4000;"):
		if int(row.get("pens_home", 0)) == int(row.get("pens_away", 0)):
			found.append(breach(ID_TAKERS,
				"a shootout settled level (%s %s %d)" % [str(row.get("competition_id", "")),
				str(row.get("round_id", "")), int(row.get("tie_index", 0))]))
	return found


static func _tie_index(fixture_id: String) -> int:
	var parts := fixture_id.split("-")
	if parts.size() < 2:
		return -1
	return int(parts[parts.size() - 2])


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func deferred() -> Array:
	return DEFERRED.duplicate()


static func checked_ids() -> Array:
	return [ID_OWNER, ID_RULE, ID_READINGS, ID_TAKERS]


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
		if ((entry as Dictionary).get("tiers", []) as Array).is_empty():
			out["deferred"] = int(out["deferred"]) + 1
		else:
			out["checked"] = int(out["checked"]) + 1
	return out


static func breaches() -> Array:
	return ConstraintBreaches.breaches_for(DOMAIN)


static func clear() -> void:
	ConstraintBreaches.clear_domain(DOMAIN)


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := _unique(found)
	if not unique.is_empty():
		_record(unique)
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


static func _record(found: Array) -> void:
	ConstraintBreaches.record(DOMAIN, found)
