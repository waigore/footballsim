extends Control


const C_PANEL := UiChrome.C_PANEL
const C_TEXT := UiChrome.C_TEXT
const C_DIM := UiChrome.C_DIM
const C_GOLD := UiChrome.C_GOLD

var game = null
var engine = null

var f_bold: Font
var f_med: Font
var f_body: Font


var interest := InterestHold.new()

var menu_layer: InterestLayer = null


var followed := {}
var followed_of = null


var _followed_bound = null


var buttons: Array:
	get:
		return chrome.buttons
var mouse := Vector2.ZERO
var hover_button := -1


var ui_scale := 1.0
var touch := false


var hud_visible := true
var slide := 1.0
var on_hud_changed = null
var stats_scroll := 0


var ticker: HudCommentary = null
var manager_card: HudManagers = null
var dugout: HudDugout = null
var card: HudPlayerCard = null


var chrome := HudChrome.new()
var top_band := HudTopBand.new()
var roster_band := HudRosterBand.new()
var controls_band := HudControlsBand.new()
var banners_band := HudBannersBand.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	f_bold = UiTheme.bold()
	f_med = UiTheme.medium()
	f_body = UiTheme.body()
	ticker = HudCommentary.new(C_PANEL, C_GOLD, C_TEXT, C_DIM)
	manager_card = HudManagers.new(C_PANEL, C_GOLD, C_TEXT, C_DIM)
	dugout = HudDugout.new(C_GOLD, C_TEXT, C_DIM)
	card = HudPlayerCard.new(C_PANEL, C_GOLD, C_TEXT, C_DIM)


	interest.club_at = func(p: Vector2) -> String:
		if engine == null:
			return ""
		var id := button_at(p)
		if id == "team_0":
			return str(engine.teams[0]["id"])
		if id == "team_1":
			return str(engine.teams[1]["id"])
		return ""
	interest.entity_at = func(p: Vector2) -> Dictionary:
		if engine == null or card == null or game == null:
			return {}
		if not hud_visible:
			return {}
		if str(engine.phase) == "full_time" and bool(game.get("result_hold")):
			return {}
		var focused = card.player(engine, game)
		if focused == null:
			return {}
		var key := str(focused.key)
		if key == "":
			return {}
		var box: Rect2 = card.rect_for(design_vp())
		if box.size.x <= 0.0 or box.size.y <= 0.0 or not box.has_point(p):
			return {}
		return {"kind": InterestNames.PLAYER, "id": key}
	interest.season_of = func(): return LeagueSeason.active
	interest.on_changed = func():
		_read_followed()
		queue_redraw()
	menu_layer = InterestLayer.new()
	menu_layer.hold = interest
	menu_layer.screen = self
	add_child(menu_layer)


func design_vp() -> Vector2:
	return get_viewport().get_visible_rect().size / maxf(ui_scale, 0.001)

func _process(d: float) -> void:
	if ticker != null:
		ticker.tick(d, engine, game)
	if manager_card != null:
		manager_card.tick(d, engine, game)
	if interest.tick(d):
		queue_redraw()
	if LeagueSeason.active != followed_of:
		_read_followed()


	var target: float = 1.0 if hud_visible else 0.0
	if slide != target:
		slide = move_toward(slide, target, d / HudLayout.HUD_SLIDE_SECONDS)
	queue_redraw()


func set_hud_visible(on: bool, from_pref := false) -> void:
	var surface := "match:hud"
	QueryMeter.begin(surface)
	_set_hud_visible(on, from_pref)
	QueryMeter.end(surface)


func _set_hud_visible(on: bool, from_pref: bool) -> void:
	hud_visible = on
	if not on and dugout != null:
		dugout.dismiss()
	if from_pref:
		slide = 1.0 if on else 0.0
	queue_redraw()
	if not from_pref and on_hud_changed != null:
		on_hud_changed.call(on)

func toggle_hud() -> void:
	set_hud_visible(not hud_visible)


func toggle_dugout() -> void:
	if dugout == null:
		return
	dugout.toggle()
	hud_visible = true
	queue_redraw()


func open_dugout() -> void:
	if dugout == null:
		return
	dugout.show()
	hud_visible = true
	queue_redraw()


func close_dugout() -> void:
	if dugout == null:
		return
	dugout.dismiss()
	queue_redraw()


func scroll_dugout(delta: int) -> void:
	if dugout == null:
		return
	dugout.scroll_by(delta, engine, design_vp())
	queue_redraw()


func scroll_stats(delta: int) -> void:
	stats_scroll = clampi(stats_scroll + delta, 0, HudStatsPage.scroll_max(design_vp()))
	queue_redraw()


func toggle_player_stats() -> void:
	if card == null:
		return
	card.stats_open = not card.stats_open
	Prefs.save_player_stats(card.stats_open)
	queue_redraw()


func _read_followed() -> void:
	var season = LeagueSeason.active
	if _followed_bound != season:
		if _followed_bound != null and is_instance_valid(_followed_bound) \
				and _followed_bound.state_changed.is_connected(_read_followed):
			_followed_bound.state_changed.disconnect(_read_followed)
		_followed_bound = season
		if season != null and not season.state_changed.is_connected(_read_followed):
			season.state_changed.connect(_read_followed)
	followed_of = season
	followed = LeagueInterestMark.set_of(season.state().get("interests", [])) \
		if season != null else {}
	queue_redraw()

func _draw() -> void:
	if game == null or engine == null:
		return
	var model := HudMatchContext.read_scene(game)
	chrome.buttons.clear()
	var vp := design_vp()
	var p := HudPaint.new(chrome, vp)


	var held: bool = str(engine.phase) == "full_time" and model.result_hold
	if not held:
		chrome.add_button("hud", HudLayout.hud_toggle_rect(vp, touch), toggle_label(), "U")
	p.followed = followed
	roster_band.ui_scale = ui_scale
	roster_band.touch = touch
	roster_band.mouse = mouse
	banners_band.touch = touch


	banners_band.chrome_hidden = not hud_visible and slide <= 0.0
	var lift: float = 1.0 - slide
	roster_band.world_labels(p, self, engine, model, f_bold, HudControlsPage.marker_block(vp, touch, lift))
	if lift < 1.0:


		draw_set_transform(Vector2(0.0, -HudLayout.HUD_SLIDE_TOP * lift))
		top_band.meta(p, self, engine, model, touch, mouse, f_bold, f_med)
		roster_band.stats(p, self, engine, f_bold, f_med, stats_scroll)
		if manager_card != null and (dugout == null or not dugout.visible()):
			manager_card.draw(self, vp, f_bold, f_med, engine)
		if dugout != null:
			dugout.draw(p, self, vp, f_bold, f_med, engine, touch)
		draw_set_transform(Vector2(0.0, HudLayout.HUD_SLIDE_BOTTOM * lift))
		controls_band.controls(p, self, game, touch, mouse, f_bold, f_med, str(engine.phase))
		if ticker != null:
			ticker.draw(self, vp, f_bold, f_med, game)
		roster_band.status(p, self, model, controls_band.speed_label(game), f_bold, f_med, str(engine.phase))


		if hud_visible and card != null:
			card.touch = touch
			card.mode = Prefs.load_attrs()
			card.stats_open = Prefs.load_player_stats(touch or HudLayout.is_compact(vp))
			var card_box: Rect2 = card.rect_for(vp)
			if card_box.size.x > 0.0 and card_box.size.y > 0.0:
				card.draw(self, vp, f_bold, f_med, engine, game)
				if card.player(engine, game) != null:
					chrome.add_button("profile", card.profile_rect(vp), "PROFILE", "")
					if not HudPlayerCardGeometry.uses_strip(vp) \
							or card_box.size.y >= HudPlayerCardGeometry.COMPACT_STATS_MIN_H:
						chrome.add_button("card:stats", card.stats_door(vp), "STATS", "")
					var door: Rect2 = card.attrs_rect(vp)
					if HudPlayerCardGeometry.uses_strip(vp):
						chrome.add_button("attrs:sheet", door, "FULL SHEET", "")
					else:
						var half: float = (door.size.x - 6.0) * 0.5
						chrome.add_button("attrs:SIMPLIFIED",
							Rect2(door.position, Vector2(half, door.size.y)), "SIMPLE", "")
						chrome.add_button("attrs:FULL",
							Rect2(door.position + Vector2(half + 6.0, 0.0), Vector2(half, door.size.y)),
							"FULL", "")
			roster_band.tooltip(p, self, engine, model, f_bold, f_med)
		draw_set_transform(Vector2.ZERO)


	top_band.scoreboard(p, self, engine, model, f_bold, f_med)
	top_band.flags(p, self, model, touch, f_bold, str(engine.phase))
	banners_band.events(p, self, engine, model, f_bold, f_med)
	banners_band.intro(p, self, engine, model, f_bold, f_med)
	banners_band.paused(p, self, engine, model, f_bold, f_med)
	banners_band.vignette(p, self)
	_draw_toggle(p, vp, held)
	_draw_camera_pill(p, vp, held)


	if held:
		chrome.buttons.clear()


func toggle_label() -> String:
	return "HIDE HUD" if hud_visible else "SHOW HUD"

func _draw_toggle(p: HudPaint, vp: Vector2, dead: bool = false) -> void:
	var r: Rect2 = HudLayout.hud_toggle_rect(vp, touch)
	var hovered := not dead and r.has_point(mouse)
	var label := toggle_label()
	p.panel(self, Color(0.02, 0.03, 0.04, 0.92 if hovered else 0.62), r, 8,
		Color(1, 1, 1, 0.18 if hovered else 0.10))
	var size := UiTypography.hud_size(&"label")
	var x: float = r.position.x + 12.0
	var ink: Color = UiChrome.C_TEXT if hovered or not hud_visible else UiChrome.C_DIM
	if dead:
		ink = Color(UiChrome.C_DIM.r, UiChrome.C_DIM.g, UiChrome.C_DIM.b, 0.55)
	p.text(self, Vector2(x, r.position.y + r.size.y * 0.5 + float(size) * 0.36), label, &"label",
		ink, f_bold)
	if not touch and not dead:
		p.text_r(self, r.end.x - 12.0, r.position.y + r.size.y * 0.5
			+ float(UiTypography.hud_size(&"caption")) * 0.36, "U", &"caption", UiChrome.C_DIM, f_med)


func _camera_host() -> Variant:
	if game == null:
		return null
	return game.get("camera")


func _draw_camera_pill(p: HudPaint, vp: Vector2, dead: bool) -> void:
	var cam = _camera_host()
	if cam == null:
		return
	var phone: bool = touch or HudLayout.is_compact(vp)
	var label: String = str(cam.pill_label(phone))
	if label == "":
		return
	var r: Rect2 = HudLayout.camera_pill_rect(vp, touch)
	var hovered := not dead and r.has_point(mouse)
	p.panel(self, Color(0.02, 0.03, 0.04, 0.92 if hovered else 0.62), r, 8,
		Color(1, 1, 1, 0.18 if hovered else 0.10))
	var size := UiTypography.hud_size(&"label")
	var x: float = r.position.x + 12.0
	var ink: Color = UiChrome.C_TEXT if hovered or not hud_visible else UiChrome.C_DIM
	if dead:
		ink = Color(UiChrome.C_DIM.r, UiChrome.C_DIM.g, UiChrome.C_DIM.b, 0.55)
	p.text(self, Vector2(x, r.position.y + r.size.y * 0.5 + float(size) * 0.36), label, &"label",
		ink, f_bold)
	var hint: String = str(cam.pill_hint(phone))
	if not phone and not dead:
		p.text_r(self, r.end.x - 12.0, r.position.y + r.size.y * 0.5
			+ float(UiTypography.hud_size(&"caption")) * 0.36, hint, &"caption",
			UiChrome.C_DIM, f_med)
	if not dead:
		chrome.add_button("camera", r, label, hint)


func chrome_claims(p: Vector2) -> bool:
	if button_at(p) != "":
		return true
	var vp := design_vp()
	if HudLayout.hud_toggle_rect(vp, touch).has_point(p):
		return true
	var cam = _camera_host()
	if cam != null:
		var phone: bool = touch or HudLayout.is_compact(vp)
		if str(cam.pill_label(phone)) != "" \
				and HudLayout.camera_pill_rect(vp, touch).has_point(p):
			return true
	if not hud_visible and slide <= 0.0:
		return false
	if HudControlsPage.rect(vp, touch).has_point(p):
		return true
	if HudLayout.commentary_rect(vp).has_point(p):
		return true
	if HudStatsPage.rect(vp).has_point(p):
		return true
	if dugout != null and dugout.visible() and dugout.box.has_point(p):
		return true
	if manager_card != null and manager_card.visible() and manager_card.box.has_point(p):
		return true
	if hud_visible and card != null and card.player(engine, game) != null \
			and card.rect_for(vp).has_point(p):
		return true
	return false


func button_at(p: Vector2) -> String:

	if interest.is_open():
		return interest.menu.hit(p, design_vp())
	var hit := chrome.button_at(p)
	if hit == "camera":
		return "camera"
	if hud_visible and dugout != null and dugout.visible():
		if hit.begins_with("dugout:"):
			return hit
	if hit == "hud":
		return "hud"
	if hud_visible and manager_card != null and manager_card.button_at(p) \
			and (dugout == null or not dugout.visible()):
		return "manager_card"
	return hit
