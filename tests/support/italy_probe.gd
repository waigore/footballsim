class_name TestItalyProbe
extends RefCounted


static func allow_breach(allow: bool) -> void:
	SeasonGeometryConstraints.assert_on_breach = allow


static func create_season(name: String, mode: String, advance: String, seed: int,
		chain: Array):
	return TestPristineSeasons.create(name, mode, advance, seed, chain)


static func create_cups(name: String, mode: String, advance: String, seed: int,
		chain: Array):
	return TestPristineSeasons.create(name, mode, advance, seed, chain, true, ["Italy"])


static func settle_apply(season) -> Dictionary:
	return SeasonSettle.apply(season)


static func stored_payload(season) -> Dictionary:
	return SeasonSettle.stored_payload(season)


static func archive_write(season, index: int) -> Dictionary:
	return SeasonArchive.write(season, index)


static func archive_table(index: int, competition_id: String) -> Array:
	return SeasonArchive.table(index, competition_id)


static func rollover_apply(season) -> Dictionary:
	return SeasonRollover.apply(season)


static func playoff_build(season, competition_id: String) -> Dictionary:
	return LeaguePlayoffs.build(season, competition_id)


static func competition_of(club_id: String) -> String:
	return LeaguePyramid.competition_of(club_id)


static func tier_below(competition_id: String) -> String:
	return LeagueTiers.below(competition_id)


static func cup_rows(country: String, index: int, winners: Dictionary,
		runners: Dictionary) -> Array:
	return LeagueCupPoolRows.for_country(country, index, winners, runners)


static func project(season, competition_id: String) -> Dictionary:
	return CompetitionProjection.project(season, competition_id)


static func geometry_scan(scope: String) -> Dictionary:
	return SeasonGeometryConstraints.scan(scope)
