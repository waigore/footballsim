class_name MarketNorway
extends RefCounted


const ASSOCIATION := "NOR"


static func non_local_cap(competition_id: String) -> int:
	return MarketTurkey.cap("non_local_cap_by_competition", competition_id)


static func is_local(player: Dictionary, club_id: String, association: String) -> bool:
	if association == "":
		return false
	if MarketEligibility.is_association_trained(str(player.get("nationality", "")), association):
		return true
	var trained := str(player.get("reg_homegrown", ""))
	if trained == "":
		trained = str(player.get("homegrown_club_id", ""))
	if trained == "":
		return false
	if trained == club_id:
		return true
	var country := PLRepository.shared().club_country(trained)
	return MarketNationalities.association_of(country) == association
