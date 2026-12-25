class_name InterestMenu
extends RefCounted


const TOGGLE := "imenu:toggle"

const CLOSE := "imenu:close"

const DISMISS := "imenu:dismiss"

const W := 320.0
const H := 122.0

const EDGE := 12.0

const DROP := 12.0

var club_id := ""

var kind := InterestNames.CLUB

var name := ""
var abbr := ""
var meta := ""
var followed := false
var at := Vector2.ZERO

var mouse := Vector2(-1000, -1000)

var touch := false
var cache := {}

func show(club: String, club_name: String, club_abbr: String, is_followed: bool,
		point: Vector2) -> void:
	kind = InterestNames.CLUB
	club_id = club
	name = club_name
	abbr = club_abbr
	meta = ""
	followed = is_followed
	at = point

func show_player(player_id: String, player_name: String, player_meta: String,
		is_starred: bool, point: Vector2) -> void:
	kind = InterestNames.PLAYER
	club_id = player_id
	name = player_name
	abbr = ""
	meta = player_meta
	followed = is_starred
	at = point

func close() -> void:
	club_id = ""
	name = ""
	abbr = ""
	meta = ""

func is_open() -> bool:
	return club_id != ""

func is_player() -> bool:
	return kind == InterestNames.PLAYER

func eyebrow() -> String:
	return "PLAYERS OF INTEREST" if is_player() else "TEAMS OF INTEREST"

func rect(vp: Vector2) -> Rect2:
	var w: float = minf(W, maxf(vp.x - EDGE * 2.0, 120.0))
	var x: float = clampf(at.x - 12.0, EDGE, maxf(vp.x - w - EDGE, EDGE))
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	var y: float = at.y + DROP
	if y + H > floor_y - EDGE:
		y = at.y - H - DROP
	y = clampf(y, EDGE, maxf(floor_y - EDGE - H, EDGE))
	return Rect2(x, y, w, H)


func door_rect(vp: Vector2) -> Rect2:
	var r := rect(vp)
	return Rect2(r.position.x + 14.0, r.position.y + 68.0, r.size.x - 28.0, 38.0)


func close_rect(vp: Vector2) -> Rect2:
	var r := rect(vp)
	return Rect2(r.end.x - 40.0, r.position.y + 10.0, 28.0, 26.0)


func hit(p: Vector2, vp: Vector2) -> String:
	if not is_open():
		return ""
	if door_rect(vp).has_point(p):
		return TOGGLE
	if close_rect(vp).has_point(p):
		return CLOSE
	return DISMISS


func door_label() -> String:
	if is_player():
		return "REMOVE STAR" if followed else "STAR PLAYER"
	if followed:
		return "STOP FOLLOWING %s" % abbr
	return "FOLLOW %s" % abbr


func state_line() -> String:
	if is_player():
		if followed:
			return "STARRED · PINNED AT THE TOP OF TRANSFERS"
		return "NOT STARRED · STAR TO PIN IN TRANSFERS"
	if followed:
		return "FOLLOWED  ·  ITS GAMES DEFAULT TO WATCH"
	return "NOT FOLLOWED  ·  FOLLOW TO DEFAULT ITS GAMES TO WATCH"


func close_hint() -> String:
	return "TAP ELSEWHERE TO CLOSE" if touch else "CLICK ELSEWHERE TO CLOSE"
