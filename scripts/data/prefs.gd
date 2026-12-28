class_name Prefs
extends RefCounted


const PATH := "user://prefs.cfg"
const SECTION := "audio"
const KEY_BGM := "bgm_volume"


const DEFAULT_BGM := 0.7


const SECTION_UI := "ui"
const KEY_HUD := "hud_visible"

const DEFAULT_HUD := true

const KEY_SEARCH := "search_open"
const DEFAULT_SEARCH_DESKTOP := true
const DEFAULT_SEARCH_TOUCH := false


static func load_search(touch: bool = false, path: String = PATH) -> bool:
	var fallback: bool = DEFAULT_SEARCH_TOUCH if touch else DEFAULT_SEARCH_DESKTOP
	var raw = _read(path).get_value(SECTION_UI, KEY_SEARCH, fallback)
	if typeof(raw) != TYPE_BOOL:
		return fallback
	return bool(raw)

static func save_search(open: bool, path: String = PATH) -> bool:
	var cfg := _read(path)
	cfg.set_value(SECTION_UI, KEY_SEARCH, bool(open))
	return cfg.save(path) == OK


const MODES := ["highlights", "goals", "full"]
const DEFAULT_MODE := "highlights"
const KEY_MODE := "match_mode"

const MODE_LABELS := {
	"highlights": "HIGHLIGHTS",
	"goals": "GOALS ONLY",
	"full": "FULL MATCH",
}

static func clamp_volume(v: float) -> float:
	return clampf(v, 0.0, 1.0)


static func load_bgm(path: String = PATH) -> float:
	var raw = _read(path).get_value(SECTION, KEY_BGM, DEFAULT_BGM)
	if typeof(raw) != TYPE_FLOAT and typeof(raw) != TYPE_INT:
		return DEFAULT_BGM
	return clamp_volume(float(raw))

static func save_bgm(volume: float, path: String = PATH) -> bool:
	var cfg := _read(path)
	cfg.set_value(SECTION, KEY_BGM, clamp_volume(volume))
	return cfg.save(path) == OK


static func load_hud(path: String = PATH) -> bool:
	var raw = _read(path).get_value(SECTION_UI, KEY_HUD, DEFAULT_HUD)
	if typeof(raw) != TYPE_BOOL:
		return DEFAULT_HUD
	return bool(raw)

static func save_hud(on: bool, path: String = PATH) -> bool:
	var cfg := _read(path)
	cfg.set_value(SECTION_UI, KEY_HUD, bool(on))
	return cfg.save(path) == OK


static func normalize_mode(mode: String) -> String:
	return mode if MODES.has(mode) else DEFAULT_MODE


static func next_mode(mode: String) -> String:
	return str(MODES[(MODES.find(normalize_mode(mode)) + 1) % MODES.size()])

static func mode_label(mode: String) -> String:
	return str(MODE_LABELS.get(normalize_mode(mode), MODE_LABELS[DEFAULT_MODE]))


static func load_mode(path: String = PATH) -> String:
	var raw = _read(path).get_value(SECTION_UI, KEY_MODE, DEFAULT_MODE)
	if typeof(raw) != TYPE_STRING:
		return DEFAULT_MODE
	return normalize_mode(str(raw))

static func save_mode(mode: String, path: String = PATH) -> bool:
	var cfg := _read(path)
	cfg.set_value(SECTION_UI, KEY_MODE, normalize_mode(mode))
	return cfg.save(path) == OK


const KEY_ATTRS := "attribute_view"
const ATTR_MODES := ["SIMPLIFIED", "FULL"]
const DEFAULT_ATTRS := "SIMPLIFIED"

const KEY_CURRENCY := "currency"
const DEFAULT_CURRENCY := "GBP"

static var _attrs_cache := ""
static var _currency_cache := ""

static func normalize_currency(code: String) -> String:
	var spec: Dictionary = MarketRules.section("currency")
	var rates: Dictionary = spec.get("rates", {})
	var fallback := str(spec.get("default", DEFAULT_CURRENCY))
	return code if rates.has(code) else fallback

static func load_currency(path: String = PATH) -> String:
	if path == PATH and _currency_cache != "":
		return _currency_cache
	var raw = _read(path).get_value(SECTION_UI, KEY_CURRENCY, DEFAULT_CURRENCY)
	var code: String = normalize_currency(str(raw)) if typeof(raw) == TYPE_STRING else DEFAULT_CURRENCY
	code = normalize_currency(code)
	if path == PATH:
		_currency_cache = code
	return code

static func save_currency(code: String, path: String = PATH) -> bool:
	var cfg := _read(path)
	var value := normalize_currency(code)
	cfg.set_value(SECTION_UI, KEY_CURRENCY, value)
	if path == PATH:
		_currency_cache = value
	return cfg.save(path) == OK


static func normalize_attrs(mode: String) -> String:
	return "FULL" if mode == "FULL" else DEFAULT_ATTRS

static func load_attrs(path: String = PATH) -> String:
	if path == PATH and _attrs_cache != "":
		return _attrs_cache
	var raw = _read(path).get_value(SECTION_UI, KEY_ATTRS, DEFAULT_ATTRS)
	if typeof(raw) != TYPE_STRING:
		return DEFAULT_ATTRS
	var mode := normalize_attrs(str(raw))
	if path == PATH:
		_attrs_cache = mode
	return mode

static func save_attrs(mode: String, path: String = PATH) -> bool:
	var cfg := _read(path)
	var value := normalize_attrs(mode)
	cfg.set_value(SECTION_UI, KEY_ATTRS, value)
	if path == PATH:
		_attrs_cache = value
	return cfg.save(path) == OK


const KEY_SQUAD_COLUMNS := "wiki_squad_columns"


static func load_squad_columns(path: String = PATH) -> String:
	var raw = _read(path).get_value(SECTION_UI, KEY_SQUAD_COLUMNS, "")
	if typeof(raw) != TYPE_STRING:
		return ""
	return str(raw)


static func save_squad_columns(json: String, path: String = PATH) -> bool:
	var cfg := _read(path)
	cfg.set_value(SECTION_UI, KEY_SQUAD_COLUMNS, json)
	return cfg.save(path) == OK


const KEY_DEV_VIEW := "development_view"
const DEFAULT_DEV_VIEW := "OVERVIEW"

static var _dev_view_cache := ""

static func load_dev_view(path: String = PATH) -> String:
	if path == PATH and _dev_view_cache != "":
		return _dev_view_cache
	var raw = _read(path).get_value(SECTION_UI, KEY_DEV_VIEW, DEFAULT_DEV_VIEW)
	if typeof(raw) != TYPE_STRING:
		return DEFAULT_DEV_VIEW
	var mode := "FAMILY" if str(raw) == "FAMILY" else DEFAULT_DEV_VIEW
	if path == PATH:
		_dev_view_cache = mode
	return mode

static func save_dev_view(mode: String, path: String = PATH) -> bool:
	var cfg := _read(path)
	var value := "FAMILY" if mode == "FAMILY" else DEFAULT_DEV_VIEW
	cfg.set_value(SECTION_UI, KEY_DEV_VIEW, value)
	if path == PATH:
		_dev_view_cache = value
	return cfg.save(path) == OK


const KEY_PLAYER_STATS := "player_stats_open"

static var _stats_cache := -1

static func load_player_stats(touch: bool = false, path: String = PATH) -> bool:
	if path == PATH and _stats_cache != -1:
		return _stats_cache == 1
	var fallback: bool = not touch
	var raw = _read(path).get_value(SECTION_UI, KEY_PLAYER_STATS, fallback)
	if typeof(raw) != TYPE_BOOL:
		return fallback
	var open := bool(raw)
	if path == PATH:
		_stats_cache = 1 if open else 0
	return open

static func save_player_stats(open: bool, path: String = PATH) -> bool:
	var cfg := _read(path)
	cfg.set_value(SECTION_UI, KEY_PLAYER_STATS, bool(open))
	if path == PATH:
		_stats_cache = 1 if open else 0
	return cfg.save(path) == OK


static func _read(path: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(path)
	return cfg
