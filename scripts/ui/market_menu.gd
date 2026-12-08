class_name MarketMenu
extends RefCounted


const WIDTH := 232.0
const PAD := 8.0
const ROW_H := 38.0
const DROP := 6.0
const TOGGLE_W := 44.0

const TOGGLE := "market:menu"
const CLOSE := "market:close"
const ACT := "market:act:"


static func toggle_rect(vp: Vector2, touch: bool) -> Rect2:
	return LeagueExtra.primary_rect(vp, TOGGLE_W, touch)


static func button(vp: Vector2, _touch: bool) -> Dictionary:
	return {"id": TOGGLE, "kind": "button", "label": "···", "pinned": true,
		"rect": toggle_rect(vp, _touch)}


static func width(vp: Vector2) -> float:
	return minf(WIDTH, maxf(vp.x - 48.0, 1.0))


static func band(vp: Vector2, touch: bool, count: int) -> Rect2:
	var door := toggle_rect(vp, touch)
	var w := width(vp)
	var h := ROW_H * float(maxi(count, 1)) + float(int(PAD) * 2)
	return Rect2(door.end.x - w, door.end.y + DROP, w, h)


static func items(vp: Vector2, touch: bool, verbs: Array, open: bool) -> Array:
	var out: Array = [button(vp, touch)]
	if not open or verbs.is_empty():
		return out
	var plate := band(vp, touch, verbs.size())
	var row_h: float = UiChrome.tap_h(ROW_H, touch)
	var list: Array = []
	var y := plate.position.y + PAD
	for verb in verbs:
		var row: Dictionary = verb
		list.append({"id": ACT + str(row.get("verb", "")), "kind": "choice",
			"label": str(row.get("label", "")), "selected": false,
			"disabled": bool(row.get("disabled", false)), "pinned": true,
			"rect": Rect2(plate.position.x + PAD, y,
				maxf(plate.size.x - float(int(PAD) * 2), 1.0), row_h)})
		y += row_h
	var plate_row := {"id": "", "kind": "band", "pinned": true,
		"rect": Rect2(plate.position, Vector2(plate.size.x, y - plate.position.y + PAD))}
	list.push_front(plate_row)
	list.append_array(out)
	return list


static func is_menu(id: String) -> bool:
	return id.begins_with(ACT) or id == TOGGLE or id == CLOSE


static func verb_of(id: String) -> String:
	return id.substr(ACT.length()) if id.begins_with(ACT) else ""
