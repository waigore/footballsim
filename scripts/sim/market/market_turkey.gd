class_name MarketTurkey
extends RefCounted


const ASSOCIATION := "TUR"


static func cap(key: String, competition_id: String) -> int:
	if competition_id == "":
		return -1
	var table: Variant = MarketRules.section("registration").get(key, {})
	if table is Dictionary and (table as Dictionary).has(competition_id):
		return int((table as Dictionary)[competition_id])
	return -1


static func foreign_cap(competition_id: String) -> int:
	return cap("foreign_cap_by_competition", competition_id)


static func senior_foreign_cap(competition_id: String) -> int:
	return cap("senior_foreign_cap_by_competition", competition_id)


static func domestic_min(competition_id: String) -> int:
	return cap("domestic_min_by_competition", competition_id)


static func matchday_cap(competition_id: String) -> int:
	return cap("matchday_foreign_cap_by_competition", competition_id)


static func is_foreign(nationality: String, association: String) -> bool:
	if association != ASSOCIATION:
		if nationality.strip_edges() == "":
			return false
		return not MarketNationalities.exempt(nationality, association)
	if nationality.strip_edges() == "":
		return false
	return MarketNationalities.association_of(nationality) != ASSOCIATION


static func is_domestic_player(nationality: String, association: String) -> bool:
	if association == "" or nationality.strip_edges() == "":
		return false
	return MarketNationalities.association_of(nationality) == association
