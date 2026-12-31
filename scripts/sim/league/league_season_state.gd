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
	var made := _competitions(season, save, date)
	var comps: Array = made["comps"]
	var tables: Dictionary = made["tables"]
	var gameweeks: Dictionary = made["gameweeks"]
	var primary := str(save.actives[0]) if not save.actives.is_empty() else "PL"
	var summary: Dictionary = season.summary() if complete else {}
	if complete:
		_attach_swiss_uefa(season, summary)
	var season_label := _season_label(season, primary, summary)


	var can_suggest := bool(MatchStorylines.day(date).get("has_suggestions", false))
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
		"season_label": season_label,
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
		"can_suggest": can_suggest,
		"interests": season.record.interest.interests(),
		"player_interests": season.record.player_interest.list(),
		"rules": season.rules.duplicate(true),
		"rules_by": season.rules_by.duplicate(true),
		"schedule_conflicts": conflicts,
		"schedule_errors": calendar_errors,
		"schedule_notice": schedule_notice,
		"complete": complete,
		"continental": LeagueContinental.honours(save),
		"summary": summary,
	}


static func _competitions(season: LeagueSeason, save: LeagueSave, date: String) -> Dictionary:
	var comps: Array = []
	var tables := {}
	var gameweeks := {}
	for cid in save.actives:
		var rows := season.record.fixtures.on(date, str(cid))
		var gw := save.matchday()
		if not rows.is_empty():
			gw = int(rows[0]["matchday"])
		gameweeks[str(cid)] = gw
		tables[str(cid)] = LeagueFormGuide.decorate(
			season.record.standings.table(str(cid)), str(cid))
		var comp := PLRepository.shared().competition(str(cid))
		comps.append({
			"id": str(cid), "name": str(comp.get("name", str(cid))),
			"short": str(comp.get("short_name", str(cid))),
			"detail": save.detail_of(str(cid)), "matchday": gw,
			"played": season.record.fixtures.played(str(cid)),
			"total": season.record.fixtures.played(str(cid))
				+ season.record.fixtures.unplayed(str(cid)),
			"complete": season.record.fixtures.unplayed(str(cid)) == 0,
		})
	return {"comps": comps, "tables": tables, "gameweeks": gameweeks}


static func context(season: LeagueSeason) -> Dictionary:
	if season == null or season.save == null:
		return {}
	var save: LeagueSave = season.save
	var primary := str(save.actives[0]) if not save.actives.is_empty() else "PL"
	var summary: Dictionary = season.summary() if save.status() == "complete" else {}
	return {"name": save.name(), "season_label": _season_label(season, primary, summary),
		"date": save.current_date()}


static func _season_label(season: LeagueSeason, primary: String,
		summary: Dictionary) -> String:
	var save: LeagueSave = season.save
	var cycle := ""
	var sections: Array = summary.get("competitions", [])
	if not sections.is_empty():
		cycle = SeasonHemisphere.of(str((sections[0] as Dictionary).get("id", "")))
	if cycle == "":
		cycle = SeasonHemisphere.of(primary)
	var label: String = save.season_label() if cycle == SeasonHemisphere.EUROPE \
		else SeasonHemisphere.label(save, cycle)
	season.published_season_label = label
	return label


static func _attach_swiss_uefa(season: LeagueSeason, summary: Dictionary) -> void:
	var rows := SwissProjection.summary_uefa(season)
	if rows.is_empty():
		return
	for raw in summary.get("competitions", []):
		var section: Dictionary = raw
		if str(section.get("id", "")) == "SSL":
			section["swiss_uefa"] = rows


static func _club_name(club_id: String) -> String:
	var found := PLRepository.shared().club_name(club_id)
	var name := found if found != "" else club_id
	return name.to_upper()
