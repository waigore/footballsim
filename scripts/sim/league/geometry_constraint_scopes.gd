class_name SeasonGeometryConstraintScopes
extends RefCounted


static func collect(scope: String) -> Array:
	match scope:
		"league":
			return LeagueGeometryScopes.membership_breaches()
		"europe":
			return GeometryEuropeScopes.europe_breaches()
		"pyramid":
			return GeometryPyramidScopes.balance_breaches(LeagueGeometryScopes.active_leagues())
		"cup":
			return GeometryCupScopes.cup_breaches()
		"split":
			return GeometrySplitScopes.split_breaches()
	return []
