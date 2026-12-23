class_name CustomClubPresets
extends RefCounted


const DEFAULT_PRESET := "steady_hand"
const ORDER := ["steady_hand", "high_press", "possession_control", "low_block",
	"wing_overloads", "set_piece_specialist"]
const PRESETS := {
	"high_press": {"label": "High Press", "mentality": "positive",
		"levers": ["press", "line", "mentality", "press_trigger", "marking"],
		"trait": "relentless presser", "reactive": 0.72, "stubborn": 0.32, "risk": 0.62,
		"patience": 0.40, "sub_style": 0.50, "press_trigger": "high", "marking": "man",
		"formation": "4-3-3",
		"style": {"style_possession": 0.55, "style_tempo": 0.70, "style_press": 0.85,
			"style_line": 0.75, "style_width": 0.55, "style_directness": 0.50,
			"style_crossing": 0.45, "style_aggression": 0.65}},
	"possession_control": {"label": "Possession Control", "mentality": "positive",
		"levers": ["mentality", "tempo", "press", "formation"],
		"trait": "controls tempo, hates losing control", "reactive": 0.50, "stubborn": 0.62,
		"patience": 0.66, "risk": 0.48, "sub_style": 0.42, "formation": "4-3-3",
		"style": {"style_possession": 0.85, "style_tempo": 0.45, "style_press": 0.60,
			"style_line": 0.65, "style_width": 0.60, "style_directness": 0.20,
			"style_crossing": 0.35, "style_aggression": 0.40}},
	"low_block": {"label": "Low Block", "mentality": "cautious",
		"levers": ["line", "time_wasting", "formation"], "trait": "stubborn low block",
		"reactive": 0.40, "stubborn": 0.68, "risk": 0.36, "patience": 0.66, "sub_style": 0.38,
		"formation": "4-4-2",
		"style": {"style_possession": 0.35, "style_tempo": 0.40, "style_press": 0.30,
			"style_line": 0.25, "style_width": 0.45, "style_directness": 0.70,
			"style_crossing": 0.50, "style_aggression": 0.55}},
	"wing_overloads": {"label": "Wing Overloads", "mentality": "positive",
		"levers": ["width", "tempo", "press"], "trait": "wide overloads, brave press",
		"reactive": 0.60, "stubborn": 0.46, "risk": 0.54, "patience": 0.52, "sub_style": 0.52,
		"formation": "4-2-3-1",
		"style": {"style_possession": 0.55, "style_tempo": 0.60, "style_press": 0.55,
			"style_line": 0.55, "style_width": 0.85, "style_directness": 0.45,
			"style_crossing": 0.75, "style_aggression": 0.50}},
	"set_piece_specialist": {"label": "Set-Piece Specialist", "mentality": "balanced",
		"levers": ["set_piece", "formation", "tempo"], "trait": "organised, set-piece focused",
		"reactive": 0.48, "stubborn": 0.56, "risk": 0.44, "patience": 0.58, "sub_style": 0.52,
		"formation": "4-2-3-1",
		"style": {"style_possession": 0.45, "style_tempo": 0.50, "style_press": 0.45,
			"style_line": 0.45, "style_width": 0.55, "style_directness": 0.60,
			"style_crossing": 0.65, "style_aggression": 0.60}},
}
const NEUTRAL_STYLE := {"style_possession": 0.5, "style_tempo": 0.5, "style_press": 0.5,
	"style_line": 0.5, "style_width": 0.5, "style_directness": 0.5, "style_crossing": 0.5,
	"style_aggression": 0.5}


static func preset(id: String) -> Dictionary:
	if PRESETS.has(id):
		return (PRESETS[id] as Dictionary).duplicate(true)
	var out: Dictionary = ManagerData.DEFAULT.duplicate(true)
	out["label"] = "Steady Hand"
	out["style"] = NEUTRAL_STYLE.duplicate()
	return out


static func label(id: String) -> String:
	return str(preset(id).get("label", id))


static func manager(id: String, base: Dictionary = {}) -> Dictionary:
	var spec := preset(id)
	var out := base.duplicate(true)
	for key in ["mentality", "levers", "trait"] + CustomClubSchema.PERSONALITY_KEYS:
		out[key] = spec.get(key, ManagerData.DEFAULT.get(key))
	out.erase("press_trigger")
	out.erase("marking")
	for key in ["press_trigger", "marking"]:
		if spec.has(key):
			out[key] = spec[key]
	return out


static func style(id: String) -> Dictionary:
	return (preset(id).get("style", NEUTRAL_STYLE) as Dictionary).duplicate()
