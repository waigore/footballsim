class_name CompetitionDetail
extends RefCounted


const DETAIL_FULL := "full"
const DETAIL_FAST := "fast"
const WORLD_MARK := "world"
const DETAIL_MODEL := "detail_model"

const TOGGLE := {"UEFA": "uefa", "CONMEBOL": "conmebol", "AFC": "afc"}


static func detail_of(save: Variant, competition_id: String) -> String:
	if save == null:
		return DETAIL_FULL
	var key := str(competition_id)
	if key == "":
		return DETAIL_FULL
	if save.detail_by.has(key):
		return DETAIL_FAST if str(save.detail_by[key]) == DETAIL_FAST else DETAIL_FULL
	if not is_world(save):
		return DETAIL_FULL
	if CompetitionRules.is_cup(key):
		return _cup_detail(save, key)
	if CompetitionRules.is_continental(key):
		return _continental_detail(save, key)
	return DETAIL_FULL


static func is_world(save: Variant) -> bool:
	if save == null:
		return false
	var meta: Dictionary = save.meta
	if str(meta.get(DETAIL_MODEL, "")) == "legacy":
		return false
	var mark := str(meta.get(WORLD_MARK, ""))
	if mark == "on":
		return true
	if mark == "off":
		return false
	if save.actives.is_empty():
		return false
	var present := {}
	for raw in save.actives:
		present[str(raw)] = true
	for raw in LeagueTiers.order():
		if not present.has(str(raw)):
			return false
	return true


static func _cup_detail(save: Variant, competition_id: String) -> String:
	if CustomCompetitionSchema.custom_id(competition_id) != "":
		return DETAIL_FULL
	var meta: Dictionary = save.meta
	if str(meta.get("cups", "off")) != "on":
		return DETAIL_FAST
	var row := PLRepository.shared().competition(competition_id)
	var country := str(row.get("country", ""))
	if country == "":
		return DETAIL_FAST
	var off := str(meta.get("cups_off", ""))
	if ("," + off + ",").find("," + country + ",") >= 0:
		return DETAIL_FAST
	var full := _full_set(save)
	for league_id in LeagueTiers.chain(country):
		if full.has(str(league_id)):
			return DETAIL_FULL
	return DETAIL_FAST


static func _continental_detail(save: Variant, competition_id: String) -> String:
	var confederation := CompetitionRules.confederation(competition_id)
	var toggle := str(TOGGLE.get(confederation, ""))
	var region := _region_of(confederation)
	if toggle == "" or region == "":
		return DETAIL_FULL
	if str(save.meta.get(toggle, "off")) != "on":
		return DETAIL_FAST
	return DETAIL_FULL if _has_full_region(save, region) else DETAIL_FAST


static func _region_of(confederation: String) -> String:
	for raw in LeagueRegions.regions():
		var record: Dictionary = raw
		var continental: Variant = record.get("continental", {})
		if continental is Dictionary \
				and str((continental as Dictionary).get("id", "")) == confederation:
			return str(record.get("id", ""))
	return ""


static func _full_set(save: Variant) -> Dictionary:
	var out := {}
	for raw in save.full_actives():
		out[str(raw)] = true
	return out


static func _has_full_region(save: Variant, region_id: String) -> bool:
	for raw in save.full_actives():
		var country := LeagueTiers.country_of(str(raw))
		if country != "" and LeagueRegions.region_id(country) == region_id:
			return true
	return false
