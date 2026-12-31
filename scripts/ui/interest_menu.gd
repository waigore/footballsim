class_name InterestMenu
extends RefCounted


const TOGGLE := "imenu:toggle"

const CLOSE := "imenu:close"

const DISMISS := "imenu:dismiss"

const W := 320.0
const H := 116.0

const EDGE := 12.0

const DROP := 12.0

const TOP := 8.0
const LINE_AIR := 4.0
const DOOR_TOP_GAP := 8.0
const DOOR_H := 38.0
const BOTTOM := 8.0
const EYEBROW_ROLE := &"caption"
const NAME_ROLE := &"subhead"
const STATE_ROLE := &"caption"
const DOOR_ROLE := &"body"
const CLOSE_ROLE := &"lead"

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
	var h: float = height()
	var x: float = clampf(at.x - 12.0, EDGE, maxf(vp.x - w - EDGE, EDGE))
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	var y: float = at.y + DROP
	if y + h > floor_y - EDGE:
		y = at.y - h - DROP
	y = clampf(y, EDGE, maxf(floor_y - EDGE - h, EDGE))
	return Rect2(x, y, w, h)


func door_rect(vp: Vector2) -> Rect2:
	var r := rect(vp)
	return Rect2(r.position.x + 14.0, r.position.y + door_top(), r.size.x - 28.0, DOOR_H)


static func baselines() -> Array:
	var cap_font: Font = UiTypography.font(EYEBROW_ROLE)
	var cap_px: int = UiTypography.size(EYEBROW_ROLE)
	var name_font: Font = UiTypography.font(NAME_ROLE)
	var name_px: int = UiTypography.size(NAME_ROLE)
	var eyebrow: float = TOP + ChromeRhythm.ascent(cap_font, cap_px)
	var name: float = eyebrow + ChromeRhythm.descent(cap_font, cap_px) + LINE_AIR \
		+ ChromeRhythm.ascent(name_font, name_px)
	var state: float = name + ChromeRhythm.descent(name_font, name_px) + LINE_AIR \
		+ ChromeRhythm.ascent(cap_font, cap_px)
	return [eyebrow, name, state]


static func door_top() -> float:
	var bases: Array = baselines()
	var cap_font: Font = UiTypography.font(STATE_ROLE)
	var cap_px: int = UiTypography.size(STATE_ROLE)
	return float(bases[2]) + ChromeRhythm.descent(cap_font, cap_px) + DOOR_TOP_GAP


static func height() -> float:
	return maxf(H, door_top() + DOOR_H + BOTTOM)


func close_rect(vp: Vector2) -> Rect2:
	var r := rect(vp)
	if touch:
		return Rect2(r.end.x - 52.0, r.position.y + 6.0, 44.0, 44.0)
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
