class_name AttrDefs
extends RefCounted


const GROUPS := [
	["ATTACKING", ["crossing", "finishing", "heading_accuracy", "short_passing", "volleys"]],
	["SKILL", ["dribbling", "curve", "fk_accuracy", "long_passing", "ball_control"]],
	["MOVEMENT", ["acceleration", "sprint_speed", "agility", "reactions", "balance"]],
	["POWER", ["shot_power", "jumping", "stamina", "strength", "long_shots"]],
	["MENTALITY", ["aggression", "interceptions", "positioning", "vision", "penalties", "composure"]],
	["DEFENDING", ["marking_awareness", "standing_tackle", "sliding_tackle"]],
]

const KEEPER_GROUP := ["GLOVE", ["gk_diving", "gk_handling", "gk_kicking", "gk_positioning", "gk_reflexes"]]
const KEEPER_GROUP_LABELS := ["DIV", "HAN", "KIC", "POS", "REF"]

const LABELS := {
	"crossing": "CRO", "finishing": "FIN", "heading_accuracy": "HEA",
	"short_passing": "SPA", "volleys": "VOL", "dribbling": "DRI",
	"curve": "CUR", "fk_accuracy": "FKA", "long_passing": "LPA",
	"ball_control": "CTR", "acceleration": "ACC", "sprint_speed": "SPD",
	"agility": "AGI", "reactions": "REA", "balance": "BAL",
	"shot_power": "POW", "jumping": "JUM", "stamina": "STA",
	"strength": "STR", "long_shots": "LON", "aggression": "AGR",
	"interceptions": "INT", "positioning": "POS", "vision": "VIS",
	"penalties": "PEN", "composure": "COM", "marking_awareness": "MRK",
	"standing_tackle": "STT", "sliding_tackle": "SLT", "gk_diving": "DIV",
	"gk_handling": "HAN", "gk_kicking": "KIC", "gk_positioning": "POS",
	"gk_reflexes": "REF",
}

const TITLES := {
	"crossing": "CROSSING", "finishing": "FINISHING", "heading_accuracy": "HEADING",
	"short_passing": "SHORT PASSING", "volleys": "VOLLEYS", "dribbling": "DRIBBLING",
	"curve": "CURVE", "fk_accuracy": "FREE KICKS", "long_passing": "LONG PASSING",
	"ball_control": "BALL CONTROL", "acceleration": "ACCELERATION",
	"sprint_speed": "SPRINT SPEED", "agility": "AGILITY", "reactions": "REACTIONS",
	"balance": "BALANCE", "shot_power": "SHOT POWER", "jumping": "JUMPING",
	"stamina": "STAMINA", "strength": "STRENGTH", "long_shots": "LONG SHOTS",
	"aggression": "AGGRESSION", "interceptions": "INTERCEPTIONS",
	"positioning": "POSITIONING", "vision": "VISION", "penalties": "PENALTIES",
	"composure": "COMPOSURE", "marking_awareness": "MARKING",
	"standing_tackle": "STANDING TACKLE", "sliding_tackle": "SLIDING TACKLE",
	"gk_diving": "DIVING", "gk_handling": "HANDLING", "gk_kicking": "KICKING",
	"gk_positioning": "POSITIONING", "gk_reflexes": "REFLEXES",
}

const FACE_KEYS := ["pac", "sho", "pas", "dri", "def", "phy"]
const FACE_HEADS := ["PAC", "SHO", "PAS", "DRI", "DEF", "PHY"]
const FACE_TITLES := ["PACE", "SHOOTING", "PASSING", "DRIBBLING", "DEFENDING", "PHYSICAL"]

const GLOVE_KEYS := ["div", "han", "kic", "ref", "spd"]
const GLOVE_COLUMNS := ["gk_div", "gk_han", "gk_kic", "gk_ref", "gk_spd"]
const GLOVE_LABELS := ["DIV", "HAN", "KIC", "REF", "SPD"]
const GLOVE_TITLES := ["DIVING", "HANDLING", "KICKING", "REFLEXES", "SPEED"]


static func groups(role: String) -> Array:
	if role == "GK":
		return [KEEPER_GROUP]
	return GROUPS


static func short(key: String) -> String:
	return str(LABELS.get(key, key.to_upper().substr(0, 3)))


static func title(key: String) -> String:
	return str(TITLES.get(key, key.to_upper().replace("_", " ")))
