class_name LeagueSeasonState
extends RefCounted


static func build(season: LeagueSeason) -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return {}
	var save: LeagueSave = season.save
	save.reload()
	season.rules_by = save.rules_by
	season.rules = save.rules
	var date := save.current_date()
	var complete := save.status() == "complete"
	var comps: Array = []
	var tables := {}
	var gameweeks := {}
	for cid in save.actives:
		var rows := season.record.fixtures.on(date, str(cid))
		var gw := save.matchday()
		if not rows.is_empty():
			gw = int(rows[0]["matchday"])
		gameweeks[str(cid)] = gw
		var table_rows := LeagueFormGuide.decorate(season.record.standings.table(str(cid)), str(cid))
		tables[str(cid)] = table_rows
		var comp := PLRepository.shared().competition(str(cid))
		comps.append({
			"id": str(cid), "name": str(comp.get("name", str(cid))),
			"short": str(comp.get("short_name", str(cid))),
			"matchday": gw,
			"played": season.record.fixtures.played(str(cid)),
			"total": season.record.fixtures.played(str(cid)) + season.record.fixtures.unplayed(str(cid)),
			"complete": season.record.fixtures.unplayed(str(cid)) == 0,
		})
	var primary := str(save.actives[0]) if not save.actives.is_empty() else "PL"


	var ready := 0
	for cid in save.actives:
		if season.record.fixtures.completed_matchdays(str(cid)) >= LeaguePlanner.SUGGEST_AFTER_ROUNDS:
			ready += 1
	var league_played := season.record.fixtures.played()
	var league_total := league_played + season.record.fixtures.unplayed()
	var conflicts := FixtureScheduler.conflicts(save)
	var calendar_errors := FixtureScheduler.errors(save)
	var schedule_notice := ""
	if not calendar_errors.is_empty():
		var first: Dictionary = calendar_errors[0]
		schedule_notice = "CALENDAR ERROR · %s TWICE ON %s" % [
			_club_name(str(first.get("club", ""))),
			FixtureCalendar.day_label(str(first.get("date", "")))]
	elif not conflicts.is_empty():
		var first: Dictionary = conflicts[0]
		schedule_notice = "SCHEDULE CONFLICT · %s TWICE ON %s" % [
			_club_name(str(first.get("club", ""))),
			FixtureCalendar.day_label(str(first.get("date", "")))]
	return {
		"slug": save.slug,
		"name": save.name(),
		"status": save.status(),
		"season_index": save.season_index(),
		"season_label": save.season_label(),
		"date": date,
		"day": FixtureCalendar.day_label(date),
		"matchday": save.matchday(),
		"fixtures": season.record.fixtures.on(date),
		"pending": season.record.fixtures.pending_upto(date),
		"table": tables.get(primary, []),
		"tables": tables,
		"competitions": comps,
		"gameweeks": gameweeks,
		"primary": primary,
		"played": league_played,
		"total": league_total,
		"rounds": season.record.fixtures.completed_matchdays(primary),
		"can_suggest": ready > 0,
		"interests": season.record.interest.interests(),
		"auto_advance": LeagueInterest.auto_advance(save),
		"player_interests": season.record.player_interest.list(),
		"rules": season.rules.duplicate(true),
		"rules_by": season.rules_by.duplicate(true),
		"schedule_conflicts": conflicts,
		"schedule_errors": calendar_errors,
		"schedule_notice": schedule_notice,
		"complete": complete,
		"continental": LeagueEurope.honours(save),
		"summary": season.summary() if complete else {},
	}


static func _club_name(club_id: String) -> String:
	var name := str(PLRepository.shared().club(club_id).get("name", club_id))
	return name.to_upper()
