class_name OverlayFrame
extends RefCounted


var game = null


func _init(host: Node) -> void:
	game = host


func overlay_scale(hud_layer: CanvasLayer, dev: DevCapture) -> Dictionary:
	var hud: float = HudLayout.overlay_scale()
	var handheld := false
	if dev != null and dev.ui_scale > 0.0:
		hud = dev.ui_scale
		handheld = true
	var compact: bool = HudLayout.is_compact(game.get_viewport_rect().size / hud)
	if hud_layer != null:
		hud_layer.transform = Transform2D.IDENTITY.scaled(Vector2(hud, hud))
	return {
		"hud": hud,
		"touch": handheld or game.touch,
		"chrome": maxf(hud, ChromeDensity.non_match_scale()),
		"token": 1.5 if compact else 1.0,
	}


func visible_scale() -> float:
	if game.menus != null and game.menus.active():
		return game.chrome_scale
	if game.wiki_host != null and game.wiki_host.is_open():
		return game.chrome_scale
	if game.prematch != null and game.prematch.is_open():
		return game.chrome_scale
	return game.hud_scale


func sync_type_density() -> void:
	TypeDensity.apply(game.get_viewport(), visible_scale())


func fit_camera() -> void:
	if game.camera == null:
		return
	var vp: Vector2 = game.get_viewport_rect().size
	var scale := maxf(game.hud_scale, 0.001)
	var design_vp: Vector2 = vp / scale
	var geo := HudLayout.pitch_fit(vp, game.hud_scale, game.touch)
	geo["vp_px"] = vp
	geo["hud_scale"] = scale
	geo["design_vp"] = design_vp
	geo["touch"] = game.touch
	geo["compact"] = HudLayout.is_compact(design_vp)
	geo["band"] = HudLayout.pitch_band(design_vp, game.touch)
	game.camera.apply_fit(geo)


func sync_overlays(hud_layer: CanvasLayer, dev: DevCapture) -> void:
	var scales: Dictionary = overlay_scale(hud_layer, dev)
	game.hud_scale = float(scales["hud"])
	game.touch = bool(scales["touch"])
	game.chrome_scale = float(scales["chrome"])
	ChromeDensity.sync(game.chrome_scale, game.get_viewport(), -1.0, game.hud_scale)
	game.token_scale = float(scales["token"])
	game.actors.token_scale = game.token_scale
	game.hud.ui_scale = game.hud_scale
	game.hud.touch = game.touch
	hud_layer.transform = Transform2D.IDENTITY.scaled(Vector2(game.hud_scale, game.hud_scale))
	var frame := Transform2D.IDENTITY.scaled(Vector2(game.chrome_scale, game.chrome_scale))
	if game.sel_layer != null:
		game.sel_layer.transform = frame
		game.selector.ui_scale = game.chrome_scale
		game.selector.touch = game.touch
	if game.wiki_host != null:
		game.wiki_host.sync_scale()
	if game.prematch != null:
		game.prematch.sync(frame, game.chrome_scale, game.touch)
	if game.menus != null:
		game.menus.sync(frame, game.chrome_scale, game.touch)
	fit_camera()
	sync_type_density()
