class_name NewsTexFacts
extends RefCounted


static func normalize_kind(visual_kind: String, facts: Dictionary) -> String:
	var key := visual_kind.strip_edges().to_lower()
	match key:
		"transfer", "transfer_route":
			return "transfer_route"
		"match", "match_shotmap":
			return "match_shotmap" if shotmap_ok(facts) else "match_banner"
		"match_banner":
			return "match_banner"
		"manager", "dugout":
			return "dugout"
		"medical", "trophy", "milestone", "editorial":
			return key
	return "editorial"


static func shotmap_ok(facts: Dictionary) -> bool:
	if truthy(facts.get("summary_only", false)):
		return false
	if not truthy(facts.get("has_shot_map", false)):
		return false
	return valid_shots(facts).size() > 0


static func valid_shots(facts: Dictionary) -> Array:
	var raw: Variant = facts.get("shots", [])
	if not (raw is Array):
		return []
	var out: Array = []
	for item in raw:
		if not (item is Dictionary):
			continue
		var shot: Dictionary = item
		var x: Variant = shot.get("x", null)
		var y: Variant = shot.get("y", null)
		if not (x is int or x is float) or not (y is int or y is float):
			continue
		if not is_finite(float(x)) or not is_finite(float(y)):
			continue
		out.append(shot)
	return out


static func number(facts: Dictionary, key: String, fallback: float = 0.0) -> float:
	return to_number(facts.get(key, fallback), fallback)


static func truthy(value: Variant) -> bool:
	if value is bool:
		return value as bool
	if value is int or value is float:
		return float(value) != 0.0
	var text := str(value).strip_edges().to_lower()
	return text == "true" or text == "1"


static func shot_home(shot: Dictionary, facts: Dictionary) -> bool:
	var club := str(shot.get("club_id", ""))
	if club != "":
		if club == str(facts.get("home_club_id", "")):
			return true
		if club == str(facts.get("away_club_id", "")):
			return false
	var team := str(shot.get("team", "")).strip_edges().to_lower()
	if team == "away" or team == "a":
		return false
	return true


static func stats_pair(facts: Dictionary) -> Dictionary:
	if truthy(facts.get("summary_only", false)):
		return {}
	for key in ["possession", "shots", "xg"]:
		var home := number(facts, key + "_home", 0.0)
		var away := number(facts, key + "_away", 0.0)
		if (home > 0.0 or away > 0.0) and home + away > 0.0:
			return {"home": home, "away": away, "key": key}
	return {}


static func stage_count(article: Dictionary, facts: Dictionary) -> int:
	for source in [facts, article]:
		var stages: Variant = (source as Dictionary).get("stages", null)
		if stages is Array:
			return maxi((stages as Array).size(), 1)
		var count := int(to_number((source as Dictionary).get("stage_count", 0), 0.0))
		if count > 0:
			return count
	return 1


static func to_number(value: Variant, fallback: float) -> float:
	if value is int or value is float:
		return float(value) if is_finite(float(value)) else fallback
	if value is String and (value as String).strip_edges().is_valid_float():
		return (value as String).strip_edges().to_float()
	return fallback
