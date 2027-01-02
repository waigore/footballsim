class_name LeagueStatsExplorerSpec
extends RefCounted


const GROUPS := [
	{"id": "core", "label": "CORE",
		"keys": ["pac", "sho", "pas", "dri", "def", "phy"]},
	{"id": "attacking", "label": "ATTACKING",
		"keys": ["crossing", "finishing", "heading_accuracy", "short_passing", "volleys"]},
	{"id": "skill", "label": "SKILL",
		"keys": ["dribbling", "curve", "fk_accuracy", "long_passing", "ball_control"]},
	{"id": "movement", "label": "MOVEMENT",
		"keys": ["acceleration", "sprint_speed", "agility", "reactions", "balance"]},
	{"id": "power", "label": "POWER",
		"keys": ["shot_power", "jumping", "stamina", "strength", "long_shots"]},
	{"id": "mentality", "label": "MENTALITY",
		"keys": ["aggression", "interceptions", "positioning", "vision", "penalties",
			"composure"]},
	{"id": "defending", "label": "DEFENDING",
		"keys": ["marking_awareness", "standing_tackle", "sliding_tackle"]},
	{"id": "goalkeeping", "label": "GOALKEEPING",
		"keys": ["gk_div", "gk_han", "gk_kic", "gk_ref", "gk_spd", "gk_diving",
			"gk_handling", "gk_kicking", "gk_positioning", "gk_reflexes"]},
]


static func resolve_group(state: Dictionary) -> String:
	var metric := str(state.get("player_metric", ""))
	var found := group_for(metric)
	if found != "":
		state["attr_group"] = found
		return found
	var chosen := str(state.get("attr_group", ""))
	if not _valid(chosen):
		chosen = str((GROUPS[0] as Dictionary)["id"])
		state["attr_group"] = chosen
	return chosen


static func group_for(metric_id: String) -> String:
	for raw in GROUPS:
		var entry: Dictionary = raw
		for key in entry["keys"]:
			if "player.%s" % str(key) == metric_id:
				return str(entry["id"])
	return ""


static func group_ids(group: String) -> Array:
	var out: Array = []
	for raw in GROUPS:
		var entry: Dictionary = raw
		if str(entry["id"]) != group:
			continue
		for key in entry["keys"]:
			out.append("player.%s" % str(key))
	return out


static func first_metric(group: String) -> String:
	var ids: Array = group_ids(group)
	return str(ids[0]) if not ids.is_empty() else ""


static func group_items(selected: String) -> Array:
	var out: Array = []
	for raw in GROUPS:
		var entry: Dictionary = raw
		var id := str(entry["id"])
		out.append({"id": id, "label": str(entry["label"]), "selected": id == selected})
	return out


static func _valid(group: String) -> bool:
	for raw in GROUPS:
		if str((raw as Dictionary)["id"]) == group:
			return true
	return false
