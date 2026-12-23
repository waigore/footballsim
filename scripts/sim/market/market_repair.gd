class_name MarketRepair
extends RefCounted


const KEEPER_MIN := 2
const PLAYABLE := 11


static func repair(club_id: String, competition_id: String, date: String = "") -> Dictionary:
	if club_id == "" or competition_id == "" or not MarketRegistration.available():
		return {"ok": false, "code": "no_club"}
	var out := {"ok": true, "club_id": club_id, "competition_id": competition_id,
		"shed": 0, "relisted": 0, "released": 0, "blocking": "", "used": 0}
	var shed_now := {}
	var guard := 0
	while over(club_id, competition_id) and guard < 64:
		guard += 1
		var pick := next_candidate(club_id, competition_id)
		if pick == "":
			out["blocking"] = MarketRepairFloors.stacking_block(club_id, competition_id)
			break
		if bool(shed(club_id, pick, competition_id, date).get("ok", false)):
			out["shed"] = int(out["shed"]) + 1
			shed_now[pick] = true
			continue
		break
	out["relisted"] = relist(club_id, competition_id, date, shed_now)
	out["used"] = MarketLists.slots_used(club_id, competition_id)
	if over(club_id, competition_id):
		out["ok"] = false
		out["code"] = "provisional"
		out["blocking"] = MarketRepairFloors.stacking_block(club_id, competition_id)
	return out


static func over(club_id: String, competition_id: String) -> bool:
	if MarketLists.slots_used(club_id, competition_id) \
			> MarketEligibility.slots(competition_id):
		return true
	return not cap_breaches(club_id, competition_id).is_empty()


static func cap_breaches(club_id: String, competition_id: String) -> Array:
	if club_id == "" or competition_id == "":
		return []
	var counts_now := counts(club_id, competition_id)
	var reasons := MarketEligibility.breaches(competition_id,
		str(counts_now.get("association_code", "")), counts_now)
	var out: Array = []
	for code in reasons:
		if str(code) in ["non_eu_cap", "no_non_eu_place", "senior_non_eu_cap",
				"foreign_cap", "senior_foreign_cap", "non_local_cap"] \
				or MarketAustralia.HARD.has(str(code)):
			out.append(str(code))
	return out


static func counts(club_id: String, competition_id: String) -> Dictionary:
	return MarketRegistration.tally(club_id, competition_id)


static func listed_rows(club_id: String, competition_id: String) -> Array:
	if club_id == "" or competition_id == "" or not MarketRegistration.available():
		return []
	return PLDatabase.rows(
		"SELECT r.player_id, r.club_id, r.state, r.u21_exempt, r.homegrown_club_id AS reg_homegrown, "
		+ "p.ovr, p.age, p.date_of_birth, p.pos, p.nationality, p.homegrown_club_id, "
		+ "COALESCE(c.wage, 0) AS wage FROM player_registration r "
		+ "JOIN player p ON p.id = r.player_id "
		+ "LEFT JOIN player_contract c ON c.player_id = p.id AND c.status = 'active' "
		+ "WHERE r.club_id = ? AND r.competition_id = ? "
		+ "AND r.state <> 'closed' AND r.state <> 'unlisted';",
		[club_id, competition_id])


static func candidates(club_id: String, competition_id: String) -> Array:
	var caps := cap_breaches(club_id, competition_id)
	var now := counts(club_id, competition_id)
	var association := str(now.get("association_code", ""))
	var locals: Variant = now.get(MarketAustralia.LOCALS, null)
	var marquee := MarketSalaryCap.marquee_of(club_id, competition_id) \
		if caps.has(MarketSalaryCap.SALARY) else ""
	var out: Array = []
	for row in listed_rows(club_id, competition_id):
		var priority := _cap_priority(row, association, caps)
		if locals is Array:
			priority = maxi(priority, MarketAustralia.priority(row, caps, locals, marquee))
		var exempt := (int(row.get("u21_exempt", 0)) == 1 \
			or MarketLists.young_on(int(row.get("age", 0)),
				str(row.get("date_of_birth", "")))) and not (locals is Array)
		if not caps.is_empty() and priority == 0:
			continue
		if exempt and priority == 0:
			continue
		if not MarketRepairFloors.shed_safe(club_id, competition_id, row):
			continue
		row["cap_priority"] = priority
		out.append(row)
	out.sort_custom(func(a, b):
		if not caps.is_empty():
			var pa := int(a.get("cap_priority", 0))
			var pb := int(b.get("cap_priority", 0))
			if pa != pb:
				return pa > pb
			if caps.has(MarketSalaryCap.SALARY) and pa == MarketSalaryCap.PRIORITY \
					and int(a.get("wage", 0)) != int(b.get("wage", 0)):
				return int(a.get("wage", 0)) > int(b.get("wage", 0))
		var ga := 1 if str((a as Dictionary).get("pos", "")) == "GK" else 0
		var gb := 1 if str((b as Dictionary).get("pos", "")) == "GK" else 0
		if ga != gb:
			return ga < gb
		if int(a.get("ovr", 0)) != int(b.get("ovr", 0)):
			return int(a.get("ovr", 0)) < int(b.get("ovr", 0))
		if int(a.get("age", 0)) != int(b.get("age", 0)):
			return int(a.get("age", 0)) > int(b.get("age", 0))
		return int(a.get("wage", 0)) > int(b.get("wage", 0)))
	return out


static func _cap_priority(row: Dictionary, association: String, caps: Array) -> int:
	var nationality := str(row.get("nationality", ""))
	var senior := MarketNonEu.is_senior(row)
	if senior and caps.has("senior_non_eu_cap") \
			and MarketEligibility.is_non_eu(nationality, association):
		return 2
	if senior and caps.has("senior_foreign_cap") \
			and MarketTurkey.is_foreign(nationality, association):
		return 2
	if MarketEligibility.is_non_eu(nationality, association) \
			and (caps.has("non_eu_cap") or caps.has("no_non_eu_place")):
		return 1
	if caps.has("foreign_cap") and MarketTurkey.is_foreign(nationality, association):
		return 1
	if caps.has("non_local_cap") \
			and not MarketNorway.is_local(row, str(row.get("club_id", "")), association):
		return 1
	return 0


static func next_candidate(club_id: String, competition_id: String) -> String:
	var rows := candidates(club_id, competition_id)
	if rows.is_empty():
		return ""
	return str((rows[0] as Dictionary).get("player_id", ""))


static func shed(club_id: String, player_id: String, competition_id: String,
		date: String = "") -> Dictionary:
	if player_id == "":
		return {"ok": false, "code": "no_player"}
	var found := MarketRegistration.row(player_id, competition_id)
	if found.is_empty() or str(found.get("state", "")) == MarketRegistration.UNLISTED:
		return {"ok": false, "code": "not_listed"}
	var row := row_of(club_id, competition_id, player_id)
	if row.is_empty():
		return {"ok": false, "code": "not_listed"}
	if not MarketRepairFloors.shed_safe(club_id, competition_id, row):
		return {"ok": false, "code": MarketRepairFloors.first_floor_broken(club_id,
			competition_id, row)}
	var out := MarketLists.repair(club_id, player_id, competition_id)
	if not bool(out.get("ok", false)):
		return out
	MarketRepairMarks.mark_available(club_id, player_id, competition_id, date)
	MarketNews.listing(MarketNews.SHED, club_id, player_id, competition_id, date, "")
	return out


static func relist(club_id: String, competition_id: String, date: String = "",
		deny: Dictionary = {}) -> int:
	if club_id == "" or competition_id == "" or not MarketRegistration.available():
		return 0
	var rows := PLDatabase.rows(
		"SELECT r.player_id, r.u21_exempt, p.age, p.date_of_birth, p.pos, p.nationality, "
		+ "p.homegrown_club_id "
		+ "FROM player_registration r JOIN player p ON p.id = r.player_id "
		+ "WHERE r.club_id = ? AND r.competition_id = ? AND r.state = 'unlisted' "
		+ "ORDER BY p.ovr DESC, p.id;", [club_id, competition_id])
	var listed := 0
	for row in rows:
		var player_id := str(row.get("player_id", ""))
		if deny.has(player_id):
			continue
		if over(club_id, competition_id):
			break
		var incoming := {
			"player_id": player_id,
			"club_id": club_id,
			"nationality": str(row.get("nationality", "")),
			"age": int(row.get("age", 0)),
			"date_of_birth": str(row.get("date_of_birth", "")),
			"homegrown_club_id": str(row.get("homegrown_club_id", "")),
			"exempt": int(row.get("u21_exempt", 0)) == 1
				or MarketLists.young_on(int(row.get("age", 0)),
					str(row.get("date_of_birth", ""))),
		}
		var counts_now := counts(club_id, competition_id)
		if not MarketEligibility.admits(competition_id, str(counts_now.get("association_code", "")),
				counts_now, incoming).is_empty():
			continue
		_relist_one(club_id, str(row.get("player_id", "")), competition_id)
		MarketRepairMarks.unmark_available(str(row.get("player_id", "")))
		MarketNews.listing(MarketNews.RELISTED, club_id, str(row.get("player_id", "")), competition_id, date, "")
		listed += 1
	return listed


static func _relist_one(club_id: String, player_id: String, competition_id: String) -> void:
	PLDatabase.execute(
		"UPDATE player_registration SET state = ?, reason = '' "
		+ "WHERE club_id = ? AND player_id = ? AND competition_id = ?;",
		[MarketRegistration.REGISTERED, club_id, player_id, competition_id])


static func row_of(club_id: String, competition_id: String, player_id: String) -> Dictionary:
	for row in listed_rows(club_id, competition_id):
		if str(row.get("player_id", "")) == player_id:
			return row
	return {}
