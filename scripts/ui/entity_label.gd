class_name EntityLabel
extends RefCounted


const CLUB := "club"
const PLAYER := "player"
const MANAGER := "manager"
const FLAGS := "res://assets/icons/flags/%s.svg"

const COUNTRY_FLAGS := {
	"AFG": "af", "ALB": "al", "ALG": "dz", "AND": "ad", "ANG": "ao", "ATG": "ag",
	"ARG": "ar", "ARM": "am", "AUS": "au", "AUT": "at", "AZE": "az", "BHR": "bh",
	"BAN": "bd", "BRB": "bb", "BLR": "by", "BEL": "be", "BEN": "bj", "BER": "bm",
	"BOL": "bo", "BIH": "ba", "BRA": "br", "BUL": "bg", "BFA": "bf", "BDI": "bi",
	"CAM": "kh", "CMR": "cm", "CAN": "ca", "CPV": "cv", "CAF": "cf", "CHA": "td",
	"CHI": "cl", "CHN": "cn", "COL": "co", "COM": "km", "CGO": "cg", "COD": "cd",
	"CRC": "cr", "CRO": "hr", "CUW": "cw", "CYP": "cy", "CZE": "cz", "DEN": "dk",
	"DOM": "do", "ECU": "ec", "EGY": "eg", "SLV": "sv", "ENG": "gb-eng", "EQG": "gq",
	"EST": "ee", "FRO": "fo", "FIJ": "fj", "FIN": "fi", "FRA": "fr", "GAB": "ga",
	"GAM": "gm", "GEO": "ge", "GER": "de", "GHA": "gh", "GIB": "gi", "GRE": "gr",
	"GRN": "gd", "GPE": "gp", "GUA": "gt", "GUI": "gn", "GNB": "gw", "GUY": "gy",
	"HAI": "ht", "HON": "hn", "HKG": "hk", "HUN": "hu", "ISL": "is", "IND": "in",
	"IDN": "id", "IRN": "ir", "IRQ": "iq", "ISR": "il", "ITA": "it", "CIV": "ci",
	"JAM": "jm", "JPN": "jp", "JOR": "jo", "KAZ": "kz", "KEN": "ke", "KOS": "xk",
	"KUW": "kw", "LVA": "lv", "LIB": "lb", "LBR": "lr", "LBY": "ly", "LIE": "li",
	"LTU": "lt", "LUX": "lu", "MAD": "mg", "MWI": "mw", "MAS": "my", "MLI": "ml",
	"MLT": "mt", "MTQ": "mq", "MTN": "mr", "MEX": "mx", "MDA": "md", "MNE": "me",
	"MSR": "ms", "MAR": "ma", "MOZ": "mz", "MYA": "mm", "NAM": "na", "NEP": "np",
	"NED": "nl", "NZL": "nz", "NIG": "ne", "NGA": "ng", "MKD": "mk", "NIR": "gb-nir",
	"NOR": "no", "OMA": "om", "PAK": "pk", "PLE": "ps", "PAN": "pa", "PAR": "py",
	"PER": "pe", "PHI": "ph", "POL": "pl", "POR": "pt", "PUR": "pr", "QAT": "qa",
	"IRL": "ie", "ROU": "ro", "RUS": "ru", "SMR": "sm", "KSA": "sa", "SCO": "gb-sct",
	"SEN": "sn", "SRB": "rs", "SLE": "sl", "SIN": "sg", "SXM": "sx", "SVK": "sk",
	"SVN": "si", "RSA": "za", "KOR": "kr", "SSD": "ss", "ESP": "es", "SKN": "kn",
	"LCA": "lc", "SDN": "sd", "SUR": "sr", "SWE": "se", "SUI": "ch", "SYR": "sy",
	"TAN": "tz", "THA": "th", "TOG": "tg", "TRI": "tt", "TUN": "tn", "TKM": "tm",
	"TUR": "tr", "UGA": "ug", "UKR": "ua", "UAE": "ae", "USA": "us", "URU": "uy",
	"UZB": "uz", "VAN": "vu", "VEN": "ve", "VIE": "vn", "WAL": "gb-wls", "ZAM": "zm",
	"ZIM": "zw",
}

static var _textures := {}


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


static func country_flag(country: String) -> Texture2D:
	var tex: Texture2D = flag(country)
	if tex == null:
		tex = flag(MarketNationalities.code_of(country))
	return tex


static func club_country(club_id: String) -> String:
	if club_id == "":
		return ""
	return PLRepository.shared().club_country(club_id)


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
		out.append({"id": club_door(club), "kind": "", "nested": true,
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


static func heading_flag_size(heading_px: float) -> Vector2:
	return flag_box(clampf(roundf(heading_px * 0.80), 14.0, 28.0))


static func heading_flag_gap(heading_px: float) -> float:
	return 8.0 if heading_px > 14.0 else 6.0


static func heading_flag_advance(heading_px: float, tex: Texture2D) -> float:
	if tex == null:
		return 0.0
	return heading_flag_size(heading_px).x + heading_flag_gap(heading_px)


static func heading_role_options(roles: Array) -> Array:
	var out: Array = []
	var ceiling := 1 << 30
	for raw in roles:
		var role := StringName(raw)
		var pair: Vector2i = UiTypography.pair(role, &"label")
		if pair.x >= ceiling:
			continue
		ceiling = pair.x
		out.append({"role": role, "px": pair.x, "code_px": pair.y})
	return out


static func heading_flag_y(baseline_y: float, font: Font, heading_px: float,
		flag_h: float) -> float:
	var cap_h: float = font.get_ascent(int(roundf(heading_px))) if font != null else heading_px
	return baseline_y - cap_h * 0.5 - flag_h * 0.5


static func heading_flag_at(parent: Control, index: int, x: float, baseline_y: float,
		font: Font, heading_px: float, tex: Texture2D, gap: float = -1.0) -> float:
	if tex == null:
		var stale := parent.get_node_or_null(NodePath("Flag%d" % index)) as TextureRect
		if stale != null:
			stale.visible = false
		return 0.0
	var box := heading_flag_size(heading_px)
	var y: float = heading_flag_y(baseline_y, font, heading_px, box.y)
	var node := parent.get_node_or_null(NodePath("Flag%d" % index)) as TextureRect
	if node == null:
		node = TextureRect.new()
		node.name = "Flag%d" % index
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		node.set_meta(&"entity_flag", true)
		parent.add_child(node)
	node.texture = tex
	node.position = Vector2(x, y)
	node.size = box
	node.visible = true
	var lead_gap: float = gap if gap >= 0.0 else heading_flag_gap(heading_px)
	return box.x + lead_gap


static func flag_at(parent: Control, index: int, at: Vector2, h: float,
		tex: Texture2D) -> float:
	if tex == null:
		var stale := parent.get_node_or_null(NodePath("Flag%d" % index)) as TextureRect
		if stale != null:
			stale.visible = false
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
