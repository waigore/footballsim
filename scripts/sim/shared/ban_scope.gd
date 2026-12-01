class_name BanScope
extends RefCounted


const KIND_LEAGUE := "league"
const KIND_CUP := "cup"
const KIND_UEFA := "uefa"
const KIND_NONE := ""


static func available() -> bool:
	if PLDatabase.get_db() == null:
		return false
	return not PLDatabase.row(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'league_absence';"
	).is_empty()


static func kind_of(competition_id: String) -> String:
	return BanScopeQuery.kind_of(competition_id)


static func country_of(competition_id: String) -> String:
	return BanScopeQuery.country_of(competition_id)


static func club_league(club_id: String) -> String:
	return BanScopeQuery.club_league(club_id)


static func country_of_club(club_id: String) -> String:
	return BanScopeQuery.country_of_club(club_id)


static func entered(club_id: String, competition_id: String) -> bool:
	return BanScopeQuery.entered(club_id, competition_id)


static func remaining(club_id: String, competition_id: String) -> int:
	return BanScopeQuery.remaining(club_id, competition_id)


static func next_kickoff(club_id: String, competition_id: String) -> String:
	return BanScopeQuery.next_kickoff(club_id, competition_id)


static func entered_of_kind(club_id: String, kind: String) -> Array:
	return BanScopeQuery.entered_of_kind(club_id, kind)


static func replacement(club_id: String, kind: String) -> String:
	return BanScopeQuery.replacement(club_id, kind)


static func kind_available(club_id: String, kind: String) -> bool:
	return BanScopeQuery.kind_available(club_id, kind)


static func rehome_player(player_id: String, club_id: String) -> int:
	return BanScopeRescope.rehome_player(player_id, club_id)


static func rescope_league(club_id: String) -> int:
	return BanScopeRescope.rescope_league(club_id)


static func rescope_leagues_all() -> int:
	return BanScopeRescope.rescope_leagues_all()


static func boundary() -> Dictionary:
	return BanScopeRescope.boundary()


static func rescope_player(player_id: String) -> void:
	BanScopeRescope.rescope_player(player_id)


static func _rescope_player(player_id: String, club_id: String, at_boundary: bool) -> void:
	BanScopeRescope.rescope_player_at(player_id, club_id, at_boundary)


static func _rescope_row(row: Dictionary, club_id: String, at_boundary: bool) -> void:
	BanScopeRescope.rescope_row(row, club_id, at_boundary)


static func _voided(row: Dictionary, club_id: String) -> bool:
	return BanScopeRescope.voided(row, club_id)


static func _move(player_id: String, from_competition: String, to_competition: String) -> void:
	BanScopeRescope.move(player_id, from_competition, to_competition)


static func _delete(player_id: String, competition_id: String) -> void:
	BanScopeRescope.delete(player_id, competition_id)
