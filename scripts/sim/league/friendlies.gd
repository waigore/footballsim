class_name Friendlies
extends RefCounted


const ONE_OFF_ID := "FR"
const HOSTED_PREFIX := "FRH_"
const TOUR_AUDI := "FRA"
const TOUR_EMIRATES := "FRE"
const TOUR_ICC := "FRI"
const FILTER := "__friendly"
const META_KEY := "friendly_season"
const META_WINDOW_END := "friendly_window_end"
const WINDOW_DAYS := 14
const MIN_TIES := 3
const MAX_TIES := 5
const TARGET_TIES := 4
const FORMAT_AUDI := "audi"
const FORMAT_EMIRATES := "emirates"
const FORMAT_ICC := "icc"
const FORMAT_ONEOFF := "oneoff"


static func is_friendly(competition_id: String) -> bool:
	if competition_id == "":
		return false
	return kind(competition_id) == "friendly"


static func kind(competition_id: String) -> String:
	if competition_id == "":
		return ""
	var comp := PLRepository.shared().competition(competition_id)
	var rules: Variant = comp.get("rules", {})
	if not rules is Dictionary:
		return "league"
	return str((rules as Dictionary).get("kind", "league"))


static func rules(competition_id: String) -> Dictionary:
	var comp := PLRepository.shared().competition(competition_id)
	var data: Variant = comp.get("rules", {})
	return data if data is Dictionary else {}


static func fixture_is_friendly(fixture: Dictionary) -> bool:
	return is_friendly(str(fixture.get("competition_id", "")))


static func format(competition_id: String) -> String:
	return str(rules(competition_id).get("format", FORMAT_ONEOFF))


static func competition_ids() -> Array:
	var out: Array = []
	if PLDatabase.get_db() == null:
		return out
	for row in PLDatabase.rows("SELECT id, rules FROM competition ORDER BY id;"):
		var parsed: Variant = row.get("rules", "{}")
		var data: Variant = parsed if parsed is Dictionary else JSON.parse_string(str(parsed))
		if data is Dictionary and str((data as Dictionary).get("kind", "")) == "friendly":
			out.append(str(row.get("id", "")))
	return out


static func has_any() -> bool:
	return not competition_ids().is_empty()


static func round_name(competition_id: String, stage: String) -> String:
	if competition_id == "" or stage == "":
		return ""
	var round_rule := LeagueCup.round_rule(competition_id, stage)
	return str(round_rule.get("name", stage))


static func round_decider(competition_id: String, stage: String) -> String:
	var round_rule := LeagueCup.round_rule(competition_id, stage)
	if round_rule.has("decider"):
		return str(round_rule.get("decider", ""))
	var shape := format(competition_id)
	if shape == FORMAT_AUDI or shape == FORMAT_ICC:
		return "pens"
	return ""


static func is_knockout_fixture(fixture: Dictionary) -> bool:
	var cid := str(fixture.get("competition_id", ""))
	if not is_friendly(cid):
		return false
	if format(cid) != FORMAT_AUDI:
		return false
	return str(fixture.get("stage", "")) != ""


static func is_tour(competition_id: String) -> bool:
	return bool(rules(competition_id).get("tour", false))


static func is_hosted(competition_id: String) -> bool:
	return bool(rules(competition_id).get("hosted", false))


static func stable_hash(text: String) -> int:
	var h := 0
	for i in range(text.length()):
		h = int((h * 31 + text.unicode_at(i)) % 2147483647)
	return h


static func rng_for(seed: int, season_index: int, salt: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(seed + season_index * 7919 + stable_hash(salt))
	if rng.seed == 0:
		rng.seed = 1
	return rng


static func window_end(season: LeagueSeason) -> String:
	if season == null or season.save == null:
		return ""
	return str(season.save.meta.get(META_WINDOW_END, ""))
