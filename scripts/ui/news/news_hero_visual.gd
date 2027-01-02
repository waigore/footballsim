class_name NewsHeroVisual
extends NewsHeroPlate

const ART_ALPHA_OVER_PHOTO := 0.55


func _init(article: Dictionary = {}, facts: Dictionary = {}, card_copy: Dictionary = {},
		bucket: String = "thumb", currency: String = "",
		unread_followed: bool = false) -> void:
	super._init()
	show_article(article, facts, card_copy, bucket, currency, unread_followed)


static func bucket_for_width(width: float) -> String:
	if width >= 600.0:
		return "hero_wide"
	if width >= 340.0:
		return "hero_narrow"
	return "thumb"


func show_article(article: Dictionary = {}, facts: Dictionary = {}, card_copy: Dictionary = {},
		bucket: String = "thumb", currency: String = "",
		unread_followed: bool = false) -> void:
	_article = article
	_facts = facts.duplicate()
	if _facts.is_empty():
		_facts = NewsCopyText.row_facts(article)
	_copy = card_copy.duplicate()
	_currency = currency
	_unread = unread_followed
	size_bucket = bucket if NewsProceduralTex.SIZES.has(bucket) else "thumb"
	kind = NewsVisualCache.effective_kind(_article, _facts)
	_texts = NewsHeroCopy.build(_article, _facts, _copy, kind, _currency)
	_pal = _palette_for()
	var seed := int(_article.get("seed", 0))
	_apply_layering(NewsBackdropCatalog.texture_for(kind, seed, _facts))
	_wash.color = _pal["pal"]["wash"] as Color
	_art.texture = NewsVisualCache.get_or_bake(_article, _facts, size_bucket)
	_layout()


func _apply_layering(backdrop: Texture2D) -> void:
	_backdrop.texture = backdrop
	_backdrop.visible = backdrop != null
	_wash.visible = backdrop == null
	_art.modulate.a = 1.0 if backdrop == null else ART_ALPHA_OVER_PHOTO


func _palette_for() -> Dictionary:
	var prefix := ""
	match kind:
		"transfer_route":
			if str(_facts.get("to_club_id", "")) != "":
				prefix = "to_club_"
			elif str(_facts.get("other_club_id", "")) != "":
				prefix = "other_club_"
			elif str(_facts.get("from_club_id", "")) != "":
				prefix = "from_club_"
		"match_shotmap", "match_banner":
			if str(_facts.get("home_club_id", "")) != "":
				prefix = "home_club_"
			elif str(_facts.get("away_club_id", "")) != "":
				prefix = "away_club_"
		_:
			prefix = str(_texts.get("prefix", ""))
	if prefix == "":
		return {"prefix": "", "pal": WikiClubPalette.neutral()}
	var club := {"color": _facts.get(prefix + "color", "")}
	var dark := str(_facts.get(prefix + "color_dark", ""))
	var light := str(_facts.get(prefix + "color_light", ""))
	if dark != "":
		club["color_dark"] = dark
	if light != "":
		club["color_light"] = light
	return {"prefix": prefix, "pal": WikiClubPalette.from_club(club)}


func _layout_body(w: float, h: float, pad_x: float, _pad_y: float, pill_h: float,
		body_top: float, body_bottom: float, inner_w: float) -> void:
	match kind:
		"transfer_route":
			_layout_transfer(w, pad_x, body_top, body_bottom, inner_w, pill_h)
		"match_shotmap":
			_layout_shotmap(w, body_top)
		"match_banner":
			_layout_match(pad_x, body_top, inner_w)
		_:
			_layout_club(w, h, pad_x, body_top, body_bottom, inner_w, pill_h)


func _layout_transfer(w: float, pad_x: float, body_top: float, body_bottom: float,
		inner_w: float, pill_h: float) -> void:
	var bucket := size_bucket
	var route_role: StringName = &"subhead" if bucket == "hero_wide" else &"lead"
	var route_font := UiTypography.font(route_role)
	var row_h := ChromeRhythm.box_h(route_font, route_role)
	for label in [_left, _right, _center]:
		UiTypography.apply(label, route_role)
	_center.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	var row_y := body_top + 2.0
	var arrow := str(_texts.get("arrow", "→"))
	var arrow_w := ChromeRhythm.width(route_font, arrow, route_role)
	var group_w := maxf((inner_w - arrow_w - 16.0) * 0.5, 1.0)
	var flag_h := clampf(row_h * 0.85, 8.0, 20.0)
	_place_group(_left, Rect2(pad_x, row_y, group_w, row_h), 0,
		EntityLabel.flag(str(_texts.get("flag_l", ""))), str(_texts.get("left", "")),
		route_font, route_role, HORIZONTAL_ALIGNMENT_LEFT, flag_h)
	_place_group(_right, Rect2(w - pad_x - group_w, row_y, group_w, row_h), 1,
		EntityLabel.flag(str(_texts.get("flag_r", ""))), str(_texts.get("right", "")),
		route_font, route_role, HORIZONTAL_ALIGNMENT_RIGHT, flag_h)
	var arrow_x := pad_x + group_w + 8.0
	_place(_center, Rect2(arrow_x, row_y, maxf(inner_w - group_w * 2.0 - 16.0, 1.0),
		row_h), arrow, HORIZONTAL_ALIGNMENT_CENTER)
	var status := str(_texts.get("status", ""))
	var status_w := 0.0
	if status != "":
		var st_font := UiTypography.font(&"label")
		var max_w := maxf(inner_w * (0.68 if bucket == "thumb" else 0.55), 1.0)
		status_w = minf(ChromeRhythm.width(st_font, status, &"label") + 14.0, max_w)
		var st_text := ChromeRhythm.fit(status, st_font, &"label", maxf(status_w - 14.0, 1.0))
		_place_pill(_status_bg, _status, st_text, w - pad_x - status_w,
			body_bottom - pill_h, status_w)
	var fee := str(_texts.get("fee", ""))
	if fee != "" and bucket != "thumb":
		var meta_role: StringName = &"meta" if bucket == "hero_wide" else &"caption"
		var meta_font := UiTypography.font(meta_role)
		UiTypography.apply(_info, meta_role)
		var meta_h := ChromeRhythm.box_h(meta_font, meta_role)
		var fee_room: float = inner_w - (status_w + 8.0 if status != "" else 0.0)
		if fee_room > 20.0:
			var fee_text := ChromeRhythm.fit(fee, meta_font, meta_role, fee_room)
			_place(_info, Rect2(pad_x, body_bottom - meta_h, fee_room, meta_h), fee_text,
				HORIZONTAL_ALIGNMENT_LEFT)


func _layout_match(pad_x: float, body_top: float, inner_w: float) -> void:
	var bucket := size_bucket
	var score_role: StringName = &"title" if bucket == "hero_wide" \
		else (&"section" if bucket == "hero_narrow" else &"subhead")
	var abbr_role: StringName = &"lead" if bucket != "thumb" else &"label"
	var info_role: StringName = &"meta" if bucket != "thumb" else &"caption"
	UiTypography.apply(_center, score_role)
	UiTypography.apply(_left, abbr_role)
	UiTypography.apply(_right, abbr_role)
	var score_font := UiTypography.font(score_role)
	var score_h := ChromeRhythm.box_h(score_font, score_role)
	var abbr_font := UiTypography.font(abbr_role)
	var info_font := UiTypography.font(info_role)
	var info_h := ChromeRhythm.box_h(info_font, info_role)
	var y := body_top + 4.0
	var score_text := ChromeRhythm.fit(str(_texts.get("center", "")), score_font, score_role,
		inner_w * 0.72)
	var score_w := minf(ChromeRhythm.width(score_font, score_text, score_role), inner_w * 0.72)
	_place(_center, Rect2(pad_x + (inner_w - score_w) * 0.5, y, score_w, score_h), score_text,
		HORIZONTAL_ALIGNMENT_CENTER)
	var side := maxf((inner_w - score_w) * 0.5 - 8.0, 0.0)
	var flag_h := clampf(score_h * 0.75, 8.0, 20.0)
	_place_group(_left, Rect2(pad_x, y, side, score_h), 0,
		EntityLabel.flag(str(_texts.get("flag_l", ""))), str(_texts.get("left", "")),
		abbr_font, abbr_role, HORIZONTAL_ALIGNMENT_LEFT, flag_h)
	_place_group(_right, Rect2(pad_x + inner_w - side, y, side, score_h), 1,
		EntityLabel.flag(str(_texts.get("flag_r", ""))), str(_texts.get("right", "")),
		abbr_font, abbr_role, HORIZONTAL_ALIGNMENT_RIGHT, flag_h)
	y += score_h + 4.0
	var info := str(_texts.get("info", ""))
	if info != "":
		UiTypography.apply(_info, info_role)
		var shown := ChromeRhythm.fit(info, info_font, info_role, inner_w)
		_place(_info, Rect2(pad_x, y, inner_w, info_h), shown, HORIZONTAL_ALIGNMENT_CENTER)
		y += info_h + 3.0
	if bucket != "thumb":
		_place_match_stats(pad_x, y, inner_w, str(_texts.get("stats", "")))


func _layout_shotmap(w: float, body_top: float) -> void:
	var bucket := size_bucket
	var score_role: StringName = &"title" if bucket == "hero_wide" \
		else (&"section" if bucket == "hero_narrow" else &"subhead")
	var abbr_role: StringName = &"lead" if bucket != "thumb" else &"label"
	var info_role: StringName = &"meta" if bucket != "thumb" else &"caption"
	UiTypography.apply(_center, score_role)
	UiTypography.apply(_left, abbr_role)
	UiTypography.apply(_right, abbr_role)
	var cx := w * 0.56
	var cw := w * 0.40
	var score_font := UiTypography.font(score_role)
	var score_h := ChromeRhythm.box_h(score_font, score_role)
	var abbr_font := UiTypography.font(abbr_role)
	var abbr_h := ChromeRhythm.box_h(abbr_font, abbr_role)
	var y := body_top + 4.0
	var score_text := ChromeRhythm.fit(str(_texts.get("center", "")), score_font, score_role, cw)
	var score_w := minf(ChromeRhythm.width(score_font, score_text, score_role), cw)
	_place(_center, Rect2(cx + (cw - score_w) * 0.5, y, score_w, score_h), score_text,
		HORIZONTAL_ALIGNMENT_CENTER)
	y += score_h + 4.0
	var half := cw * 0.5
	var flag_h := clampf(abbr_h * 0.85, 8.0, 20.0)
	_place_group(_left, Rect2(cx, y, half, abbr_h), 0,
		EntityLabel.flag(str(_texts.get("flag_l", ""))), str(_texts.get("left", "")),
		abbr_font, abbr_role, HORIZONTAL_ALIGNMENT_LEFT, flag_h)
	_place_group(_right, Rect2(cx + half, y, half, abbr_h), 1,
		EntityLabel.flag(str(_texts.get("flag_r", ""))), str(_texts.get("right", "")),
		abbr_font, abbr_role, HORIZONTAL_ALIGNMENT_RIGHT, flag_h)
	y += abbr_h + 4.0
	if bucket != "thumb":
		var info := str(_texts.get("info", ""))
		if info != "":
			var info_font := UiTypography.font(info_role)
			UiTypography.apply(_info, info_role)
			var info_h := ChromeRhythm.box_h(info_font, info_role)
			var shown := ChromeRhythm.fit(info, info_font, info_role, cw)
			_place(_info, Rect2(cx, y, cw, info_h), shown, HORIZONTAL_ALIGNMENT_CENTER)
			y += info_h + 3.0
	if bucket == "hero_wide":
		_place_match_stats(cx, y, cw, str(_texts.get("stats", "")))


func _place_match_stats(x: float, y: float, cw: float, stats: String) -> void:
	if stats == "":
		return
	var stats_font := UiTypography.font(&"caption")
	UiTypography.apply(_stats, &"caption")
	var stats_h := ChromeRhythm.box_h(stats_font, &"caption")
	var shown := ChromeRhythm.fit(stats, stats_font, &"caption", cw)
	_place(_stats, Rect2(x, y, cw, stats_h), shown, HORIZONTAL_ALIGNMENT_CENTER)


func _layout_club(w: float, h: float, pad_x: float, body_top: float, body_bottom: float,
		inner_w: float, pill_h: float) -> void:
	var bucket := size_bucket
	var abbr_role: StringName = &"subhead" if bucket == "hero_wide" \
		else (&"lead" if bucket == "hero_narrow" else &"label")
	var abbr_font := UiTypography.font(abbr_role)
	var abbr_h := ChromeRhythm.box_h(abbr_font, abbr_role)
	UiTypography.apply(_left, abbr_role)
	var row_y := body_top + clampf((body_bottom - body_top) * 0.10, 2.0, 14.0)
	var status := str(_texts.get("status", ""))
	var status_w := 0.0
	if status != "":
		var st_font := UiTypography.font(&"label")
		var max_w := maxf(inner_w * (0.6 if bucket == "thumb" else 0.5), 1.0)
		status_w = minf(ChromeRhythm.width(st_font, status, &"label") + 14.0, max_w)
		var st_text := ChromeRhythm.fit(status, st_font, &"label", maxf(status_w - 14.0, 1.0))
		var st_y := row_y + maxf((abbr_h - pill_h) * 0.5, 0.0)
		_place_pill(_status_bg, _status, st_text, w - pad_x - status_w, st_y, status_w)
	var left_room: float = inner_w - (status_w + 8.0 if status != "" else 0.0)
	var flag_h := clampf(abbr_h * 0.85, 8.0, 20.0)
	_place_group(_left, Rect2(pad_x, row_y, left_room, abbr_h), 0,
		EntityLabel.flag(str(_texts.get("flag_l", ""))), str(_texts.get("left", "")),
		abbr_font, abbr_role, HORIZONTAL_ALIGNMENT_LEFT, flag_h)
	var prefix := str(_pal.get("prefix", ""))
	var crest_side := maxf(clampf(h * 0.20, 18.0, 30.0), _crest.custom_minimum_size.x)
	var show_crest := prefix != "" and bucket != "thumb"
	if show_crest:
		_crest.visible = true
		_crest.position = Vector2(w - pad_x - crest_side, body_bottom - crest_side)
		_crest.size = Vector2(crest_side, crest_side)
		var club := {"color": str(_facts.get(prefix + "color", ""))}
		var club_name := str(_facts.get(prefix + "name", ""))
		if club_name != "":
			club["name"] = club_name
			club["short"] = club_name.substr(0, 3)
			club["abbr"] = club_name.substr(0, 3)
		var dark := str(_facts.get(prefix + "color_dark", ""))
		var light := str(_facts.get(prefix + "color_light", ""))
		if dark != "":
			club["color_dark"] = dark
		if light != "":
			club["color_light"] = light
		_crest.show_club(str(_facts.get(prefix + "id", "")), club)
	var info := str(_texts.get("info", ""))
	if info != "" and bucket != "thumb":
		var info_role: StringName = &"meta" if bucket == "hero_wide" else &"caption"
		var info_font := UiTypography.font(info_role)
		UiTypography.apply(_info, info_role)
		var info_h := ChromeRhythm.box_h(info_font, info_role)
		var info_room: float = inner_w - (crest_side + 8.0 if show_crest else 0.0)
		var shown := ChromeRhythm.fit(info, info_font, info_role, info_room)
		_place(_info, Rect2(pad_x, row_y + abbr_h + 5.0, info_room, info_h), shown,
			HORIZONTAL_ALIGNMENT_LEFT)


func club_zones() -> Array:
	var out: Array = []
	match kind:
		"transfer_route":
			_append_club_zone(out, _left, _seller_prefix())
			_append_club_zone(out, _right, _buyer_prefix())
		"match_shotmap", "match_banner":
			_append_club_zone(out, _left, "home_club_")
			_append_club_zone(out, _right, "away_club_")
		_:
			var prefix := str(_pal.get("prefix", ""))
			_append_club_zone(out, _left, prefix)
			_append_club_zone(out, _info, prefix)
	return out


func _seller_prefix() -> String:
	return "from_club_" if str(_facts.get("from_club_id", "")) != "" else ""


func _buyer_prefix() -> String:
	if str(_facts.get("to_club_id", "")) != "":
		return "to_club_"
	if str(_facts.get("other_club_id", "")) != "":
		return "other_club_"
	return ""


func _append_club_zone(out: Array, label: Label, prefix: String) -> void:
	if prefix == "" or label == null or not label.visible or label.text == "":
		return
	var club_id := str(_facts.get(prefix + "id", ""))
	if club_id == "":
		return
	var rect := _label_zone(label)
	if rect.size.x <= 0.0:
		return
	out.append({"rect": rect, "id": club_id, "kind": InterestNames.CLUB})


static func _label_zone(label: Label) -> Rect2:
	var text := label.text
	if text == "":
		return Rect2()
	var px := label.get_theme_font_size("font_size")
	var font: Font = label.get_theme_font("font")
	var width := 0.0
	if font != null:
		width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var room: float = maxf(label.size.x, 12.0)
	var zone_w: float = minf(maxf(width, 12.0), room)
	var x := label.position.x
	if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		x = label.position.x + label.size.x - zone_w
	return Rect2(x, label.position.y, zone_w, maxf(label.size.y, float(px) + 4.0))
