class_name TestSwedenProbe
extends RefCounted


static func projection_notes(competition_id: String, rules: Dictionary) -> Array:
	return CompetitionProjectionDomestic.notes(competition_id, rules)


static func projection_entry_label(rules: Dictionary) -> String:
	return CompetitionProjectionDomestic.entry_label(rules)


static func projection_outcomes(season, competition_id: String, rules: Dictionary,
		table: Array) -> Array:
	return CompetitionProjectionDomestic.outcomes(season, competition_id, rules, table)


static func tiebreakers_pick(competition_id: String, rules: Dictionary) -> Array:
	return CompetitionProjectionTiebreakers.pick(competition_id, rules)


static func tiebreakers_sweden() -> Array:
	return CompetitionProjectionTiebreakers.SWEDEN


static func ladder_format(rules: Dictionary) -> bool:
	return LeagueLadderPlayoff.format(rules)


static func ladder_id() -> String:
	return LeagueLadderPlayoff.SWEDEN


static func ladder_runs(season, competition_id: String, format: String) -> bool:
	return LeagueLadderPlayoff.runs(season, competition_id, format)


static func ladder_build(season, competition_id: String, rules: Dictionary) -> Dictionary:
	return LeagueLadderPlayoff.build(season, competition_id, rules)


static func ladder_scoped(season, comps: Array, competition_id: String,
		rules: Dictionary) -> Dictionary:
	return SeasonCycleState.scoped(season, comps, func() -> Dictionary:
		return LeagueLadderPlayoff.build(season, competition_id, rules))


static func ladder_breaches(active_leagues: Array) -> Array:
	return GeometryPyramidScopes.ladder_breaches(active_leagues)


static func bracket_for(format: String) -> String:
	return LeaguePlayoffs.bracket_for(format)


static func playoffs_build(season, competition_id: String) -> Dictionary:
	return LeaguePlayoffs.build(season, competition_id)


static func cup_rows(country: String, index: int) -> Array:
	return LeagueCupPoolRows.for_country(country, index, {}, {})


static func cup_rebuild(season, index: int) -> Dictionary:
	return LeagueCupPools.rebuild(season, index, {}, {})


static func market_windows(label: String, country: String) -> Array:
	return MarketWindows.windows(label, country)


static func market_state(date: String, country: String) -> Dictionary:
	return MarketWindows.state(date, country)


static func bind_save(save) -> void:
	GreeceSplitHarness.bind_save(save)


static func invalidate() -> void:
	GreeceSplitHarness.invalidate()


static func projection_describe(season, competition_id: String) -> Dictionary:
	return CompetitionProjectionRules.describe(season, competition_id)


static func wiki_league_page(competition_id: String) -> Dictionary:
	return WikiLeague.page(competition_id)


static func tff_sort(competition_id: String, rows: Array, rules: Dictionary) -> Array:
	return TffHeadToHead.sort_table(competition_id, rows, rules)
