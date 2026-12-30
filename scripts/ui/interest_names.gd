class_name InterestNames
extends RefCounted


const CLUB := "club"
const PLAYER := "player"

var zones: Array = []
var _seen := {}


func clear() -> void:
	zones.clear()
	_seen.clear()


func add(rect: Rect2, club_id: String) -> void:
	add_entity(rect, club_id, CLUB)


func add_player(rect: Rect2, player_id: String) -> void:
	add_entity(rect, player_id, PLAYER)


func add_entity(rect: Rect2, entity_id: String, kind: String = CLUB) -> void:
	if entity_id == "" or rect.size.x <= 0.0:
		return
	var key := "%s|%s|%d|%d|%d|%d" % [kind, entity_id, int(rect.position.x),
		int(rect.position.y), int(rect.size.x), int(rect.size.y)]
	if _seen.has(key):
		return
	_seen[key] = true
	zones.append({"rect": rect, "kind": kind, "id": entity_id, "club_id": entity_id})


func at(p: Vector2) -> String:
	var found := entity_at(p)
	return str(found.get("id", "")) if str(found.get("kind", "")) == CLUB else ""


func entity_at(p: Vector2) -> Dictionary:
	for i in range(zones.size() - 1, -1, -1):
		if (zones[i]["rect"] as Rect2).has_point(p):
			return {"kind": str(zones[i].get("kind", CLUB)), "id": str(zones[i]["id"])}
	return {}


static func width(font: Font, s: String, size: int) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, ChromeDensity.read_size(size)).x


static func lead(rect: Rect2, font: Font, text: String, size: int,
		inset: float = 0.0) -> Rect2:
	var room: float = maxf(rect.size.x - inset, 0.0)
	return Rect2(rect.position.x + inset, rect.position.y,
		clampf(width(font, text, size), 0.0, room), rect.size.y)


static func trail(rect: Rect2, font: Font, text: String, size: int,
		inset: float = 0.0) -> Rect2:
	var w: float = minf(width(font, text, size), maxf(rect.size.x - inset, 0.0))
	return Rect2(rect.end.x - inset - w, rect.position.y, maxf(w, 0.0), rect.size.y)


static func run(c: CanvasItem, names: InterestNames, club_id: String, s: String,
		at: Vector2, size: int, ink: Color, font: Font) -> float:
	UiChrome.text(c, at, s, size, ink, font)
	if names != null:
		names.add(strip(font, s, at.x, at.y, size), club_id)
	return width(font, s, size)


static func run_player(c: CanvasItem, names: InterestNames, player_id: String, s: String,
		at: Vector2, size: int, ink: Color, font: Font) -> float:
	UiChrome.text(c, at, s, size, ink, font)
	if names != null:
		names.add_player(strip(font, s, at.x, at.y, size), player_id)
	return width(font, s, size)


static func strip(font: Font, s: String, x: float, baseline: float, size: int) -> Rect2:
	var px := float(ChromeDensity.read_size(size))
	return Rect2(x, baseline - px, maxf(width(font, s, size), 12.0), px + 4.0)
