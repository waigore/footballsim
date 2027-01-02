class_name PreMatchPitch
extends RefCounted


const GRASS := Color(0.045, 0.115, 0.068)
const LINE := Color(1, 1, 1, 0.20)


class Pitch extends Control:
	var fonts: Dictionary = {}
	var team: Dictionary = {}
	var xi: Array = []
	var captain := ""
	var mirror := false
	var followed: Dictionary = {}
	var touch := false

	var zones: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_side(next_team: Dictionary, next_xi: Array, next_captain: String,
			next_mirror: bool) -> void:
		team = next_team
		xi = next_xi
		captain = next_captain
		mirror = next_mirror
		zones = PreMatchPitch.zone_list(Rect2(Vector2.ZERO, size), team, xi, mirror, touch)
		queue_redraw()

	func _draw() -> void:
		zones.clear()
		PreMatchPitch.draw(self, Rect2(Vector2.ZERO, size), team, xi, captain, fonts, mirror,
			zones, followed, touch)


# gd-tools: no cover start
static func draw(c: CanvasItem, rect: Rect2, team: Dictionary, xi: Array,
		captain_id: String, fonts: Dictionary, mirror: bool, zones: Array = [],
		followed: Dictionary = {}, touch := false) -> void:
	if rect.size.x < 8.0 or rect.size.y < 8.0:
		return
	c.draw_rect(rect, GRASS)
	c.draw_rect(rect, LINE, false, 1.0)
	var mid_x := rect.position.x + rect.size.x * 0.5
	var mid_y := rect.get_center().y
	c.draw_line(Vector2(mid_x, rect.position.y), Vector2(mid_x, rect.end.y), LINE, 1.0)
	c.draw_arc(Vector2(mid_x, mid_y), rect.size.y * 0.13, 0.0, TAU, 28, LINE, 1.0)
	var box_w := rect.size.x * 0.15
	var box_h := rect.size.y * 0.52
	c.draw_rect(Rect2(rect.position.x, mid_y - box_h * 0.5, box_w, box_h), LINE, false, 1.0)
	c.draw_rect(Rect2(rect.end.x - box_w, mid_y - box_h * 0.5, box_w, box_h), LINE, false, 1.0)
	var named := named_at(rect, touch)
	var shirt: Color = team.get("color", UiChrome.C_GOLD)
	var ink := Kits.ink(shirt)
	var bold: Font = fonts["bold"]
	for entry in _slots(rect, team, xi, mirror):
		var p: Dictionary = entry["player"]
		var at: Vector2 = entry["at"]
		var planted: float = entry["radius"]
		if str(p.get("id", "")) == captain_id:
			c.draw_circle(at, planted + 2.5, UiChrome.C_GOLD)
		c.draw_circle(at, planted, shirt)
		c.draw_arc(at, planted, 0.0, TAU, 20, Color(0, 0, 0, 0.45), 1.0)
		var num_text := str(int(p.get("number", 0)))
		var num_w: float = bold.get_string_size(num_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		UiChrome.text_px(c, Vector2(at.x - num_w * 0.5, at.y + 3.5), num_text, 10, ink, bold)
		if named:
			var ink_name: Color = UiChrome.C_GOLD if followed.has(str(p.get("id", ""))) \
				else UiChrome.C_TEXT
			var name_text := str(entry["label"])
			var name_w: float = bold.get_string_size(name_text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
			UiChrome.text_px(c, Vector2(at.x - name_w * 0.5, at.y + planted + 11.0),
				name_text, 10, ink_name, bold)
			if str(p.get("id", "")) != "":
				zones.append({"player_id": str(p.get("id", "")),
					"rect": entry["zone"] as Rect2})

# gd-tools: no cover end


static func named_at(rect: Rect2, touch: bool) -> bool:
	return rect.size.x >= 300.0 and rect.size.y >= 120.0 and not touch


static func zone_list(rect: Rect2, team: Dictionary, xi: Array, mirror: bool,
		touch := false) -> Array:
	var out: Array = []
	if not named_at(rect, touch):
		return out
	for entry in _slots(rect, team, xi, mirror):
		var p: Dictionary = entry["player"]
		if str(p.get("id", "")) != "":
			out.append({"player_id": str(p.get("id", "")),
				"rect": entry["zone"] as Rect2})
	return out


static func _slots(rect: Rect2, team: Dictionary, xi: Array, mirror: bool) -> Array:
	var out: Array = []
	var radius := clampf(rect.size.y * 0.034, 4.0, 9.0)
	var formation := str(team.get("formation", TeamData.DEFAULT_FORMATION))
	var row := 0
	var bold := UiTheme.bold()
	for p in xi:
		var index := int(p.get("shirt", 0))
		if index <= 0:
			index = row + 1
		row += 1
		var slot := TeamData.slot_at(formation, index - 1)
		var x := 1.0 - slot.x if mirror else slot.x
		var at := Vector2(rect.position.x + x * rect.size.x, rect.position.y + slot.y * rect.size.y)
		at.x = clampf(at.x, rect.position.x + radius, rect.end.x - radius)
		at.y = clampf(at.y, rect.position.y + radius, rect.end.y - radius)
		var room := rect.size.x * 0.21
		var label := LeagueColumns.fit_name(short_name(str(p.get("name", ""))), bold, 10, room)
		var wide := minf(room, bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 8.0)
		var zx := clampf(at.x - wide * 0.5, rect.position.x,
			maxf(rect.end.x - wide, rect.position.x))
		out.append({"player": p, "at": at, "radius": radius, "room": room, "label": label,
			"zone": Rect2(zx, at.y + radius, wide, 14.0)})
	return out


static func short_name(name: String) -> String:
	var parts := name.strip_edges().split(" ", false)
	if parts.size() <= 1:
		return name.strip_edges().to_upper()
	return str(parts[parts.size() - 1]).to_upper()
