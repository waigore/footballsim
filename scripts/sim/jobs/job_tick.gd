class_name JobTick
extends RefCounted


const DAY_KEY := "job_day"
const ENABLED_KEY := "jobs"


static func enabled(save: LeagueSave) -> bool:
	if save == null:
		return false
	return str(save.meta.get(ENABLED_KEY, "on")) == "on"


static func advance(save: LeagueSave, from_date: String, to_date: String) -> Dictionary:
	if save == null or to_date == "" or from_date == to_date:
		return {"ok": false, "days": 0, "date": to_date}
	if not enabled(save) or not JobSeat.available():
		return {"ok": true, "days": 0, "date": to_date}
	var days := 0
	var appointed := 0
	var promoted := 0
	for day in pending_days(save, from_date, to_date):
		var out := JobSearch.advance_day(save, str(day))
		appointed += int(out.get("appointed", 0))
		promoted += int(out.get("promoted", 0))
		days += 1
	return {"ok": true, "days": days, "date": to_date, "appointed": appointed,
		"promoted": promoted}


static func pending_days(save: LeagueSave, from_date: String, to_date: String) -> Array:
	var out: Array = []
	if save == null or from_date == "" or to_date <= from_date:
		return out
	var seen := str(save.meta.get(DAY_KEY, ""))
	var day := from_date
	while day < to_date:
		day = FixtureCalendar.add_days(day, 1)
		if seen != "" and day <= seen:
			continue
		out.append(day)
	if not out.is_empty():
		save.put_meta(DAY_KEY, to_date)
	return out


static func after_fixture(save: LeagueSave, fixture_id: String, home: String, away: String,
		home_goals: int, away_goals: int, result_kind: String, date: String) -> void:
	if save == null or not JobPeople.available():
		return
	JobCareer.accrue(fixture_id, home, away, home_goals, away_goals, result_kind)
	JobExitLaw.after_fixture(save, home, date)
	JobExitLaw.after_fixture(save, away, date)


static func rollover(save: LeagueSave, played_index: int, start: String) -> Dictionary:
	if save == null or not JobPeople.available():
		return {"ok": false}
	var trophies := JobCareer.award_trophies(save, played_index, start)
	var review := JobRetire.review(save, played_index, start)
	return {"ok": true, "trophies": trophies, "review": review}
