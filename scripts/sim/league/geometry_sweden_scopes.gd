class_name GeometrySwedenScopes
extends RefCounted


const ID := "C-GEOM-31"
const FORMAT := "sweden_playoff"
const LOWER := {"clubs": 16, "matchdays": 30, "promotion_places": 2,
	"promotion_playoff_places": 2, "floor_places": 2, "relegation_places": 0}
const UPPER := {"clubs": 16, "matchdays": 30, "relegation_places": 2,
	"relegation_playoff_places": 1}


static func ladder_breaches(active_leagues: Array) -> Array:
	var found: Array = []
	for pair in LeagueTiers.pairs(active_leagues):
		var bottom := str((pair as Array)[1])
		if not LeagueRulesStore.shipped(bottom):
			continue
		var lower := LeagueRules.read(bottom)
		if str(lower.get("playoff_format", "")) != FORMAT:
			continue
		var upper := LeagueRules.read(str((pair as Array)[0]))
		if not _declares(lower, LOWER) or not _declares(upper, UPPER):
			found.append(SeasonGeometryConstraints.breach(ID,
				"%s is not the 16-club two-plus-two play-off under a two-plus-one drop"
				% bottom))
	return found


static func _declares(rules: Dictionary, want: Dictionary) -> bool:
	for key in want.keys():
		if int(rules.get(str(key), 0)) != int(want[key]):
			return false
	return true
