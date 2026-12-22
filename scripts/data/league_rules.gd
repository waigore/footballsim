class_name LeagueRules
extends RefCounted


const TEMPLATES := LeagueRulesTemplates.TEMPLATES
const DEFAULTS := LeagueRulesTemplates.DEFAULTS
const CALENDAR_MODES := LeagueRulesTemplates.CALENDAR_MODES


static func defaults(calendar_mode: String = "generated", _advance_mode: String = "",
		competition_id: String = "PL") -> Dictionary:
	return LeagueRulesTemplates.defaults(calendar_mode, "", competition_id)


static func template(competition_id: String) -> Dictionary:
	return LeagueRulesTemplates.template(competition_id)


static func template_from(competition_id: String, stored: Dictionary) -> Dictionary:
	return LeagueRulesTemplates.template_from(competition_id, stored)


static func read(competition_id: String = "") -> Dictionary:
	return LeagueRulesStore.read(competition_id)


static func read_all() -> Dictionary:
	return LeagueRulesStore.read_all()


static func normalize(raw: Dictionary) -> Dictionary:
	return LeagueRulesStore.normalize(raw)


static func write(competition_id: String, rules: Dictionary) -> bool:
	return LeagueRulesStore.write(competition_id, rules)


static func migrate(default_competition: String = "") -> void:
	LeagueRulesMigrate.run(default_competition)


static func points(goals_for: int, goals_against: int, rules: Dictionary) -> int:
	if goals_for > goals_against:
		return int(rules.get("win_points", 3))
	if goals_for == goals_against:
		return int(rules.get("draw_points", 1))
	return 0


static func zone(position: int, rules: Dictionary) -> String:
	var ucl := int(rules.get("ucl_places", 4))
	var uel := int(rules.get("uel_places", 1))
	var uecl := int(rules.get("uecl_places", 1))
	var euro_playoff := int(rules.get("europe_playoff_places", 0))
	var up := int(rules.get("promotion_places", 0))
	var up_playoff := int(rules.get("promotion_playoff_places", 0))
	var down := int(rules.get("relegation_places", 3))
	var floor_places := int(rules.get("floor_places", 0))
	var playoff := int(rules.get("relegation_playoff_places", 0))
	var playout := int(rules.get("playout_places", 0))
	var size := int(rules.get("clubs", 20))
	var finals := LeagueFinalsRules.zone(position, rules)
	if finals != "":
		return finals
	if up > 0 and position <= up:
		return "promotion"
	if up > 0 and position <= up + up_playoff:
		return "playoff"
	if position <= ucl:
		return "ucl"
	if position <= ucl + uel:
		return "uel"
	if position <= ucl + uel + uecl:
		return "uecl"
	if euro_playoff > 0 and position <= ucl + uel + uecl + euro_playoff:
		return "europe_playoff"
	if down > 0 and position > size - down:
		return "relegation"
	if floor_places > 0 and position > size - floor_places:
		return "relegation"
	if playout > 0 and position > size - down - playout:
		return "playout"
	if playoff > 0 and position > size - down - playoff:
		return "barrage"
	return ""


static func zone_label(band: String) -> String:
	if band == "ucl":
		return "UCL"
	if band == "uel":
		return "UEL"
	if band == "uecl":
		return "UECL"
	if band == "europe_playoff":
		return "ECL PLAY-OFF"
	if band == "promotion":
		return "UP"
	if band == "playoff":
		return "PLO"
	if band == "barrage":
		return "BARR"
	if band == "playout":
		return "PLY"
	if band == "relegation":
		return "REL"
	if band == LeagueFinalsRules.BYE:
		return "SF BYE"
	if band == LeagueFinalsRules.ZONE:
		return "FINALS"
	return ""


static func places(rules: Dictionary) -> Dictionary:
	var ucl := int(rules.get("ucl_places", 4))
	var uel := int(rules.get("uel_places", 1))
	var uecl := int(rules.get("uecl_places", 1))
	return {
		"ucl": ucl,
		"uel": uel,
		"uecl": uecl,
		"europe_playoff": int(rules.get("europe_playoff_places", 0)),
		"promotion": int(rules.get("promotion_places", 0)),
		"playoff": int(rules.get("relegation_playoff_places", 0)),
		"playout": int(rules.get("playout_places", 0)),
		"relegation": int(rules.get("relegation_places", 3)),
		"europe": ucl + uel + uecl,
	}
