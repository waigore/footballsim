class_name TeamData
extends RefCounted


const REFEREE := "M. OLIVER"

const FIXTURE := {
	"home": "ENG-MUN1",
	"away": "ENG-MCI1",
	"stadium": "OLD TRAFFORD",
	"city": "MANCHESTER",
	"competition": "PREMIER LEAGUE",
	"attendance": 74197,
	"kickoff": "20:00",
}


const CANONICAL_ROLES := [
	"GK", "RB", "RCB", "CB", "LCB", "LB", "RDM", "LDM", "RW", "CAM", "LW", "ST",
]

const DEFAULT_FORMATION := "4-2-3-1"

const DEFENDER_JOBS := ["RB", "LB", "RCB", "CB", "LCB"]
const FORWARD_JOBS := ["ST", "CF"]

const FORMATIONS := {
	"4-2-3-1": [
		{"job": "GK", "pos": Vector2(0.035, 0.50)},
		{"job": "RB", "pos": Vector2(0.24, 0.86)},
		{"job": "RCB", "pos": Vector2(0.155, 0.61)},
		{"job": "LCB", "pos": Vector2(0.155, 0.39)},
		{"job": "LB", "pos": Vector2(0.24, 0.14)},
		{"job": "RDM", "pos": Vector2(0.33, 0.58)},
		{"job": "LDM", "pos": Vector2(0.33, 0.42)},
		{"job": "RW", "pos": Vector2(0.60, 0.87)},
		{"job": "CAM", "pos": Vector2(0.545, 0.50)},
		{"job": "LW", "pos": Vector2(0.60, 0.13)},
		{"job": "ST", "pos": Vector2(0.715, 0.50)},
	],
	"4-3-3": [
		{"job": "GK", "pos": Vector2(0.035, 0.50)},
		{"job": "RB", "pos": Vector2(0.24, 0.86)},
		{"job": "RCB", "pos": Vector2(0.155, 0.61)},
		{"job": "LCB", "pos": Vector2(0.155, 0.39)},
		{"job": "LB", "pos": Vector2(0.24, 0.14)},
		{"job": "RDM", "pos": Vector2(0.33, 0.58)},
		{"job": "LDM", "pos": Vector2(0.33, 0.42)},
		{"job": "CAM", "pos": Vector2(0.52, 0.50)},
		{"job": "RW", "pos": Vector2(0.66, 0.87)},
		{"job": "LW", "pos": Vector2(0.66, 0.13)},
		{"job": "ST", "pos": Vector2(0.73, 0.50)},
	],
	"4-4-2": [
		{"job": "GK", "pos": Vector2(0.035, 0.50)},
		{"job": "RB", "pos": Vector2(0.24, 0.86)},
		{"job": "RCB", "pos": Vector2(0.155, 0.61)},
		{"job": "LCB", "pos": Vector2(0.155, 0.39)},
		{"job": "LB", "pos": Vector2(0.24, 0.14)},
		{"job": "RW", "pos": Vector2(0.52, 0.88)},
		{"job": "RDM", "pos": Vector2(0.38, 0.58)},
		{"job": "LDM", "pos": Vector2(0.38, 0.42)},
		{"job": "LW", "pos": Vector2(0.52, 0.12)},
		{"job": "ST", "pos": Vector2(0.70, 0.36)},
		{"job": "ST", "pos": Vector2(0.70, 0.64)},
	],
	"4-1-4-1": [
		{"job": "GK", "pos": Vector2(0.035, 0.50)},
		{"job": "RB", "pos": Vector2(0.24, 0.86)},
		{"job": "RCB", "pos": Vector2(0.155, 0.61)},
		{"job": "LCB", "pos": Vector2(0.155, 0.39)},
		{"job": "LB", "pos": Vector2(0.24, 0.14)},
		{"job": "RDM", "pos": Vector2(0.30, 0.50)},
		{"job": "LDM", "pos": Vector2(0.45, 0.58)},
		{"job": "CAM", "pos": Vector2(0.45, 0.42)},
		{"job": "RW", "pos": Vector2(0.62, 0.86)},
		{"job": "LW", "pos": Vector2(0.62, 0.14)},
		{"job": "ST", "pos": Vector2(0.74, 0.50)},
	],
	"3-5-2": [
		{"job": "GK", "pos": Vector2(0.035, 0.50)},
		{"job": "RCB", "pos": Vector2(0.16, 0.66)},
		{"job": "CB", "pos": Vector2(0.15, 0.50)},
		{"job": "LCB", "pos": Vector2(0.16, 0.34)},
		{"job": "RB", "pos": Vector2(0.38, 0.90)},
		{"job": "LB", "pos": Vector2(0.38, 0.10)},
		{"job": "RDM", "pos": Vector2(0.34, 0.56)},
		{"job": "LDM", "pos": Vector2(0.34, 0.44)},
		{"job": "CAM", "pos": Vector2(0.54, 0.50)},
		{"job": "ST", "pos": Vector2(0.75, 0.40)},
		{"job": "ST", "pos": Vector2(0.75, 0.60)},
	],
	"5-3-2": [
		{"job": "GK", "pos": Vector2(0.035, 0.50)},
		{"job": "RB", "pos": Vector2(0.22, 0.88)},
		{"job": "RCB", "pos": Vector2(0.15, 0.66)},
		{"job": "CB", "pos": Vector2(0.15, 0.50)},
		{"job": "LCB", "pos": Vector2(0.15, 0.34)},
		{"job": "LB", "pos": Vector2(0.22, 0.12)},
		{"job": "RDM", "pos": Vector2(0.38, 0.58)},
		{"job": "LDM", "pos": Vector2(0.38, 0.42)},
		{"job": "CAM", "pos": Vector2(0.55, 0.50)},
		{"job": "ST", "pos": Vector2(0.75, 0.40)},
		{"job": "ST", "pos": Vector2(0.75, 0.60)},
	],
	"3-4-2-1": [
		{"job": "GK", "pos": Vector2(0.035, 0.50)},
		{"job": "RCB", "pos": Vector2(0.16, 0.66)},
		{"job": "CB", "pos": Vector2(0.15, 0.50)},
		{"job": "LCB", "pos": Vector2(0.16, 0.34)},
		{"job": "RB", "pos": Vector2(0.38, 0.88)},
		{"job": "RDM", "pos": Vector2(0.36, 0.56)},
		{"job": "LDM", "pos": Vector2(0.36, 0.44)},
		{"job": "LB", "pos": Vector2(0.38, 0.12)},
		{"job": "CAM", "pos": Vector2(0.57, 0.68)},
		{"job": "CAM", "pos": Vector2(0.57, 0.32)},
		{"job": "ST", "pos": Vector2(0.76, 0.50)},
	],
	"3-4-3": [
		{"job": "GK", "pos": Vector2(0.035, 0.50)},
		{"job": "RCB", "pos": Vector2(0.16, 0.66)},
		{"job": "CB", "pos": Vector2(0.15, 0.50)},
		{"job": "LCB", "pos": Vector2(0.16, 0.34)},
		{"job": "RB", "pos": Vector2(0.38, 0.88)},
		{"job": "RDM", "pos": Vector2(0.36, 0.56)},
		{"job": "LDM", "pos": Vector2(0.36, 0.44)},
		{"job": "LB", "pos": Vector2(0.38, 0.12)},
		{"job": "RW", "pos": Vector2(0.64, 0.82)},
		{"job": "ST", "pos": Vector2(0.75, 0.50)},
		{"job": "LW", "pos": Vector2(0.64, 0.18)},
	],
	"3-4-1-2": [
		{"job": "GK", "pos": Vector2(0.035, 0.50)},
		{"job": "RCB", "pos": Vector2(0.16, 0.66)},
		{"job": "CB", "pos": Vector2(0.15, 0.50)},
		{"job": "LCB", "pos": Vector2(0.16, 0.34)},
		{"job": "RB", "pos": Vector2(0.38, 0.88)},
		{"job": "RDM", "pos": Vector2(0.36, 0.56)},
		{"job": "LDM", "pos": Vector2(0.36, 0.44)},
		{"job": "LB", "pos": Vector2(0.38, 0.12)},
		{"job": "CAM", "pos": Vector2(0.55, 0.50)},
		{"job": "ST", "pos": Vector2(0.75, 0.38)},
		{"job": "ST", "pos": Vector2(0.75, 0.62)},
	],
	"4-2-2-2": [
		{"job": "GK", "pos": Vector2(0.035, 0.50)},
		{"job": "RB", "pos": Vector2(0.24, 0.86)},
		{"job": "RCB", "pos": Vector2(0.155, 0.61)},
		{"job": "LCB", "pos": Vector2(0.155, 0.39)},
		{"job": "LB", "pos": Vector2(0.24, 0.14)},
		{"job": "RDM", "pos": Vector2(0.36, 0.58)},
		{"job": "LDM", "pos": Vector2(0.36, 0.42)},
		{"job": "RW", "pos": Vector2(0.55, 0.80)},
		{"job": "LW", "pos": Vector2(0.55, 0.20)},
		{"job": "ST", "pos": Vector2(0.74, 0.38)},
		{"job": "ST", "pos": Vector2(0.74, 0.62)},
	],
	"4-3-2-1": [
		{"job": "GK", "pos": Vector2(0.035, 0.50)},
		{"job": "RB", "pos": Vector2(0.24, 0.86)},
		{"job": "RCB", "pos": Vector2(0.155, 0.61)},
		{"job": "LCB", "pos": Vector2(0.155, 0.39)},
		{"job": "LB", "pos": Vector2(0.24, 0.14)},
		{"job": "RDM", "pos": Vector2(0.34, 0.58)},
		{"job": "LDM", "pos": Vector2(0.34, 0.42)},
		{"job": "CAM", "pos": Vector2(0.49, 0.50)},
		{"job": "RW", "pos": Vector2(0.61, 0.74)},
		{"job": "LW", "pos": Vector2(0.61, 0.26)},
		{"job": "ST", "pos": Vector2(0.75, 0.50)},
	],
	"4-3-1-2": [
		{"job": "GK", "pos": Vector2(0.035, 0.50)},
		{"job": "RB", "pos": Vector2(0.24, 0.86)},
		{"job": "RCB", "pos": Vector2(0.155, 0.61)},
		{"job": "LCB", "pos": Vector2(0.155, 0.39)},
		{"job": "LB", "pos": Vector2(0.24, 0.14)},
		{"job": "RDM", "pos": Vector2(0.34, 0.58)},
		{"job": "LDM", "pos": Vector2(0.34, 0.42)},
		{"job": "CAM", "pos": Vector2(0.53, 0.50)},
		{"job": "CAM", "pos": Vector2(0.62, 0.50)},
		{"job": "ST", "pos": Vector2(0.76, 0.38)},
		{"job": "ST", "pos": Vector2(0.76, 0.62)},
	],
}

const FORMATION_LABELS := {
	"4-2-3-1": "4-2-3-1",
	"4-2-3-1 wide": "4-2-3-1",
	"4-2-3-1 narrow": "4-2-3-1",
	"4-3-3": "4-3-3",
	"4-3-3 attacking": "4-3-3",
	"4-3-3 defending": "4-3-3",
	"4-3-3 false 9": "4-3-3",
	"4-4-2": "4-4-2",
	"4-4-2 classic": "4-4-2",
	"4-4-2 flat": "4-4-2",
	"4-1-4-1": "4-1-4-1",
	"4-1-4-1 attacking": "4-1-4-1",
	"3-5-2": "3-5-2",
	"3-5-2 flat": "3-5-2",
	"3-5-2 attacking": "3-5-2",
	"5-3-2": "5-3-2",
	"5-3-2 flat": "5-3-2",
	"3-4-2-1": "3-4-2-1",
	"3-4-2-1 narrow": "3-4-2-1",
	"3-4-3": "3-4-3",
	"3-4-3 wide": "3-4-3",
	"3-4-1-2": "3-4-1-2",
	"4-2-2-2": "4-2-2-2",
	"4-2-2-2 narrow": "4-2-2-2",
	"4-3-2-1": "4-3-2-1",
	"4-3-1-2": "4-3-1-2",
}

const FALLBACK_SLOTS := {
	"CB": Vector2(0.155, 0.5),
	"CDM": Vector2(0.33, 0.5),
	"CM": Vector2(0.36, 0.5),
	"LM": Vector2(0.6, 0.5),
	"RM": Vector2(0.6, 0.5),
	"LW": Vector2(0.6, 0.2),
	"RW": Vector2(0.6, 0.2),
	"CAM": Vector2(0.55, 0.5),
	"ST": Vector2(0.715, 0.5),
	"GK": Vector2(0.035, 0.5),
}


static func team_ids(competition_id: String = "") -> Array:
	return PLRepository.shared().club_ids(competition_id)

static func get_team(id: String) -> Dictionary:
	return PLRepository.shared().team(id)

static func other(id: String) -> String:
	return "ENG-MCI1" if id == "ENG-MUN1" else "ENG-MUN1"


static func catalogue_ids() -> Array:
	return FORMATIONS.keys()

static func is_catalogue(formation: String) -> bool:
	return FORMATIONS.has(formation)

static func shirts(formation: String) -> Array:
	return FORMATIONS.get(formation, FORMATIONS[DEFAULT_FORMATION])

static func shirt_count(formation: String) -> int:
	return shirts(formation).size()

static func jobs(formation: String) -> Array:
	var out: Array = []
	for shirt in shirts(formation):
		out.append(str((shirt as Dictionary).get("job", "")))
	return out

static func shirt_job(formation: String, index: int) -> String:
	var list: Array = shirts(formation)
	if index < 0 or index >= list.size():
		return ""
	return str((list[index] as Dictionary).get("job", ""))

static func slot_at(formation: String, index: int) -> Vector2:
	var list: Array = shirts(formation)
	if index < 0 or index >= list.size():
		return Vector2(0.3, 0.5)
	return (list[index] as Dictionary).get("pos", Vector2(0.3, 0.5))

static func shirt_for(formation: String, role: String, taken: Dictionary) -> int:
	var list: Array = shirts(formation)
	for i in range(list.size()):
		if taken.has(i):
			continue
		if str((list[i] as Dictionary).get("job", "")) == role:
			return i
	return -1

static func role_slot(formation: String, role: String) -> Vector2:
	var list: Array = shirts(formation)
	for shirt in list:
		if str(shirt.get("job", "")) == role:
			return shirt.get("pos", Vector2(0.3, 0.5))
	return FALLBACK_SLOTS.get(role, Vector2(0.3, 0.5))

static func slots(formation: String) -> Dictionary:
	var out := {}
	for shirt in shirts(formation):
		var job := str(shirt.get("job", ""))
		if not out.has(job):
			out[job] = shirt.get("pos", Vector2(0.3, 0.5))
	return out

static func formation_slot(team: Dictionary, role: String) -> Vector2:
	return formation_slot_for(str(team.get("formation", DEFAULT_FORMATION)), role)

static func formation_slot_for(formation: String, role: String) -> Vector2:
	return role_slot(formation, role)


static func line_counts(formation: String) -> Dictionary:
	var parts: Array = formation.split("-")
	if parts.size() < 3:
		return {"def": 0, "mid": 0, "fwd": 0, "ok": false}
	var def := int(parts[0])
	var mid := 0
	for i in range(1, parts.size() - 1):
		mid += int(parts[i])
	var fwd := int(parts[parts.size() - 1])
	return {"def": def, "mid": mid, "fwd": fwd, "ok": def + mid + fwd == 10}

static func map_label(raw: String) -> String:
	var label := raw.strip_edges().to_lower()
	if FORMATION_LABELS.has(label):
		return str(FORMATION_LABELS[label])
	if FORMATIONS.has(label):
		return label
	var want := line_counts(label)
	if not bool(want.get("ok", false)):
		return DEFAULT_FORMATION
	var best := DEFAULT_FORMATION
	var best_gap := 2147483647
	for id in catalogue_ids():
		var have := line_counts(str(id))
		var gap := absi(int(have["def"]) - int(want["def"])) \
			+ absi(int(have["mid"]) - int(want["mid"])) \
			+ absi(int(have["fwd"]) - int(want["fwd"]))
		if gap < best_gap:
			best_gap = gap
			best = str(id)
	return best
