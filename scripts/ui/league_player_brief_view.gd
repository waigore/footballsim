class_name LeaguePlayerBriefView
extends RefCounted


static func build(screen: Object, season: LeagueSeasonInterest) -> Dictionary:
	var rows: Array = []
	if season != null and season.record != null:
		rows = season.record.player_interest.pending_updates()
	return {"updates": rows, "touch": bool(screen.touch)}
