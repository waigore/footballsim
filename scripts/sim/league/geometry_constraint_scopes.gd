class_name SeasonGeometryConstraintScopes
extends RefCounted


static func collect(scope: String) -> Array:
	match scope:
		"league":
			return LeagueGeometryScopes.membership_breaches() \
				+ GeometryIsraeliScopes.league_breaches()
		"europe":
			return GeometryEuropeScopes.europe_breaches() \
				+ GeometryIsraeliScopes.access_breaches()
		"pyramid":
			var active := LeagueGeometryScopes.active_leagues()
			return GeometryPyramidScopes.balance_breaches(active) \
				+ GeometryJapanScopes.playoff_breaches(active) \
				+ GeometryKoreaScopes.playoff_breaches(active) \
				+ GeometryLinkScopes.link_breaches(active) \
				+ GeometryIsraeliScopes.pyramid_breaches()
		"cup":
			return (GeometryCupScopes.cup_breaches() + GeometryDanishCup.breaches()
				+ GeometrySwissScopes.breaches()
				+ GeometryIsraeliScopes.cup_breaches()
				+ GeometryJapanScopes.cup_breaches()
				+ GeometryKoreaScopes.cup_breaches() + GeometrySourcedCupScopes.cup_breaches())
		"split":
			return GeometrySplitScopes.split_breaches() \
				+ GeometryRulesSplitScopes.split_breaches() \
				+ GeometryIsraeliScopes.split_breaches()
	return []
