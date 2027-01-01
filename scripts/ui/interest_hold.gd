class_name InterestHold
extends RefCounted

const ACTION_AUTHORITY := {
	"imenu:close": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"imenu:dismiss": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"imenu:toggle": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



var press := InterestPress.new()
var menu := InterestMenu.new()

var vp := Vector2(1600, 900)

var club_at := Callable()

var entity_at := Callable()

var hint_at := Callable()

var season_of := Callable()

var on_changed := Callable()


var _menu_press := false


var _own_release := false


var _hint_press := false


var _hint_elapsed := 0.0


func press_at(point: Vector2) -> bool:
	_hint_press = false
	_hint_elapsed = 0.0
	if menu.is_open():
		_menu_press = true
		press.clear()
		return true
	if hint_at.is_valid():
		var zone: Variant = hint_at.call(point)
		if zone is Dictionary and not (zone as Dictionary).is_empty():
			_hint_press = true
	var target := _target(point)
	var entity_id := str(target.get("id", "")) if not target.is_empty() else ""
	if entity_id == "":
		press.press(point, "")
		return false
	press.press(point, "%s:%s" % [str(target.get("kind", InterestNames.CLUB)), entity_id])
	return press.watching


func move(point: Vector2) -> void:
	if _hint_press and point.distance_to(press.at) > InterestPress.SLOP:
		_hint_press = false
	press.move(point)


func release_at(point: Vector2) -> bool:
	if _hint_press:
		var held := _hint_elapsed >= InterestPress.HOLD
		_hint_press = false
		_hint_elapsed = 0.0
		if held:
			press.clear()
			return true
	if _menu_press:
		_menu_press = false
		_menu_click(point)
		return true
	if _own_release:
		_own_release = false
		press.clear()
		return true
	return not press.release_click()


func tick(delta: float) -> bool:
	if _hint_press:
		_hint_elapsed += delta
	if not press.tick(delta):
		return false
	var target := _split(press.club)
	if not open(str(target["kind"]), str(target["id"]), press.at):
		press.clear()
		return false
	_own_release = true
	return true


func open(kind: String, entity_id: String, point: Vector2) -> bool:
	var surface := "overlay:interest"
	QueryMeter.begin(surface)
	var opened := _open(kind, entity_id, point)
	QueryMeter.end(surface)
	return opened


func _open(kind: String, entity_id: String, point: Vector2) -> bool:
	var season = _season()
	if season == null or entity_id == "" or season.record == null:
		return false
	if kind == InterestNames.PLAYER:
		menu.show_player(entity_id, _player_name(entity_id), _player_state(entity_id),
			season.record.player_interest.is_starred(entity_id), point)
		return true
	var looked: Dictionary = PLRepository.shared().club_row(entity_id)
	menu.show(entity_id, str(looked.get("name", entity_id)), str(looked.get("abbr", entity_id)),
		season.record.interest.is_interested(entity_id), point)
	return true


func click(id: String) -> bool:
	if not menu.is_open():
		return false
	_toggle(id)
	return true


func close() -> void:
	menu.close()
	_menu_press = false
	_own_release = false
	_hint_press = false
	_hint_elapsed = 0.0
	press.clear()

func is_open() -> bool:
	return menu.is_open()


func clear() -> void:
	_hint_press = false
	_hint_elapsed = 0.0
	press.clear()

func _menu_click(point: Vector2) -> void:
	_toggle(menu.hit(point, vp))


func _toggle(id: String) -> void:
	if id == InterestMenu.TOGGLE:
		var season = _season()
		if season != null:
			if menu.kind == InterestNames.PLAYER:
				season.set_player_interest(menu.club_id, not menu.followed)
			else:
				season.set_interest(menu.club_id, not menu.followed)
	menu.close()
	if on_changed.is_valid():
		on_changed.call()

func _target(point: Vector2) -> Dictionary:
	if _season() == null:
		return {}
	if entity_at.is_valid():
		var found: Variant = entity_at.call(point)
		if found is Dictionary and not (found as Dictionary).is_empty():
			var entity_id := str((found as Dictionary).get("id", ""))
			if entity_id != "":
				return {"kind": str((found as Dictionary).get("kind", InterestNames.CLUB)),
					"id": entity_id}
	if club_at.is_valid():
		var club_id := str(club_at.call(point))
		if club_id != "":
			return {"kind": InterestNames.CLUB, "id": club_id}
	return {}


static func _split(pressed: String) -> Dictionary:
	var cut := pressed.find(":")
	if cut < 0:
		return {"kind": InterestNames.CLUB, "id": pressed}
	return {"kind": pressed.substr(0, cut), "id": pressed.substr(cut + 1)}


func _player_name(player_id: String) -> String:
	var found := PLRepository.shared().player_name(player_id)
	return found if found != "" else player_id


func _player_state(player_id: String) -> String:
	var player := PLRepository.shared().player(player_id)
	if player.is_empty():
		return ""
	return "%s · %s" % [str(player.get("pos", "")), str(player.get("ovr", ""))]

func _season():
	if not season_of.is_valid():
		return null
	return season_of.call()
