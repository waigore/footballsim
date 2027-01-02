class_name EntitySearchText
extends RefCounted


const BAND_EXACT := 0
const BAND_PREFIX := 1
const BAND_SHORT := 2
const BAND_ANY := 3
const BAND_NONE := 9

const PREFIXES := {
	"club": "club", "team": "club", "player": "player", "manager": "manager",
	"league": "league", "cup": "cup",
}

const FOLD_CHARS := {
	"à": "a", "á": "a", "â": "a", "ã": "a", "ä": "a", "å": "a", "ā": "a", "ă": "a",
	"ą": "a", "æ": "ae", "ç": "c", "ć": "c", "č": "c", "ĉ": "c", "ċ": "c",
	"ď": "d", "đ": "d", "ð": "d", "è": "e", "é": "e", "ê": "e", "ë": "e",
	"ē": "e", "ė": "e", "ę": "e", "ě": "e", "ĝ": "g", "ğ": "g", "ġ": "g",
	"ħ": "h", "ì": "i", "í": "i", "î": "i", "ï": "i", "ī": "i", "į": "i",
	"ı": "i", "ĵ": "j", "ł": "l", "ľ": "l", "ñ": "n", "ń": "n", "ň": "n",
	"ò": "o", "ó": "o", "ô": "o", "õ": "o", "ö": "o", "ø": "o", "ō": "o",
	"ő": "o", "œ": "oe", "ř": "r", "ś": "s", "š": "s", "ş": "s", "ș": "s",
	"ß": "ss", "ť": "t", "ţ": "t", "ț": "t", "þ": "th", "ù": "u", "ú": "u",
	"û": "u", "ü": "u", "ū": "u", "ů": "u", "ű": "u", "ý": "y", "ÿ": "y",
	"ź": "z", "ż": "z", "ž": "z", "’": "'",
}

static var _fold_cache := {}


static func fold(text: String) -> String:
	var key := text.to_lower()
	if _fold_cache.has(key):
		return str(_fold_cache[key])
	var out := ""
	for i in range(key.length()):
		out += str(FOLD_CHARS.get(key.substr(i, 1), key.substr(i, 1)))
	_fold_cache[key] = out
	return out


static func collapse(text: String) -> String:
	var out: Array = []
	for part in text.strip_edges().split(" ", false):
		if str(part) != "":
			out.append(str(part))
	return " ".join(PackedStringArray(out))


static func parse(query: String) -> Dictionary:
	var text := collapse(query)
	var cut := text.find(":")
	if cut > 0:
		var head := fold(text.substr(0, cut))
		if PREFIXES.has(head):
			return {"type": str(PREFIXES[head]), "text": collapse(text.substr(cut + 1))}
	return {"type": "", "text": text}


static func band_of(query: String, name: String, short: String, abbr: String,
		full_name: String = "") -> int:
	var q := fold(collapse(query))
	if q == "":
		return BAND_NONE
	var wide: Array = [fold(name), fold(short)]
	var full := fold(full_name)
	if wide.has(q) or fold(abbr) == q or full == q:
		return BAND_EXACT
	if str(wide[0]).begins_with(q) or str(wide[1]).begins_with(q) or full.begins_with(q):
		return BAND_PREFIX
	if fold(abbr).begins_with(q):
		return BAND_SHORT
	for field in [wide[0], wide[1], fold(abbr), full]:
		if str(field).find(q) >= 0:
			return BAND_ANY
	return BAND_NONE


static func band_prefold(q: String, name: String, short: String, abbr: String,
		full_name: String = "") -> int:
	if q == "":
		return BAND_NONE
	if name == q or short == q or abbr == q or full_name == q:
		return BAND_EXACT
	if name.begins_with(q) or short.begins_with(q) or full_name.begins_with(q):
		return BAND_PREFIX
	if abbr.begins_with(q):
		return BAND_SHORT
	if name.find(q) >= 0 or short.find(q) >= 0 or abbr.find(q) >= 0 \
			or full_name.find(q) >= 0:
		return BAND_ANY
	return BAND_NONE


static func band_hay(q: String, hay: String, name: String, short: String,
		abbr: String, full_name: String = "") -> int:
	if q == "":
		return BAND_NONE
	if hay.find(q) < 0:
		return BAND_NONE
	return band_prefold(q, name, short, abbr, full_name)


static func field_band(q: String, field: String) -> int:
	if q == "" or field == "":
		return BAND_NONE
	if field == q:
		return BAND_EXACT
	if field.begins_with(q):
		return BAND_PREFIX
	if field.find(q) >= 0:
		return BAND_ANY
	return BAND_NONE


static func matches(haystacks: Array, query: String) -> bool:
	var q := fold(collapse(query))
	if q == "":
		return false
	for hay in haystacks:
		if fold(str(hay)).find(q) >= 0:
			return true
	return false
