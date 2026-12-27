class_name LeagueReason
extends RefCounted


const MODES := [
	LeagueScreen.MODE_HUB, LeagueScreen.MODE_REPORT, LeagueScreen.MODE_INTEREST_NEWS,
	LeagueScreen.MODE_TRANSFERS, LeagueScreen.MODE_NEWS,
]


static func build(screen: Object) -> Dictionary:
	var out := {"visible": false, "open": false, "rows": [], "lines": []}
	if screen == null or screen.season == null or screen.season.save == null:
		return out
	var save: LeagueSave = screen.season.save
	if not LeagueInterest.active(save):
		return out
	if not MODES.has(str(screen.mode)):
		return out
	out["visible"] = true
	out["open"] = bool(screen.get_meta("reason_open", false))
	var date := str(save.current_date())
	var notice := str(screen.state.advance_notice)
	if notice.begins_with("STOPPED AT"):
		out["lines"] = ["You stopped Auto advance at %s. Press CONTINUE to jump to your "
		% FixtureCalendar.day_label(date), "next Team of Interest event."]
		return out
	var mode := str(screen.mode)
	if mode == LeagueScreen.MODE_HUB:
		_scope_fixtures(save, screen.season, date, out)
	elif mode == LeagueScreen.MODE_REPORT:
		_played_today(save, screen.season, date, out)
	elif mode == LeagueScreen.MODE_INTEREST_NEWS:
		_news(save, date, out)
	if (out["rows"] as Array).is_empty() and not (out["lines"] as Array).is_empty():
		return out
	if (out["rows"] as Array).is_empty() and (out["lines"] as Array).is_empty():
		_manual(save, out)
	return out


static func _scope_fixtures(save: LeagueSave, season: LeagueSeason, date: String,
		out: Dictionary) -> void:
	var seen := {}
	for fx in season.record.fixtures.on(date):
		if str(fx.get("status", "")) == "played" or int(fx.get("watched", 0)) != 1:
			continue
		var home := str(fx.get("home_club_id", ""))
		var away := str(fx.get("away_club_id", ""))
		var home_toi := LeagueInterest.follows(save, home)
		var away_toi := LeagueInterest.follows(save, away)
		if home_toi or away_toi:
			for club in [home, away]:
				var cid := str(club)
				if not LeagueInterest.follows(save, cid) or seen.has(cid):
					continue
				seen[cid] = true
				(out["rows"] as Array).append({"club_id": cid,
					"text": "(fixtures today)"})
		else:
			(out["lines"] as Array).append("You marked %s v %s to Watch."
				% [_club_name(home), _club_name(away)])


static func _played_today(save: LeagueSave, season: LeagueSeason, date: String,
		out: Dictionary) -> void:
	var seen := {}
	for fx in season.record.fixtures.on(date):
		if str(fx.get("status", "")) != "played" or int(fx.get("watched", 0)) != 1:
			continue
		for club in [str(fx.get("home_club_id", "")), str(fx.get("away_club_id", ""))]:
			if seen.has(club) or not LeagueInterest.follows(save, club):
				continue
			seen[club] = true
			(out["rows"] as Array).append({"club_id": club, "text": "played today."})


static func _news(save: LeagueSave, date: String, out: Dictionary) -> void:
	var grouped := {}
	var order: Array = []
	for row in LeagueInterestEvent.unviewed(save, date):
		var club := str(row.get("club_id", ""))
		if not grouped.has(club):
			grouped[club] = []
			order.append(club)
		var headline := str(row.get("kind", "")).to_upper()
		var subkind := str(row.get("subkind", ""))
		if subkind != "":
			headline += " · " + subkind.to_upper()
		(grouped[club] as Array).append(headline)
	for club in order:
		(out["rows"] as Array).append({"club_id": str(club),
			"text": " · ".join(PackedStringArray(grouped[club]))})


static func _manual(save: LeagueSave, out: Dictionary) -> void:
	(out["lines"] as Array).append("You opened this screen manually. Auto advance is active for")
	for club in LeagueInterest.ids(save):
		(out["rows"] as Array).append({"club_id": club, "text": ""})


static func _club_name(club_id: String) -> String:
	var found := PLRepository.shared().club_name(club_id)
	return found if found != "" else club_id
