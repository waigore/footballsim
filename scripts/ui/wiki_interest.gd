class_name WikiInterest
extends RefCounted


const W := 132.0
const COMPACT_W := 44.0
const GAP := 8.0
const ICON := "res://assets/ui/league/star.png"
const ICON_PX := 15.0

static var _star_texture: Texture2D = null


static func target(top: Dictionary, season) -> String:
	if season == null or season.record == null:
		return ""
	var page := str(top.get("page", ""))
	if page != WikiModel.TEAM and page != WikiModel.PLAYER:
		return ""
	return str(top.get("id", ""))


static func is_player(top: Dictionary) -> bool:
	return str(top.get("page", "")) == WikiModel.PLAYER


static func followed_set(season) -> Dictionary:
	if season == null or season.record == null:
		return {}
	var out := LeagueInterestMark.set_of(season.state().get("interests", []))
	for player_id in season.state().get("player_interests", []):
		out[str(player_id)] = true
	return out


static func followed(season: LeagueSeason, club_id: String) -> bool:
	if season == null or season.record == null or club_id == "":
		return false
	return season.record.interest.is_interested(club_id)


static func starred(season: LeagueSeason, player_id: String) -> bool:
	if season == null or season.record == null or player_id == "":
		return false
	return season.record.player_interest.is_starred(player_id)


static func label(season: LeagueSeason, club_id: String) -> String:
	return "FOLLOWING" if followed(season, club_id) else "FOLLOW"


static func player_label(season: LeagueSeason, player_id: String) -> String:
	return "STARRED" if starred(season, player_id) else "STAR"


static func width(compact: bool) -> float:
	return COMPACT_W if compact else W


static func rect(vp: Vector2, back_rect: Rect2, close_rect: Rect2,
		compact: bool = false) -> Rect2:
	var w := width(compact)
	var r := Rect2(close_rect.position.x - w - GAP, back_rect.position.y, w, back_rect.size.y)
	if r.position.x < back_rect.end.x + GAP or r.end.x > vp.x:
		return Rect2()
	return r


static func star_texture() -> Texture2D:
	if _star_texture == null and ResourceLoader.exists(ICON):
		_star_texture = load(ICON) as Texture2D
	return _star_texture


static func show(view: WikiChromeView, r: Rect2, text: String, starred_on: bool,
		hovered: bool, compact: bool = false) -> void:
	var gold := Color(0.96, 0.78, 0.30)
	if starred_on:
		view.panel(r, Color(gold, 0.16), 8, Color(gold, 0.55), 1)
	else:
		view.button(r, "", &"label", hovered, false)
	var tint: Color = gold if starred_on else (
		WikiChrome.GOLD if compact else WikiChrome.DIM)
	var box: float = minf(ICON_PX + 5.0, maxf(r.size.y - 8.0, 0.0))
	var at := Vector2(r.position.x + 12.0, r.get_center().y - box * 0.5)
	if compact:
		at.x = r.get_center().x - box * 0.5
		view.icon(Rect2(at, Vector2(box, box)), star_texture(), tint)
		return
	view.icon(Rect2(at, Vector2(box, box)), star_texture(), tint)
	view.text_center(r.get_center().x + 12.0, r.position.y + r.size.y * 0.66, text, &"label", true,
		WikiChrome.GOLD if starred_on else WikiChrome.TEXT)


static func door(top: Dictionary, season, vp: Vector2, back_rect: Rect2,
		close_rect: Rect2, compact: bool = false) -> Dictionary:
	var entity_id := target(top, season)
	if entity_id == "":
		return {}
	var r := rect(vp, back_rect, close_rect, compact)
	if r.size.x <= 0.0:
		return {}
	if is_player(top):
		var on := starred(season, entity_id)
		return {"id": "pstar:" + entity_id, "player_id": entity_id, "rect": r,
			"text": player_label(season, entity_id), "followed": on}
	var followed_on := followed(season, entity_id)
	return {"id": "interest:" + entity_id, "club_id": entity_id, "rect": r,
		"text": label(season, entity_id), "followed": followed_on}
