class_name DevelopmentFamilies
extends RefCounted


const PACE := "pace_physic"
const FINISH := "finish_dribble"
const PASS := "pass_vision"
const DEFEND := "defend_mental"
const GLOVES := "gloves"

const ORDER := [PACE, FINISH, PASS, DEFEND, GLOVES]

const OFFSET := {
	PACE: -2.0,
	FINISH: 0.0,
	PASS: 1.0,
	DEFEND: 1.5,
	GLOVES: 1.0,
}

const MEMBERS := {
	PACE: ["acceleration", "sprint_speed", "agility", "balance", "stamina", "strength",
		"jumping"],
	FINISH: ["finishing", "shot_power", "long_shots", "volleys", "penalties", "dribbling",
		"ball_control"],
	PASS: ["short_passing", "long_passing", "crossing", "curve", "fk_accuracy", "vision"],
	DEFEND: ["marking_awareness", "standing_tackle", "sliding_tackle", "interceptions",
		"heading_accuracy", "aggression", "positioning", "reactions", "composure"],
	GLOVES: ["gk_diving", "gk_handling", "gk_kicking", "gk_positioning", "gk_reflexes"],
}

const LABEL := {
	PACE: "PACE & PHY",
	FINISH: "FIN & DRI",
	PASS: "PAS & VIS",
	DEFEND: "DEF & MEN",
	GLOVES: "GLOVES",
}


static var _family_of: Dictionary = {}


static func family_of(key: String) -> String:
	if _family_of.is_empty():
		for family in ORDER:
			for member in MEMBERS[family]:
				_family_of[str(member)] = str(family)
	return str(_family_of.get(key, ""))


static func keys() -> Array:
	var out: Array = []
	for family in ORDER:
		out.append_array(MEMBERS[family])
	return out


static func offset(family: String) -> float:
	return float(OFFSET.get(family, 0.0))


static func frozen(key: String, role: String) -> bool:
	return role != "GK" and family_of(key) == GLOVES


static func families_for(role: String) -> Array:
	if role == "GK":
		return [GLOVES, PACE, FINISH, PASS, DEFEND]
	return [PACE, FINISH, PASS, DEFEND]


static func average(subs: Dictionary, family: String) -> int:
	var members: Array = MEMBERS.get(family, [])
	if members.is_empty():
		return 0
	var total := 0
	for key in members:
		total += int(subs.get(key, 0))
	return int(round(float(total) / float(members.size())))
