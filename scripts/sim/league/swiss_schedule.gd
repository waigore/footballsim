class_name SwissSchedule
extends RefCounted


const IDS := ["SSL", "SCL"]
const SPLIT := ["SSL"]


static func handles(competition_id: String) -> bool:
	return IDS.has(competition_id)


static func build(mode: String, rules: Dictionary, seed: int,
		competition_id: String) -> Array:
	return FixtureRounds.build_league(mode, rules, seed, competition_id, IDS, SPLIT)
