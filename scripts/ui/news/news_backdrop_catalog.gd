class_name NewsBackdropCatalog
extends RefCounted


const STADIUM := "res://assets/menu/stadium.jpg"
const DUEL := "res://assets/menu/duel.jpg"
const KEEPER := "res://assets/menu/keeper.jpg"
const TROPHY := "res://assets/menu/trophy.jpg"
const CELEBRATE := "res://assets/menu/celebrate.jpg"
const COMPLETED_KINDS := ["signed", "forced", "loan", "loan_converted", "loan_option",
	"loan_recall", "loan_expiry", "released", "shed"]
const COMPLETED_STATES := ["signed", "loan", "loan_converted"]

static var _textures: Dictionary = {}


static func normalize_kind(visual_kind: String) -> String:
	var key := visual_kind.strip_edges().to_lower()
	match key:
		"transfer", "transfer_route":
			return "transfer_route"
		"match", "match_banner":
			return "match_banner"
		"match_shotmap":
			return "match_shotmap"
		"manager", "dugout":
			return "dugout"
		"medical", "trophy", "milestone", "editorial":
			return key
	return "editorial"


static func candidates(kind: String, facts: Dictionary = {}) -> Array:
	var key := normalize_kind(kind)
	match key:
		"transfer_route":
			if _completed(facts):
				return [CELEBRATE, STADIUM]
			return [STADIUM, DUEL]
		"match_banner":
			return [DUEL, KEEPER, STADIUM]
		"match_shotmap":
			return [STADIUM]
		"dugout":
			return [STADIUM, DUEL]
		"medical":
			return [KEEPER, DUEL]
		"trophy":
			return [TROPHY]
		"milestone":
			return [CELEBRATE]
	return [STADIUM, DUEL, CELEBRATE]


static func path_for(kind: String, seed: int, facts: Dictionary = {}) -> String:
	var list := candidates(kind, facts)
	if list.is_empty():
		return ""
	return str(list[absi(seed) % list.size()])


static func texture_for(kind: String, seed: int, facts: Dictionary = {}) -> Texture2D:
	var path := path_for(kind, seed, facts)
	if path == "":
		return null
	return texture(path)


static func texture(path: String) -> Texture2D:
	if _textures.has(path):
		return _textures[path] as Texture2D
	var found: Texture2D = null
	if ResourceLoader.exists(path):
		found = load(path) as Texture2D
	_textures[path] = found
	return found


static func clear_cache() -> void:
	_textures.clear()


static func _completed(facts: Dictionary) -> bool:
	var kind := str(facts.get("kind", "")).strip_edges().to_lower()
	var state := str(facts.get("state", "")).strip_edges().to_lower()
	return COMPLETED_KINDS.has(kind) or COMPLETED_STATES.has(state)
