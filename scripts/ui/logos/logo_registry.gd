class_name LogoRegistry
extends RefCounted


static func has_bespoke_club(club_id: String) -> bool:
	return ClubLogosEngSamples.has_club(club_id)


static func has_bespoke_competition(_comp_id: String) -> bool:
	return false


static func club_spec(club_id: String, club: Dictionary = {}) -> Dictionary:
	if ClubLogosEngSamples.has_club(club_id):
		return ClubLogosEngSamples.club_spec(club_id)
	var data := club
	if data.is_empty() and club_id != "":
		data = PLRepository.shared().club(club_id)
	return LogoFallback.club_spec(club_id, data)


static func competition_spec(comp_id: String, comp: Dictionary = {}) -> Dictionary:
	var data := comp
	if data.is_empty() and comp_id != "":
		data = PLRepository.shared().competition(comp_id)
	return LogoFallback.competition_spec(comp_id, data)
