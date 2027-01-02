class_name PreMatchScreen
extends Control

const ACTION_AUTHORITY := {
	"back": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"club:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"kick": {"category": "all", "scope": "world", "sim_entry": ["MatchEngine._init"], "god_coupled": false},
	"player:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"skip": {"category": "all", "scope": "world", "sim_entry": ["LeagueSeasonWatch.settle_as_auto"], "god_coupled": false},
}


signal kick_off
signal cancelled
signal skipped
signal browse(page: String, id: String)

var view: Dictionary = {}
var ui_scale := 1.0
var touch := false
var mouse := Vector2(-1000, -1000)

var buttons: Array = []

var screen: PreMatchView = null

var names := InterestNames.new()

var interest := InterestHold.new()

var menu_layer: InterestLayer = null

var _last_vp := Vector2(-1, -1)
var _dirty := true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen = PreMatchView.new(self)
	add_child(screen)
	interest.entity_at = func(p: Vector2) -> Dictionary:
		return names.entity_at(p)
	interest.season_of = func(): return LeagueSeason.active
	interest.on_changed = func(): _on_interest_changed()
	menu_layer = InterestLayer.new()
	menu_layer.hold = interest
	menu_layer.screen = self
	add_child(menu_layer)


func setup(v: Dictionary) -> void:
	view = v
	names.clear()
	_dirty = true


func current_season():
	if not interest.season_of.is_valid():
		return null
	return interest.season_of.call()


func _on_interest_changed() -> void:
	view.erase("starred_players")
	view.erase("followed_clubs")
	_dirty = true


func starred() -> Dictionary:
	var out := {}
	var listed: Variant = view.get("starred_players", null)
	if listed is Array:
		for player_id in listed:
			out[str(player_id)] = true
		return out
	var season = current_season()
	if season == null or season.record == null or season.record.player_interest == null:
		return out
	for player_id in season.record.player_interest.list():
		out[str(player_id)] = true
	return out


func followed_clubs() -> Dictionary:
	var out := {}
	var listed: Variant = view.get("followed_clubs", null)
	if listed is Array:
		for club_id in listed:
			out[str(club_id)] = true
		return out
	var season = current_season()
	if season == null or season.record == null:
		return out
	for club_id in season.record.interest.interests():
		out[str(club_id)] = true
	return out


func is_open() -> bool:
	return visible and not view.is_empty()


func design_vp() -> Vector2:
	var vp: Vector2 = size / maxf(ui_scale, 0.001)
	if (vp.x <= 0.0 or vp.y <= 0.0) and is_inside_tree():
		vp = get_viewport().get_visible_rect().size / maxf(ui_scale, 0.001)
	return vp


func _process(delta: float) -> void:
	if not is_open():
		return
	if interest.tick(delta):
		queue_redraw()
	_sync()


func _sync() -> void:
	if screen == null:
		return
	var vp := design_vp()
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	if vp == _last_vp and not _dirty:
		return
	_last_vp = vp
	_dirty = false
	buttons = screen.layout(vp)["buttons"]


func settle() -> void:
	_dirty = true
	_sync()


func refresh() -> void:
	settle()


func layout(vp: Vector2) -> Dictionary:
	if screen != null:
		buttons = screen.layout(vp)["buttons"]
	return PreMatchGeometry.geometry(vp, touch, bool(view.get("skip", false)), 0.0,
		str((view.get("news", {}) as Dictionary).get("title", "")))


func button_at(p: Vector2) -> String:
	if not is_open():
		return ""
	_sync()
	return screen.hit(p)


func rect_for(id: String) -> Rect2:
	if not is_open():
		return Rect2()
	_sync()
	return screen.rect_for(id)


func set_mouse(p: Vector2) -> void:
	mouse = p
	if screen != null:
		screen.set_mouse(p)


func click(id: String) -> void:
	if id.begins_with("club:"):
		browse.emit(WikiModel.TEAM, id.substr(5))
	elif id.begins_with("player:"):
		browse.emit(WikiModel.PLAYER, id.substr(7))
	elif id == "kick":
		kick_off.emit()
	elif id == "skip":
		if bool(view.get("skip", false)):
			skipped.emit()
	elif id == "back":
		cancelled.emit()


func key(code: int) -> bool:
	if code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_SPACE:
		kick_off.emit()
	elif code == KEY_ESCAPE or code == KEY_BACKSPACE:
		cancelled.emit()
	elif code == KEY_S:
		if not bool(view.get("skip", false)):
			return false
		skipped.emit()
	else:
		return false
	return true


static func strip_line(team: Dictionary, position: int, form: String) -> String:
	return shape_line(str(team.get("formation", "")), "", position, form)


static func shape_line(preferred: String, today: String, position: int, form: String) -> String:
	return shapes_line(preferred, today, position, form, true)


static func shapes_line(preferred: String, today: String, position: int = 0, form: String = "",
		named: bool = true) -> String:
	var parts: Array = []
	if preferred != "":
		parts.append(("PREFERRED " + preferred) if named else preferred)
	if today != "" and today != preferred:
		parts.append("TODAY " + today)
	if position > 0:
		parts.append(PreMatchCopy.place(position).to_upper())
	if form != "":
		parts.append(form)
	return " · ".join(PackedStringArray(parts))


static func strip_fit(preferred: String, today: String, position: int, form: String,
		font: Font, px: int, width: float) -> String:
	var steps: Array = [
		shapes_line(preferred, today, position, form, true),
		shapes_line(preferred, today, position, form, false),
		shapes_line(preferred, today, position, "", false),
		shapes_line(preferred, today, 0, "", false),
	]
	for text in steps:
		if font == null or width <= 0.0 or _fits(str(text), font, px, width):
			return str(text)
	return LeagueColumns.fit_name(str(steps[steps.size() - 1]), font, px, width)


static func _fits(text: String, font: Font, px: int, width: float) -> bool:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width
