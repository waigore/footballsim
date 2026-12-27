class_name JobSearch
extends RefCounted


const SHORTLIST := 5
const DAILY_APPOINTMENTS := 4


static func advance_day(save: LeagueSave, day: String) -> Dictionary:
	if save == null or day == "" or not JobSeat.available():
		return {"ok": false, "appointed": 0, "promoted": 0}
	var appointed := 0
	var promoted := 0
	for seat in JobSeat.all_vacant():
		if appointed + promoted >= DAILY_APPOINTMENTS:
			break
		var club_id := str(seat.get("club_id", ""))
		var search := JobSeat.search_row(club_id)
		if not search.is_empty() and str(search.get("state", "")) != JobSeat.SEARCHING:
			continue
		if str(seat.get("cooldown_until", "")) > day:
			continue
		JobSeat.mark_desperation(club_id, 1, day)
		refresh_shortlist(club_id, day)
		if promote_if_ready(save, club_id, day):
			promoted += 1
			continue
		var roll := JobIds.unit("jobs|%s|%s|appoint" % [day, club_id], 51)
		var chance := 0.05 + minf(float(JobSeat.desperation(club_id)) * 0.01, 0.20)
		if roll >= chance:
			continue
		var pick := pick_top(club_id, day)
		if pick.is_empty():
			continue
		var out := JobAppoint.appoint(save, club_id, str(pick.get("manager_id", "")), day, {})
		if bool(out.get("ok", false)):
			appointed += 1
		else:
			set_cooldown(club_id, FixtureCalendar.add_days(day, 2))
	return {"ok": true, "appointed": appointed, "promoted": promoted}


static func refresh_shortlist(club_id: String, day: String) -> Array:
	var rows := candidates(club_id, day)
	PLDatabase.execute("DELETE FROM job_shortlist WHERE club_id = ?;", [club_id])
	var inserts: Array = []
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		inserts.append([club_id, str(row.get("manager_id", "")), i + 1,
			float(row.get("fit", 0.0)), "listed", day])
	PLDatabase.insert_many("job_shortlist", ["club_id", "manager_id", "rank", "fit", "state",
		"updated_on"], inserts, "REPLACE")
	return rows


static func candidates(club_id: String, _day: String) -> Array:
	if PLRepository.shared().club_row(club_id).is_empty():
		return []
	var country := PLRepository.shared().club_country(club_id)
	var target := int(MarketFinance.reputation(club_id))
	if target <= 0:
		target = 50
	var desperation := JobSeat.desperation(club_id)
	var low := target - (25 + desperation)
	var high := target + (22 + desperation)
	var out: Array = []
	var taken := JobMint.player_names(club_id)
	for raw in JobPeople.unemployed(80):
		var manager: Dictionary = raw
		var rep := int(manager.get("reputation", 0))
		if rep < low or rep > high:
			continue
		if JobAppoint.blocked(club_id, str(manager.get("manager_id", ""))):
			continue
		if int(manager.get("generated", 0)) == 1 \
				and JobMint.clashes(str(manager.get("name", "")), taken):
			continue
		var fit := _fit(manager, country, target, desperation)
		out.append({"manager_id": str(manager.get("manager_id", "")),
			"name": str(manager.get("name", "")), "reputation": rep,
			"association": str(manager.get("association", "")), "fit": fit,
			"same": str(manager.get("association", "")) == country})
	out.sort_custom(func(a, b):
		if not is_equal_approx(float(a["fit"]), float(b["fit"])):
			return float(a["fit"]) > float(b["fit"])
		return str(a["manager_id"]) < str(b["manager_id"]))
	return out.slice(0, SHORTLIST)


static func pick_top(club_id: String, day: String) -> Dictionary:
	var rows := candidates(club_id, day)
	if rows.is_empty():
		return {}
	return rows[0]


static func promote_if_ready(save: LeagueSave, club_id: String, day: String) -> bool:
	var caretaker := str(JobSeat.row(club_id).get("caretaker_id", ""))
	if caretaker == "":
		return false
	var spell := JobPeople.live_spell(caretaker)
	if spell.is_empty() or int(spell.get("games", 0)) < 4:
		return false
	var ppg := float(int(spell.get("points", 0))) / float(maxi(int(spell.get("games", 1)), 1))
	if ppg < 1.2:
		return false
	if JobIds.unit("jobs|%s|%s|promote" % [day, club_id], 52) >= 0.15:
		return false
	var out := JobAppoint.promote_caretaker(save, club_id, day)
	return bool(out.get("ok", false))


static func fill_all(save: LeagueSave, day: String) -> Dictionary:
	if save == null or not JobSeat.available():
		return {"ok": false, "appointed": 0, "promoted": 0}
	var appointed := 0
	var promoted := 0
	for seat in JobSeat.all_vacant():
		var club_id := str(seat.get("club_id", ""))
		if promote_if_ready(save, club_id, day):
			promoted += 1
			continue
		var pick := pick_top(club_id, day)
		if pick.is_empty():
			refresh_shortlist(club_id, day)
			continue
		var out := JobAppoint.appoint(save, club_id, str(pick.get("manager_id", "")), day, {})
		if bool(out.get("ok", false)):
			appointed += 1
	return {"ok": true, "appointed": appointed, "promoted": promoted}


static func set_cooldown(club_id: String, until: String) -> void:
	PLDatabase.execute(
		"UPDATE club_seat SET cooldown_until = ? WHERE club_id = ?;", [until, club_id])


static func _fit(manager: Dictionary, country: String, target: int, desperation: int) -> float:
	var rep := int(manager.get("reputation", 0))
	var fit := 1.0 - float(absi(rep - target)) / 120.0
	if str(manager.get("association", "")) == country:
		fit += 0.12
	elif desperation >= 24:
		fit += 0.04
	if rep > target + 18:
		fit -= 0.10
	return clampf(fit, 0.0, 1.0)
