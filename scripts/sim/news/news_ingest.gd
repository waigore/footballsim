class_name NewsIngest
extends RefCounted


static var quiet := false


static func from_market(season_index: int, kind: String, market_key: String,
		extra: Dictionary = {}) -> int:
	return NewsIngestMarket.from_market(season_index, kind, market_key, extra)


static func from_promoted(player_id: String, club_id: String, date: String) -> int:
	return NewsIngestPeople.from_promoted(player_id, club_id, date)


static func from_youth_promotion(player_id: String, club_id: String, date: String) -> int:
	return NewsIngestPeople.from_promoted(player_id, club_id, date)


static func from_job(kind: String, date: String, club_id: String, manager_id: String,
		from_club_id: String, detail: String, job_key: String) -> int:
	return NewsIngestPeople.from_job(kind, date, club_id, manager_id, from_club_id, detail,
		job_key)


static func from_injury(save: LeagueSave, date: String, club_id: String, player_id: String,
		grade: String, days: int, due_on: String) -> int:
	return NewsIngestPeople.from_injury(save, date, club_id, player_id, grade, days, due_on)


static func from_suspension(save: LeagueSave, date: String, club_id: String,
		player_id: String, reason: String, matches: int, competition_id: String) -> int:
	return NewsIngestPeople.from_suspension(save, date, club_id, player_id, reason, matches,
		competition_id)


static func from_match(season: Variant, fx: Dictionary, events: Array) -> int:
	return NewsIngestMatch.from_match(season, fx, events)


static func from_fast_match(season: Variant, fixture: Dictionary) -> int:
	return NewsIngestMatch.from_fast_match(season, fixture)


static func from_cup_draw(season: Variant, competition_id: String, round_id: String) -> int:
	return NewsIngestMatch.from_cup_draw(season, competition_id, round_id)
