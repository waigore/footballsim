class_name EntityLabel
extends RefCounted


const CLUB := "club"
const PLAYER := "player"
const MANAGER := "manager"
const FLAGS := "res://assets/icons/flags/%s.svg"

const COUNTRY_FLAGS := {
	"ALB": "al", "AND": "ad", "ARG": "ar", "ARM": "am", "AUT": "at", "AZE": "az",
	"BEL": "be", "BIH": "ba", "BLR": "by", "BOL": "bo", "BRA": "br", "BUL": "bg",
	"CHI": "cl", "COL": "co", "CRO": "hr", "CYP": "cy", "CZE": "cz", "DEN": "dk",
	"ECU": "ec", "ENG": "gb-eng", "ESP": "es", "EST": "ee", "FIN": "fi", "FRA": "fr",
	"FRO": "fo", "GEO": "ge", "GER": "de", "GIB": "gi", "GRE": "gr", "HUN": "hu",
	"IRL": "ie", "ISL": "is", "ISR": "il", "ITA": "it", "KAZ": "kz", "KOS": "xk",
	"LIE": "li", "LTU": "lt", "LUX": "lu", "LVA": "lv", "MDA": "md", "MKD": "mk",
	"MLT": "mt", "MNE": "me", "NED": "nl", "NIR": "gb-nir", "NOR": "no", "PAR": "py",
	"PER": "pe", "POL": "pl", "POR": "pt", "ROU": "ro", "SCO": "gb-sct", "SMR": "sm",
	"SRB": "rs", "SUI": "ch", "SVK": "sk", "SVN": "si", "SWE": "se", "TUR": "tr",
	"UKR": "ua", "URU": "uy", "VEN": "ve", "WAL": "gb-wls",
}

static var _textures := {}
static var _countries := {}


static func slug(country: String) -> String:
	return str(COUNTRY_FLAGS.get(country.to_upper(), ""))


static func flag(country: String) -> Texture2D:
	var code := slug(country)
	if code == "":
		return null
	if _textures.has(code):
		return _textures[code] as Texture2D
	var path := FLAGS % code
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_textures[code] = tex
	return tex


static func club_country(club_id: String) -> String:
	if club_id == "":
		return ""
	if _countries.has(club_id):
		return str(_countries[club_id])
	var country: String = str(PLRepository.shared().club(club_id).get("country", ""))
	if country != "":
		_countries[club_id] = country
	return country


static func club(club_id: String, name: String) -> Dictionary:
	var country := club_country(club_id)
	return {"id": CLUB + ":" + club_id, "name": name, "country": country,
		"flag": flag(country), "club_id": club_id}


static func player(player_id: String, name: String) -> Dictionary:
	return {"id": PLAYER + ":" + player_id, "name": name, "player_id": player_id}


static func club_door(club_id: String) -> String:
	return "" if club_id == "" else CLUB + ":" + club_id


static func player_door(player_id: String) -> String:
	return "" if player_id == "" else PLAYER + ":" + player_id


static func manager_door(manager_id: String) -> String:
	return "" if manager_id == "" else MANAGER + ":" + manager_id


static func club_doors(zones: Array) -> Array:
	var out: Array = []
	for zone in zones:
		var club := str((zone as Dictionary).get("club_id", ""))
		if club == "":
			continue
		out.append({"id": club_door(club), "kind": "",
			"rect": zone.get("rect", Rect2())})
	return out


static func door_of(entity: Dictionary) -> String:
	return str(entity.get("id", ""))


static func name_of(entity: Dictionary) -> String:
	return str(entity.get("name", ""))


static func flag_of(entity: Dictionary) -> Texture2D:
	var tex: Variant = entity.get("flag", null)
	return tex as Texture2D


static func flag_box(h: float) -> Vector2:
	return Vector2(maxf(h, 1.0) * 4.0 / 3.0, maxf(h, 1.0))


static func icon_size(row_h: float) -> Vector2:
	var h: float = clampf(row_h * 0.4, 9.0, 13.0)
	return flag_box(h)


static func club_flag(club_id: String) -> Texture2D:
	return flag(club_country(club_id))


static func flag_at(parent: Control, index: int, at: Vector2, h: float,
		tex: Texture2D) -> float:
	if tex == null:
		return 0.0
	var node := parent.get_node_or_null(NodePath("Flag%d" % index)) as TextureRect
	if node == null:
		node = TextureRect.new()
		node.name = "Flag%d" % index
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		node.set_meta(&"entity_flag", true)
		parent.add_child(node)
	var box := flag_box(clampf(h, 8.0, 20.0))
	node.texture = tex
	node.position = at
	node.size = box
	node.visible = true
	return box.x


static func settle_flags(parent: Control, used: int) -> void:
	for child in parent.get_children():
		if not child.has_meta(&"entity_flag"):
			continue
		var node := child as Control
		var named := str(node.name)
		if not named.begins_with("Flag"):
			continue
		var index := int(named.substr(4))
		if index >= used:
			node.visible = false


static func clear_cache() -> void:
	_textures.clear()
	_countries.clear()
