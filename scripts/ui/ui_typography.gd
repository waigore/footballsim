class_name UiTypography
extends RefCounted

const ROLES: Array[StringName] = [&"hero", &"display", &"headline", &"title",
	&"section", &"subhead", &"lead", &"body", &"meta", &"label", &"caption"]
const MIN_STEP := 3
const FALLBACK_BASE := {
	&"hero": 38, &"display": 34, &"headline": 30, &"title": 22, &"section": 20,
	&"subhead": 17, &"lead": 15, &"body": 13, &"meta": 12, &"label": 11,
	&"caption": 10,
}
const TYPE_OF := {
	&"hero": &"TypeHero", &"display": &"TypeDisplay", &"headline": &"TypeHeadline",
	&"title": &"TypeTitle", &"section": &"TypeSection", &"subhead": &"TypeSubhead",
	&"lead": &"TypeLead", &"body": &"TypeBody", &"meta": &"TypeMeta",
	&"label": &"TypeLabel", &"caption": &"TypeCaption",
}
const BOLD := {
	&"hero": true, &"display": true, &"headline": true, &"title": true,
	&"section": true, &"subhead": true, &"lead": true, &"body": false,
	&"meta": false, &"label": true, &"caption": false,
}

static var _audit := false
static var _records: Array = []
static var _seen: Dictionary = {}
static var _bound: Dictionary = {}


static func has_role(role: StringName) -> bool:
	return TYPE_OF.has(role)


static func _warn_unknown(role: StringName) -> void:
	push_error("UiTypography: unknown role '%s'" % str(role))
	if _audit:
		record(&"*", role, size(&"caption"), Rect2())


static func _resolved_role(role: StringName) -> StringName:
	if has_role(role):
		return role
	_warn_unknown(role)
	return &"caption"


static func base_size(role: StringName) -> int:
	role = _resolved_role(role)
	var px := UiTheme.font_size(TYPE_OF[role])
	if px > 0:
		return px
	return int(FALLBACK_BASE.get(role, 10))


static func size(role: StringName) -> int:
	return maxi(base_size(role), ChromeDensity.min_units())


static func hud_size(role: StringName) -> int:
	return maxi(base_size(role), ChromeDensity.hud_min_units())


static func pair(primary: StringName, secondary: StringName) -> Vector2i:
	var low := size(secondary)
	var high := maxi(size(primary), low + MIN_STEP)
	return Vector2i(high, low)


static func hud_pair(primary: StringName, secondary: StringName) -> Vector2i:
	var low := hud_size(secondary)
	var high := maxi(hud_size(primary), low + MIN_STEP)
	return Vector2i(high, low)


static func font(role: StringName) -> Font:
	role = _resolved_role(role)
	var found := UiTheme.font(TYPE_OF[role])
	if found != null:
		return found
	return UiTheme.bold() if bool(BOLD.get(role, false)) else UiTheme.medium()


static func _remember(control: Control, role: StringName, other: StringName = &"",
		side: String = &"") -> void:
	if control == null:
		return
	_bound[control.get_instance_id()] = {
		"ref": weakref(control), "role": role, "other": other, "side": side,
	}


static func apply(control: Control, role: StringName) -> int:
	if control == null:
		return 0
	var resolved := _resolved_role(role)
	var px := size(resolved)
	control.add_theme_font_override(&"font", font(resolved))
	control.add_theme_font_size_override(&"font_size", px)
	control.theme_type_variation = TYPE_OF[resolved]
	control.set_meta(&"typography_role", resolved)
	if control.has_meta(&"typography_pair_id"):
		control.remove_meta(&"typography_pair_id")
		control.remove_meta(&"typography_pair_side")
	_remember(control, resolved)
	control.get_minimum_size()
	return px


static func reapply_all() -> void:
	if _bound.is_empty():
		return
	for key in _bound.keys():
		var info: Dictionary = _bound[key]
		var obj: Variant = (info["ref"] as WeakRef).get_ref()
		if obj == null or not is_instance_valid(obj):
			_bound.erase(key)
			continue
		var control := obj as Control
		if control == null:
			_bound.erase(key)
			continue
		var role: StringName = info["role"]
		var other: StringName = info.get("other", &"")
		var side := str(info.get("side", ""))
		var px := size(role)
		if side == "primary":
			px = pair(role, other).x
		elif side == "secondary":
			px = pair(other, role).y
		control.add_theme_font_size_override(&"font_size", px)
		control.get_minimum_size()


static func apply_pair(primary: Control, secondary: Control, primary_role: StringName,
		secondary_role: StringName) -> Vector2i:
	var primary_key := _resolved_role(primary_role)
	var secondary_key := _resolved_role(secondary_role)
	var sizes := pair(primary_key, secondary_key)
	var pair_id := primary.get_instance_id() if primary != null else 0
	if primary != null:
		primary.add_theme_font_override(&"font", font(primary_key))
		primary.add_theme_font_size_override(&"font_size", sizes.x)
		primary.theme_type_variation = TYPE_OF[primary_key]
		primary.set_meta(&"typography_role", primary_key)
		primary.set_meta(&"typography_pair_id", pair_id)
		primary.set_meta(&"typography_pair_side", &"primary")
		_remember(primary, primary_key, secondary_key, "primary")
		primary.get_minimum_size()
	if secondary != null:
		secondary.add_theme_font_override(&"font", font(secondary_key))
		secondary.add_theme_font_size_override(&"font_size", sizes.y)
		secondary.theme_type_variation = TYPE_OF[secondary_key]
		secondary.set_meta(&"typography_role", secondary_key)
		secondary.set_meta(&"typography_pair_id", pair_id)
		secondary.set_meta(&"typography_pair_side", &"secondary")
		_remember(secondary, secondary_key, primary_key, "secondary")
		secondary.get_minimum_size()
	return sizes


static func _allowed_sizes_for(hud: bool) -> Array[int]:
	var out: Array[int] = []
	for role in ROLES:
		var px: int = hud_size(role) if hud else size(role)
		if not out.has(px):
			out.append(px)
		var stepped := px + MIN_STEP
		if not out.has(stepped):
			out.append(stepped)
	out.sort()
	return out


static func allowed_sizes() -> Array[int]:
	return _allowed_sizes_for(false)


static func allowed_hud_sizes() -> Array[int]:
	return _allowed_sizes_for(true)


static func role_at(px: int, hud: bool = false) -> StringName:
	for role in ROLES:
		var want := hud_size(role) if hud else size(role)
		if want == px:
			return role
	return &""


static func set_audit(on: bool) -> void:
	_audit = on


static func audit_enabled() -> bool:
	return _audit


static func clear_records() -> void:
	_records.clear()
	_seen.clear()


static func records() -> Array:
	return _records


static func record(surface: StringName, role: StringName, px: int, rect: Rect2) -> void:
	if not _audit:
		return
	var key := "%s|%s|%d|%s" % [String(surface), String(role), px, str(rect)]
	if _seen.has(key):
		return
	_seen[key] = true
	_records.append({"surface": surface, "role": role, "px": px, "rect": rect})


static func legacy_size(px: int) -> int:
	return ChromeDensity.read_size(px)


static func resolve(role: Variant, surface: StringName = &"chrome") -> int:
	if role is StringName or role is String:
		var r := StringName(role)
		return hud_size(r) if surface == &"hud" else size(r)
	return legacy_size(int(role))
