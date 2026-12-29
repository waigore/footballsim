class_name ScottishSchedule
extends RefCounted


const IDS := ["SPL", "SCH", "SL1", "SL2"]
const SPLIT := ["SPL"]


static func handles(competition_id: String) -> bool:
	return IDS.has(competition_id)


static func build(mode: String, rules: Dictionary, seed: int,
		competition_id: String, align_years: int = 0) -> Array:
	return FixtureRounds.build_league(mode, rules, seed, competition_id, IDS, SPLIT, align_years)
