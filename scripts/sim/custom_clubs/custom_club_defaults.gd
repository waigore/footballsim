class_name CustomClubDefaults
extends RefCounted


const NATION := "ENG"
const NAME := "New Club"
const COLOURS := {"primary": "#c8102e", "shorts": "#ffffff", "gk": "#1f7a4c",
	"pattern": "solid"}


static func build(name: String = NAME, stature: String = CustomClubStature.DEFAULT_STATURE,
		nation: String = NATION, seed: int = 0, id: String = "") -> Dictionary:
	var level := stature if CustomClubStature.ids().has(stature) else \
		CustomClubStature.DEFAULT_STATURE
	var preset := CustomClubPresets.preset(CustomClubPresets.DEFAULT_PRESET)
	var formation := str(preset.get("formation", Formations.DEFAULT_FORMATION))
	var tactics := {"formation": formation, "second_formation": ""}
	tactics.merge(CustomClubPresets.style(CustomClubPresets.DEFAULT_PRESET), true)
	var club := {
		"format": CustomClubSchema.FORMAT,
		"version": CustomClubSchema.VERSION,
		"id": id if id != "" else CustomClubSchema.new_uuid(),
		"identity": {"name": name, "short": name.substr(0, 14), "abbr": abbr(name),
			"nickname": "", "city": "", "nation": nation},
		"colours": COLOURS.duplicate(),
		"stadium": {"name": "%s Ground" % name, "capacity": CustomClubStature.capacity(level)},
		"stature": level,
		"finance_overrides": {"cash": null, "revenue_base": null, "wage_budget": null,
			"reputation": null},
		"tactics": tactics,
		"manager": CustomClubPresets.manager(CustomClubPresets.DEFAULT_PRESET,
			{"name": "Club Manager", "nation": nation, "date_of_birth": "1978-01-01"}),
		"academy": CustomClubStature.academy_defaults(level),
		"squad_seed": seed,
	}
	club["players"] = CustomClubSquad.generate(CustomClubStature.strength(level), nation,
		formation, seed)
	return club


static func abbr(name: String) -> String:
	var letters := ""
	for word in name.to_upper().split(" ", false):
		var regex := RegEx.create_from_string("[A-Z]")
		var hit := regex.search(word)
		if hit != null:
			letters += hit.get_string()
	if letters.length() < 2:
		var compact := RegEx.create_from_string("[^A-Z]").sub(name.to_upper(), "", true)
		letters = (compact + "XX").substr(0, 3)
	return letters.substr(0, 4)


static func regenerate(club: Dictionary, strength: int) -> Dictionary:
	var out := club.duplicate(true)
	var identity: Dictionary = out.get("identity", {})
	var tactics: Dictionary = out.get("tactics", {})
	out["players"] = CustomClubSquad.generate(strength, str(identity.get("nation", NATION)),
		str(tactics.get("formation", Formations.DEFAULT_FORMATION)), int(out.get("squad_seed", 0)))
	return out
