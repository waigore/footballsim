class_name PlayerNameGen
extends RefCounted


const DISPLAY_MAX := 32
const PROFILES := {
	"spain": "hispanic_dual", "colombia": "hispanic_dual", "ecuador": "hispanic_dual",
	"chile": "hispanic_dual", "paraguay": "hispanic_dual", "peru": "hispanic_dual",
	"bolivia": "hispanic_dual", "venezuela": "hispanic_dual", "argentina": "hispanic_dual",
	"uruguay": "hispanic_dual",
	"brazil": "lusophone", "portugal": "lusophone",
	"japan": "east_asian_western_order",
	"south korea": "east_asian_family_first",
}
const PROFILE_CODES := {
	"esp": "hispanic_dual", "col": "hispanic_dual", "ecu": "hispanic_dual",
	"chi": "hispanic_dual", "par": "hispanic_dual", "per": "hispanic_dual",
	"bol": "hispanic_dual", "ven": "hispanic_dual", "arg": "hispanic_dual",
	"uru": "hispanic_dual",
	"bra": "lusophone", "por": "lusophone",
	"jpn": "east_asian_western_order",
	"kor": "east_asian_family_first",
}
const PARTICLE_TWO := ["van de", "van der", "van den", "de la", "de las", "de los"]
const PARTICLE_ONE := ["van", "de", "del", "da", "das", "do", "dos", "di", "du", "le", "la",
	"von", "zu", "al", "el", "ben", "st.", "san", "mc", "mac"]


static func derive_display_name(full_name: String, nationality: String = "") -> String:
	var tokens := _tokens(full_name)
	if tokens.is_empty():
		return ""
	if tokens.size() == 1:
		return _clamp(str(tokens[0]))
	var profile := profile_of(nationality)
	if profile == "east_asian_family_first":
		return _clamp("%s. %s" % [str(tokens[0]).substr(0, 1),
			" ".join(PackedStringArray(tokens.slice(1)))])
	var units := _surname_units(tokens)
	if units.is_empty():
		return _clamp(str(tokens[0]))
	var pick := str(units[0]) if profile == "hispanic_dual" \
		else str(units[units.size() - 1])
	return _clamp("%s. %s" % [str(tokens[0]).substr(0, 1), pick])


static func profile_of(nationality: String) -> String:
	var clean := nationality.strip_edges()
	var canonical := MarketNationalities.display(clean) \
		if MarketNationalities.known(clean) else clean
	var profile := str(PROFILES.get(canonical.to_lower(), ""))
	if profile != "":
		return profile
	var code := MarketNationalities.code_of(clean).to_lower()
	if code == "":
		code = clean.to_lower()
	return str(PROFILE_CODES.get(code, "western_single"))


static func _tokens(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var current := ""
	for i in range(text.length()):
		var ch := text.substr(i, 1)
		if ch == " " or ch == "\t" or ch == "\n" or ch == "\r":
			if current != "":
				out.append(current)
				current = ""
			continue
		current += ch
	if current != "":
		out.append(current)
	return out


static func _surname_units(tokens: PackedStringArray) -> Array:
	var units: Array = []
	var i := 1
	while i < tokens.size():
		var unit := str(tokens[i])
		var lead := ""
		if i + 1 < tokens.size() and _is_particle(unit + " " + str(tokens[i + 1])):
			lead = unit + " " + str(tokens[i + 1])
			i += 2
		elif _is_particle(unit):
			lead = unit
			i += 1
		else:
			units.append(unit)
			i += 1
			continue
		if i < tokens.size():
			lead += " " + str(tokens[i])
			i += 1
		units.append(lead)
	return units


static func _is_particle(text: String) -> bool:
	var probe := text.to_lower()
	return PARTICLE_TWO.has(probe) or PARTICLE_ONE.has(probe)


static func _clamp(text: String) -> String:
	var clean := text.strip_edges()
	if clean.length() <= DISPLAY_MAX:
		return clean
	return clean.substr(0, DISPLAY_MAX).strip_edges()
