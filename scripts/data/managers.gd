class_name ManagerData
extends RefCounted


const DEFAULT := {
	"reactive": 0.55,
	"stubborn": 0.50,
	"risk": 0.50,
	"patience": 0.52,
	"sub_style": 0.50,
	"levers": ["mentality", "press", "formation"],
	"formation": "4-2-3-1",
	"mentality": "balanced",
	"trait": "steady hand",
}


const PROFILES := {
	"ENG-MUN1": {"reactive": 0.62, "stubborn": 0.44, "risk": 0.58, "patience": 0.48, "sub_style": 0.55,
		"levers": ["mentality", "press", "formation", "width"], "formation": "4-2-3-1", "mentality": "positive",
		"trait": "front-foot, switches shape early"},
	"ENG-MCI1": {"reactive": 0.52, "stubborn": 0.64, "risk": 0.50, "patience": 0.66, "sub_style": 0.42,
		"levers": ["mentality", "tempo", "press", "set_piece"], "formation": "4-3-3", "mentality": "positive",
		"trait": "controls tempo, hates losing control"},
	"ENG-ARS1": {"reactive": 0.58, "stubborn": 0.50, "risk": 0.55, "patience": 0.55, "sub_style": 0.50,
		"levers": ["mentality", "press", "line", "set_piece", "marking"], "formation": "4-3-3", "mentality": "positive",
		"trait": "high line, set-piece detail", "marking": "man"},
	"ENG-AVL1": {"reactive": 0.70, "stubborn": 0.34, "risk": 0.60, "patience": 0.42, "sub_style": 0.62,
		"levers": ["formation", "mentality", "press", "width"], "formation": "4-4-2", "mentality": "balanced",
		"trait": "shifts shape mid-game"},
	"ENG-BOU1": {"reactive": 0.74, "stubborn": 0.28, "risk": 0.62, "patience": 0.40, "sub_style": 0.46,
		"levers": ["press", "line", "mentality", "press_trigger", "marking"], "formation": "4-2-3-1", "mentality": "positive",
		"trait": "relentless presser", "press_trigger": "high", "marking": "man"},
	"ENG-BRE1": {"reactive": 0.48, "stubborn": 0.56, "risk": 0.44, "patience": 0.58, "sub_style": 0.52,
		"levers": ["set_piece", "formation", "tempo"], "formation": "4-2-3-1", "mentality": "balanced",
		"trait": "organised, set-piece focused"},
	"ENG-BHA1": {"reactive": 0.66, "stubborn": 0.38, "risk": 0.58, "patience": 0.46, "sub_style": 0.56,
		"levers": ["press", "tempo", "formation"], "formation": "4-2-3-1", "mentality": "positive",
		"trait": "brave build-up, quick to react"},
	"ENG-COV1": {"reactive": 0.58, "stubborn": 0.44, "risk": 0.56, "patience": 0.50, "sub_style": 0.54,
		"levers": ["mentality", "tempo", "press"], "formation": "4-2-3-1", "mentality": "balanced",
		"trait": "front-foot, plays through midfield"},
	"ENG-CHE1": {"reactive": 0.60, "stubborn": 0.48, "risk": 0.56, "patience": 0.52, "sub_style": 0.58,
		"levers": ["mentality", "tempo", "press"], "formation": "4-2-3-1", "mentality": "positive",
		"trait": "possession with intent"},
	"ENG-CRY1": {"reactive": 0.64, "stubborn": 0.42, "risk": 0.54, "patience": 0.48, "sub_style": 0.52,
		"levers": ["formation", "press", "line", "marking"], "formation": "3-5-2", "mentality": "balanced",
		"trait": "back three, wing-back press", "marking": "man"},
	"ENG-EVE1": {"reactive": 0.50, "stubborn": 0.56, "risk": 0.42, "patience": 0.58, "sub_style": 0.46,
		"levers": ["line", "mentality", "set_piece"], "formation": "4-2-3-1", "mentality": "cautious",
		"trait": "compact, waits for his moment"},
	"ENG-FUL1": {"reactive": 0.56, "stubborn": 0.48, "risk": 0.50, "patience": 0.54, "sub_style": 0.50,
		"levers": ["width", "tempo", "press"], "formation": "4-2-3-1", "mentality": "balanced",
		"trait": "wide, patient circulation"},
	"ENG-LEE1": {"reactive": 0.52, "stubborn": 0.52, "risk": 0.50, "patience": 0.56, "sub_style": 0.48,
		"levers": ["tempo", "width", "press"], "formation": "4-2-3-1", "mentality": "balanced",
		"trait": "front-foot Championship habits"},
	"ENG-LIV1": {"reactive": 0.58, "stubborn": 0.50, "risk": 0.58, "patience": 0.52, "sub_style": 0.54,
		"levers": ["press", "mentality", "tempo", "press_trigger", "marking"], "formation": "4-3-3", "mentality": "positive",
		"trait": "counter-press, vertical", "press_trigger": "high", "marking": "man"},
	"ENG-NEW1": {"reactive": 0.54, "stubborn": 0.50, "risk": 0.52, "patience": 0.55, "sub_style": 0.50,
		"levers": ["press", "width", "set_piece", "press_trigger", "marking"], "formation": "4-3-3", "mentality": "balanced",
		"trait": "physical, wide overloads", "press_trigger": "high", "marking": "man"},
	"ENG-NFO1": {"reactive": 0.40, "stubborn": 0.68, "risk": 0.36, "patience": 0.66, "sub_style": 0.38,
		"levers": ["line", "time_wasting", "formation"], "formation": "4-4-2", "mentality": "cautious",
		"trait": "stubborn low block"},
	"ENG-SUN1": {"reactive": 0.60, "stubborn": 0.45, "risk": 0.54, "patience": 0.50, "sub_style": 0.52,
		"levers": ["press", "tempo", "mentality"], "formation": "4-2-3-1", "mentality": "balanced",
		"trait": "young legs, high energy"},
	"ENG-TOT1": {"reactive": 0.62, "stubborn": 0.44, "risk": 0.56, "patience": 0.48, "sub_style": 0.58,
		"levers": ["set_piece", "press", "formation", "press_trigger"], "formation": "4-2-3-1", "mentality": "positive",
		"trait": "set-piece coach, front-foot", "press_trigger": "high", "marking": "man"},
	"ENG-HUL1": {"reactive": 0.46, "stubborn": 0.56, "risk": 0.46, "patience": 0.58, "sub_style": 0.48,
		"levers": ["press", "formation", "set_piece"], "formation": "4-2-3-1", "mentality": "balanced",
		"trait": "physical, presses in bursts"},
	"ENG-IPS1": {"reactive": 0.60, "stubborn": 0.46, "risk": 0.54, "patience": 0.52, "sub_style": 0.52,
		"levers": ["press", "width", "tempo"], "formation": "4-2-3-1", "mentality": "positive",
		"trait": "wide overloads, brave press"},
}

const CUSTOM_SOURCE := "custom"
const CUSTOM_TEXT := ["levers", "mentality", "trait", "press_trigger", "marking", "formation"]

const REQUIRED := ["name", "reactive", "stubborn", "risk", "patience", "sub_style", "levers", "formation", "mentality", "trait"]


static func profile(club_id: String) -> Dictionary:
	var out: Dictionary = DEFAULT.duplicate(true)
	var data: Dictionary = TeamData.get_team(club_id)
	var custom := is_custom(data)
	if PROFILES.has(club_id) and not custom:
		out.merge(PROFILES[club_id].duplicate(true), true)
	if custom:
		_custom(out, data.get("formation_profile", {}))
	out["name"] = str(data.get("manager", "The manager"))
	out["club"] = str(data.get("short", club_id))
	out["levers"] = (out["levers"] as Array).duplicate()
	out["preferred_formation"] = str(data.get("preferred_formation", ""))
	out["second_formation"] = str(data.get("second_formation", ""))
	out["formation_source"] = str(data.get("formation_source", ""))
	if str(out["preferred_formation"]) == "":
		out["preferred_formation"] = str(out["formation"])
	for key in ["reactive", "stubborn", "risk", "patience", "sub_style"]:
		if data.has("formation_profile") and (data["formation_profile"] as Dictionary).has(key):
			out[key] = float(data["formation_profile"][key])
	return out


static func _custom(out: Dictionary, persona: Variant) -> void:
	if not persona is Dictionary:
		return
	for key in CUSTOM_TEXT:
		if (persona as Dictionary).has(key):
			out[key] = persona[key]


static func is_custom(data: Dictionary) -> bool:
	return str(data.get("formation_source", "")) == CUSTOM_SOURCE


static func has_persona(club_id: String) -> bool:
	return PROFILES.has(club_id) and not is_custom(TeamData.get_team(club_id))


static func has_full_profile(p: Dictionary) -> bool:
	for key in REQUIRED:
		if not p.has(key):
			return false
	return true


static func trait_line(club_id: String) -> String:
	return str(profile(club_id).get("trait", ""))
