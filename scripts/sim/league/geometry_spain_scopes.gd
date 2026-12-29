class_name GeometrySpainScopes
extends RefCounted


static func is_pair(top: String, bottom: String) -> bool:
	return (top == "LL2" and bottom == "LL3") or (top == "LL3" and bottom == "LL4")


static func pyramid_breaches(active_leagues: Array) -> Array:
	var found: Array = []
	for pair in [["LL2", "LL3"], ["LL3", "LL4"]]:
		var top := str(pair[0])
		var bottom := str(pair[1])
		if not active_leagues.has(top) or not active_leagues.has(bottom):
			continue
		var top_rules := LeagueRules.read(top)
		var down := int(top_rules.get("relegation_places", 0)) \
			* maxi(int(top_rules.get("groups", 1)), 1)
		var lower := LeagueRules.read(bottom)
		var up := (int(lower.get("promotion_places", 0)) + 1) \
			* maxi(int(lower.get("groups", 1)), 1)
		if str(lower.get("playoff_format", "")) in [
				LeagueSpainLadder.PRIMERA, LeagueSpainLadder.SEGUNDA]:
			if up != down:
				found.append(SeasonGeometryConstraints.breach(
					SeasonGeometryConstraints.ID_SPAIN,
					"%s promotes %d but %s relegates %d" % [bottom, up, top, down]))
	return found
