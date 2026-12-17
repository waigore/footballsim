class_name StrongestXI
extends RefCounted


const FAMILY := {
	"GK": "GK",
	"RB": "FB", "LB": "FB",
	"RCB": "CB", "LCB": "CB", "CB": "CB",
	"RDM": "PIVOT", "LDM": "PIVOT", "CDM": "PIVOT", "CM": "PIVOT",
	"RW": "WING", "LW": "WING", "RM": "WING", "LM": "WING",
	"CAM": "CAM", "ST": "ST",
}

const EXACT_BONUS := 12.0
const FAMILY_BONUS := 5.0

static func pick_in(team: Dictionary, formation: String, competition_id: String = "",
		stage: String = "") -> Array:
	return LineupSelection.pick_in(team, formation, competition_id, stage)

static func _wins(score: float, p: Dictionary, best_score: float, best: Dictionary) -> bool:
	if score != best_score:
		return score > best_score
	if best.is_empty():
		return true
	var mine := int(p.get("number", 0))
	var theirs := int(best.get("number", 0))
	if mine != theirs:
		return mine < theirs
	return str(p.get("id", "")) < str(best.get("id", ""))

static func _best(pool: Array, used: Dictionary, slot: String) -> Dictionary:
	var best := {}
	var best_score := -100000.0
	for p in pool:
		var id := str(p.get("id", ""))
		if id == "" or used.has(id):
			continue
		var role := str(p.get("role", ""))
		var score := LineupCondition.score(p)
		if role == slot:
			score += EXACT_BONUS
		elif str(FAMILY.get(role, role)) == str(FAMILY.get(slot, slot)):
			score += FAMILY_BONUS
		elif slot == "GK" or role == "GK":
			continue
		if _wins(score, p, best_score, best):
			best_score = score
			best = p
	return best
