class_name PlayerNameRules
extends RefCounted


const PROFILE_WESTERN := "western_single"
const PROFILE_HISPANIC := "hispanic_dual"
const PROFILE_LUSOPHONE := "lusophone"
const PROFILE_EAST_WESTERN := "east_asian_western_order"
const PROFILE_EAST_FAMILY := "east_asian_family_first"
const PROFILES := [PROFILE_WESTERN, PROFILE_HISPANIC, PROFILE_LUSOPHONE,
	PROFILE_EAST_WESTERN, PROFILE_EAST_FAMILY]
const NAME_CAP := 32
const FULL_CAP := 64
const TWO_WORD_PARTICLES := ["van de", "van der", "van den", "de la", "de las", "de los"]
const ONE_WORD_PARTICLES := ["van", "de", "del", "da", "das", "do", "dos", "di", "du", "le",
	"la", "von", "zu", "al", "el", "ben", "st.", "san", "mc", "mac"]


static func profile_of(pool: Dictionary) -> String:
	var value := str(pool.get("profile", ""))
	return value if PROFILES.has(value) else PROFILE_WESTERN


static func tidy(text: String) -> String:
	var parts: PackedStringArray = text.strip_edges().split(" ", false)
	return " ".join(parts)


static func derive_display_name(full_name: String, profile: String = PROFILE_WESTERN) -> String:
	var text := tidy(full_name)
	if text == "":
		return ""
	var tokens: PackedStringArray = text.split(" ", false)
	if tokens.size() == 1:
		return _clamp(tokens[0])
	if profile == PROFILE_EAST_FAMILY:
		return _clamp("%s. %s" % [tokens[0].substr(0, 1), " ".join(tokens.slice(1))])
	var units := surname_units(tokens)
	if units.is_empty():
		return _clamp(tokens[0])
	var kept: PackedStringArray = units[0] if profile == PROFILE_HISPANIC \
		else units[units.size() - 1]
	return _clamp("%s. %s" % [tokens[0].substr(0, 1), " ".join(kept)])


static func surname_units(tokens: PackedStringArray) -> Array:
	var units: Array = []
	var index := 1
	while index < tokens.size():
		var start := index
		while index < tokens.size():
			var lower := tokens[index].to_lower()
			if index + 1 < tokens.size() \
					and TWO_WORD_PARTICLES.has(lower + " " + tokens[index + 1].to_lower()):
				index += 2
			elif ONE_WORD_PARTICLES.has(lower):
				index += 1
			else:
				break
		if index < tokens.size():
			index += 1
		units.append(tokens.slice(start, index))
	return units


static func pair_valid_for_pool(name: String, full_name: String, pool: Dictionary) -> bool:
	if name == "" or full_name == "":
		return false
	if name != tidy(name) or full_name != tidy(full_name):
		return false
	if name.length() > NAME_CAP or full_name.length() > FULL_CAP:
		return false
	var profile := profile_of(pool)
	var firsts := word_set(pool.get("first", []))
	var lasts := word_set(pool.get("last", []))
	if firsts.is_empty() or lasts.is_empty():
		return false
	if _mononym_ok(name, full_name, pool, profile, firsts, lasts):
		return true
	if profile == PROFILE_EAST_FAMILY:
		return _family_first_ok(name, full_name, firsts, lasts)
	if profile == PROFILE_HISPANIC:
		return _hispanic_ok(name, full_name, firsts, lasts, float(pool.get("dual_share", 1.0)))
	if profile == PROFILE_LUSOPHONE:
		return _lusophone_ok(name, full_name, firsts, lasts, pool)
	return _western_ok(name, full_name, firsts, lasts)


static func word_set(values: Variant) -> Dictionary:
	var out := {}
	if values is Array:
		for raw in values:
			out[str(raw)] = true
	return out


static func _first_char(text: String) -> String:
	return text.substr(0, 1)


static func _western_ok(name: String, full_name: String, firsts: Dictionary,
		lasts: Dictionary) -> bool:
	for first in firsts:
		var lead := str(first) + " "
		if not full_name.begins_with(lead):
			continue
		var last := full_name.substr(lead.length())
		if lasts.has(last) and name == "%s. %s" % [_first_char(str(first)), last]:
			return true
	return false


static func _family_first_ok(name: String, full_name: String, firsts: Dictionary,
		lasts: Dictionary) -> bool:
	for last in lasts:
		var lead := str(last) + " "
		if not full_name.begins_with(lead):
			continue
		var given := full_name.substr(lead.length())
		if firsts.has(given) and name == "%s. %s" % [_first_char(str(last)), given]:
			return true
	return false


static func _hispanic_ok(name: String, full_name: String, firsts: Dictionary,
		lasts: Dictionary, dual_share: float) -> bool:
	for first in firsts:
		var lead := str(first) + " "
		if not full_name.begins_with(lead):
			continue
		var rest := full_name.substr(lead.length())
		var initial := _first_char(str(first))
		if dual_share < 1.0 and lasts.has(rest) and name == "%s. %s" % [initial, rest]:
			return true
		if dual_share <= 0.0:
			continue
		for paternal in lasts:
			if not rest.begins_with(str(paternal) + " "):
				continue
			var maternal := rest.substr(str(paternal).length() + 1)
			if lasts.has(maternal) and maternal != str(paternal) \
					and name == "%s. %s" % [initial, str(paternal)]:
				return true
	return false


static func _lusophone_ok(name: String, full_name: String, firsts: Dictionary,
		lasts: Dictionary, pool: Dictionary) -> bool:
	var two_word_share := float(pool.get("two_word_share", 0.0))
	for first in firsts:
		var lead := str(first) + " "
		if not full_name.begins_with(lead):
			continue
		var rest := full_name.substr(lead.length())
		var initial := _first_char(str(first))
		for surname in lasts:
			if not rest.begins_with(str(surname) + " "):
				continue
			var second := rest.substr(str(surname).length() + 1)
			if not lasts.has(second) or second == str(surname):
				continue
			if name == "%s. %s" % [initial, second]:
				return true
			if two_word_share > 0.0 and name == "%s %s" % [str(first), second]:
				return true
	return false


static func _mononym_ok(name: String, full_name: String, pool: Dictionary, profile: String,
		firsts: Dictionary, lasts: Dictionary) -> bool:
	if float(pool.get("mononym_share", 0.0)) <= 0.0:
		return false
	var mononyms: Variant = pool.get("mononyms", [])
	if not mononyms is Array:
		return false
	for raw in mononyms:
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		if str(entry.get("name", "")) != name:
			continue
		var first := str(entry.get("first", ""))
		if first == "" or not firsts.has(first) or not full_name.begins_with(first + " "):
			continue
		if _surnames_ok(full_name.substr(first.length() + 1), lasts, profile, pool):
			return true
	return false


static func _surnames_ok(rest: String, lasts: Dictionary, profile: String,
		pool: Dictionary) -> bool:
	if profile == PROFILE_LUSOPHONE:
		return _dual_surnames_ok(rest, lasts)
	if profile == PROFILE_HISPANIC:
		var dual_share := float(pool.get("dual_share", 1.0))
		if dual_share < 1.0 and lasts.has(rest):
			return true
		return dual_share > 0.0 and _dual_surnames_ok(rest, lasts)
	if lasts.has(rest):
		return true
	return _dual_surnames_ok(rest, lasts)


static func _dual_surnames_ok(rest: String, lasts: Dictionary) -> bool:
	for first in lasts:
		if not rest.begins_with(str(first) + " "):
			continue
		var second := rest.substr(str(first).length() + 1)
		if lasts.has(second) and second != str(first):
			return true
	return false


static func space_size(pool: Dictionary) -> int:
	var firsts: Variant = pool.get("first", [])
	var lasts_raw: Variant = pool.get("last", [])
	var first_count := (firsts as Array).size() if firsts is Array else 0
	var last_count := (lasts_raw as Array).size() if lasts_raw is Array else 0
	if first_count <= 0 or last_count <= 0:
		return 0
	var mononym_count := 0
	var mononyms: Variant = pool.get("mononyms", [])
	if mononyms is Array and float(pool.get("mononym_share", 0.0)) > 0.0:
		mononym_count = (mononyms as Array).size()
	var profile := profile_of(pool)
	var single := 0
	var dual := 0
	if profile == PROFILE_LUSOPHONE:
		dual = first_count * last_count * maxi(last_count - 1, 0)
	elif profile == PROFILE_HISPANIC:
		var dual_share := float(pool.get("dual_share", 1.0))
		if dual_share < 1.0:
			single = first_count * last_count
		if dual_share > 0.0:
			dual = first_count * last_count * maxi(last_count - 1, 0)
	else:
		single = first_count * last_count
	var extra := 0
	if mononym_count > 0:
		if profile == PROFILE_LUSOPHONE:
			extra = mononym_count * last_count * maxi(last_count - 1, 0)
		elif profile == PROFILE_HISPANIC:
			var share := float(pool.get("dual_share", 1.0))
			if share < 1.0:
				extra += mononym_count * last_count
			if share > 0.0:
				extra += mononym_count * last_count * maxi(last_count - 1, 0)
		else:
			extra = mononym_count * last_count
	return maxi(single + dual + extra, 1)


static func _clamp(text: String) -> String:
	if text.length() <= NAME_CAP:
		return text
	return text.substr(0, NAME_CAP).strip_edges()
