class_name PlayerNameGen
extends RefCounted


const NAMES_PATH := "res://data/youth_names.json"
const DEFAULT_POOL := "Default"
const FALLBACK_FIRST := "Alex"
const FALLBACK_LAST := "Novak"
const STYLE_SINGLE := "single"
const STYLE_DUAL := "dual"
const STYLE_TWO_WORD := "two_word"
const STYLE_MONONYM := "mononym"

static var _pools: Dictionary = {}


static func pools() -> Dictionary:
	if not _pools.is_empty():
		return _pools
	var text := FileAccess.get_file_as_string(NAMES_PATH)
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	_pools = parsed if parsed is Dictionary else {}
	return _pools


static func pool_key(nationality: String) -> String:
	var known := pools()
	if known.is_empty():
		return DEFAULT_POOL
	var key := nationality.strip_edges()
	if known.has(key):
		return key
	for name in known:
		if str(name).to_lower() == key.to_lower():
			return str(name)
	var display := str(MarketNationalities.row_of(key).get("name", ""))
	if display != "" and known.has(display):
		return display
	for code in [MarketNationalities.code_of(key), key.to_upper()]:
		var matched := _pool_with_code(str(code))
		if matched != "":
			return matched
	return DEFAULT_POOL


static func _pool_with_code(code: String) -> String:
	if code == "":
		return ""
	for name in pools():
		var pool: Variant = pools()[name]
		if not pool is Dictionary:
			continue
		var codes: Variant = (pool as Dictionary).get("codes", [])
		if codes is Array and (codes as Array).has(code):
			return str(name)
	return ""


static func pool_for(nationality: String) -> Dictionary:
	var pool: Variant = pools().get(pool_key(nationality), {})
	return pool if pool is Dictionary else {}


static func derive_display_name(full_name: String, nationality: String = "") -> String:
	var profile := PlayerNameRules.PROFILE_WESTERN
	if nationality.strip_edges() != "":
		profile = PlayerNameRules.profile_of(pool_for(nationality))
	return PlayerNameRules.derive_display_name(full_name, profile)


static func pair_valid_for_pool(name: String, full_name: String, nationality: String) -> bool:
	return PlayerNameRules.pair_valid_for_pool(name, full_name, pool_for(nationality))


static func space_size(nationality: String) -> int:
	return PlayerNameRules.space_size(pool_for(nationality))


static func generate(nationality: String, seed: int, key: String, salt: int,
		taken: Dictionary = {}, avoid: Dictionary = {}) -> Dictionary:
	var pool := pool_for(nationality)
	var profile := PlayerNameRules.profile_of(pool)
	var firsts := _strings(pool.get("first", []), FALLBACK_FIRST)
	var lasts := _strings(pool.get("last", []), FALLBACK_LAST)
	var mononyms := _mononyms(pool.get("mononyms", []), firsts)
	var dual_shape := _dual_shape(pool, profile, seed, key, salt)
	var style := _style(pool, profile, mononyms, dual_shape, seed, key, salt)
	var total := _style_size(style, dual_shape, firsts.size(), lasts.size(), mononyms.size())
	var start := MarketSeed.mix(seed, key, salt * 5 + 1) % total
	var fallback := {}
	for pass_index in range(2):
		for step in range(total):
			var pair := _candidate(profile, style, dual_shape, firsts, lasts, mononyms,
				(start + step) % total)
			if fallback.is_empty():
				fallback = pair
			if _blocked(pair, taken):
				continue
			if pass_index == 0 and _blocked(pair, avoid):
				continue
			return pair
	return fallback


static func _strings(values: Variant, fallback: String) -> Array:
	var out: Array = []
	if values is Array:
		for raw in values:
			var text := str(raw)
			if text.strip_edges() != "":
				out.append(text)
	if out.is_empty():
		out.append(fallback)
	return out


static func _mononyms(values: Variant, firsts: Array) -> Array:
	var out: Array = []
	if not values is Array:
		return out
	for raw in values:
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var name := str(entry.get("name", "")).strip_edges()
		var first := str(entry.get("first", "")).strip_edges()
		if name == "" or first == "" or not firsts.has(first):
			continue
		out.append({"name": name, "first": first})
	return out


static func _dual_shape(pool: Dictionary, profile: String, seed: int, key: String,
		salt: int) -> bool:
	if profile == PlayerNameRules.PROFILE_LUSOPHONE:
		return true
	if profile != PlayerNameRules.PROFILE_HISPANIC:
		return false
	return MarketSeed.unit(seed, key, salt * 5 + 3) < float(pool.get("dual_share", 1.0))


static func _style(pool: Dictionary, profile: String, mononyms: Array, dual_shape: bool,
		seed: int, key: String, salt: int) -> String:
	var mononym_share := float(pool.get("mononym_share", 0.0))
	var two_word_share := float(pool.get("two_word_share", 0.0))
	var roll := MarketSeed.unit(seed, key, salt * 5 + 2)
	if not mononyms.is_empty() and mononym_share > 0.0 and roll < mononym_share:
		return STYLE_MONONYM
	if profile == PlayerNameRules.PROFILE_LUSOPHONE:
		if two_word_share > 0.0 and roll < mononym_share + two_word_share:
			return STYLE_TWO_WORD
		return STYLE_DUAL
	if profile == PlayerNameRules.PROFILE_HISPANIC:
		return STYLE_DUAL if dual_shape else STYLE_SINGLE
	return STYLE_SINGLE


static func _style_size(style: String, dual_shape: bool, first_count: int,
		last_count: int, mononym_count: int) -> int:
	var pairs := last_count * maxi(last_count - 1, 0)
	if style == STYLE_DUAL or style == STYLE_TWO_WORD:
		return maxi(first_count * pairs, 1)
	if style == STYLE_MONONYM:
		return maxi(mononym_count * (pairs if dual_shape else last_count), 1)
	return maxi(first_count * last_count, 1)


static func _candidate(profile: String, style: String, dual_shape: bool, firsts: Array,
		lasts: Array, mononyms: Array, index: int) -> Dictionary:
	if style == STYLE_SINGLE:
		var lead := str(firsts[index % firsts.size()])
		var last := str(lasts[int(index / firsts.size()) % lasts.size()])
		return _single_pair(profile, lead, last)
	if style == STYLE_MONONYM:
		var entry: Dictionary = mononyms[index % mononyms.size()]
		var rest := int(index / mononyms.size())
		var first := str(entry.get("first", FALLBACK_FIRST))
		var shown := str(entry.get("name", first))
		if dual_shape:
			var picked := _dual_pick(lasts, rest)
			return _fit(shown, "%s %s %s" % [first, str(picked[0]), str(picked[1])])
		return _fit(shown, "%s %s" % [first, str(lasts[rest % lasts.size()])])
	var names := _dual_pick(lasts, int(index / firsts.size()))
	var lead := str(firsts[index % firsts.size()])
	var full := "%s %s %s" % [lead, str(names[0]), str(names[1])]
	if style == STYLE_TWO_WORD:
		var two := "%s %s" % [lead, str(names[1])]
		if two.length() <= PlayerNameRules.NAME_CAP:
			return _fit(two, full)
		return _fit("%s. %s" % [lead.substr(0, 1), str(names[1])], full)
	var kept := str(names[0]) if profile == PlayerNameRules.PROFILE_HISPANIC \
		else str(names[1])
	return _fit("%s. %s" % [lead.substr(0, 1), kept], full)


static func _dual_pick(lasts: Array, pick: int) -> Array:
	var count := lasts.size()
	if count <= 1:
		return [str(lasts[0]), str(lasts[0])]
	var first := pick % count
	var second := (first + 1 + int(pick / count) % (count - 1)) % count
	return [str(lasts[first]), str(lasts[second])]


static func _single_pair(profile: String, first: String, last: String) -> Dictionary:
	if profile == PlayerNameRules.PROFILE_EAST_FAMILY:
		return _fit("%s. %s" % [last.substr(0, 1), first], "%s %s" % [last, first])
	return _fit("%s. %s" % [first.substr(0, 1), last], "%s %s" % [first, last])


static func _fit(name: String, full: String) -> Dictionary:
	var out_name := PlayerNameRules.tidy(name)
	var out_full := PlayerNameRules.tidy(full)
	if out_name.length() > PlayerNameRules.NAME_CAP:
		out_name = out_name.substr(0, PlayerNameRules.NAME_CAP).strip_edges()
	if out_full.length() > PlayerNameRules.FULL_CAP:
		out_full = out_full.substr(0, PlayerNameRules.FULL_CAP).strip_edges()
	return {"name": out_name, "full_name": out_full}


static func _blocked(pair: Dictionary, names: Dictionary) -> bool:
	if names.is_empty():
		return false
	return names.has(JobPeople.normalise_name(str(pair.get("name", "")))) \
		or names.has(JobPeople.normalise_name(str(pair.get("full_name", ""))))
