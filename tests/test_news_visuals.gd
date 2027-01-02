extends GdToolsTest


const WIDE := Vector2(512, 288)
const NARROW := Vector2(400, 250)
const THUMB := Vector2(320, 180)
const SIZES := {"hero_wide": WIDE, "hero_narrow": NARROW, "thumb": THUMB}
const KINDS := ["transfer_route", "match_shotmap", "match_banner", "dugout", "medical",
	"trophy", "milestone", "editorial"]
const COPY := {"category_label": "Transfers", "headline": "Arsenal close in on Palace captain",
	"deck": "Talks advanced after a second bid was tabled for the midfielder."}

var _cards: Array = []


func after_all() -> void:
	for card in _cards:
		if is_instance_valid(card):
			card.queue_free()
	_cards.clear()
	NewsVisualCache.clear_cache()
	NewsBackdropCatalog.clear_cache()


func _transfer() -> Dictionary:
	var article := {"id": 101, "date": "2026-09-30", "category": "transfers",
		"kind": "bid_raised", "visual_kind": "transfer", "seed": 42}
	var facts := {"from_club_id": "ENG-CRY1", "from_club_name": "Crystal Palace",
		"from_club_abbr": "CRY", "from_club_country": "ENG",
		"from_club_color": "#1B458F", "to_club_id": "ENG-ARS1", "to_club_name": "Arsenal",
		"to_club_abbr": "ARS", "to_club_country": "ENG", "to_club_color": "#EF0107",
		"bid": 40000000, "ask": 55000000, "kind": "bid_raised", "state": "open",
		"stages": ["interest_open", "bid_raised"]}
	return {"article": article, "facts": facts, "copy": COPY.duplicate()}


func _match_full() -> Dictionary:
	var article := {"id": 102, "date": "2026-11-14", "category": "competitions",
		"kind": "match_result", "visual_kind": "match", "seed": 7}
	var facts := {"kind": "match_result", "home_club_id": "ENG-BHA1",
		"home_club_name": "Brighton", "home_club_abbr": "BHA",
		"home_club_country": "ENG", "home_club_color": "#0057B8",
		"away_club_id": "ENG-ARS1", "away_club_name": "Arsenal", "away_club_abbr": "ARS",
		"away_club_country": "ENG", "away_club_color": "#EF0107", "home_goals": 2,
		"away_goals": 1, "competition_name": "Premier League", "matchday": 12,
		"summary_only": false, "has_shot_map": true, "shots_home": 14, "shots_away": 9,
		"xg_home": 1.85, "xg_away": 1.12, "possession_home": 58, "possession_away": 42,
		"shots": [{"x": 0.86, "y": 0.42, "xg": 0.32, "goal": true, "on_target": true,
			"club_id": "ENG-BHA1"}, {"x": 0.78, "y": 0.55, "xg": 0.18, "on_target": true,
			"team": "away"}, {"x": 0.65, "y": 0.30, "xg": 0.05, "on_target": false,
			"club_id": "ENG-BHA1"}]}
	return {"article": article, "facts": facts, "copy": COPY.duplicate()}


func _match_summary() -> Dictionary:
	var sample := _match_full()
	var facts: Dictionary = sample["facts"]
	facts["summary_only"] = true
	facts["has_shot_map"] = false
	facts["shots"] = []
	for key in ["shots_home", "shots_away", "xg_home", "xg_away", "possession_home",
			"possession_away"]:
		facts.erase(key)
	return sample


func _club(visual_kind: String, category: String, kind: String, extra: Dictionary) -> Dictionary:
	var article := {"id": 103, "date": "2026-10-03", "category": category, "kind": kind,
		"visual_kind": visual_kind, "seed": 9}
	var facts := {"kind": kind, "club_id": "ENG-ARS1", "club_name": "Arsenal",
		"club_abbr": "ARS", "club_country": "ENG", "club_color": "#EF0107",
		"competition_name": "Premier League"}
	facts.merge(extra, true)
	return {"article": article, "facts": facts, "copy": COPY.duplicate()}


func _sample(kind: String) -> Dictionary:
	match kind:
		"transfer_route":
			return _transfer()
		"match_shotmap":
			return _match_full()
		"match_banner":
			return _match_summary()
		"dugout":
			return _club("manager", "managers", "appoint", {})
		"medical":
			return _club("medical", "players", "injury", {"days": 28})
		"trophy":
			return _club("trophy", "managers", "trophy", {})
		"milestone":
			return _club("milestone", "players", "milestone",
				{"milestone_label": "HAT-TRICK"})
	return _club("editorial", "competitions", "editorial",
		{"club_id": "", "competition_short": "PL"})


func _pitch_rect(size: Vector2) -> Rect2i:
	return Rect2i(int(size.x * 0.04), int(size.y * 0.14), int(size.x * 0.50),
		int(size.y * 0.72))


func _near(a: Color, b: Color, eps: float = 0.03) -> bool:
	return absf(a.r - b.r) <= eps and absf(a.g - b.g) <= eps \
		and absf(a.b - b.b) <= eps


func _direct_controls(root: Node) -> Array:
	var out: Array = []
	for child in root.get_children():
		if child is Control:
			out.append(child)
	return out


func _overlaps(a: Control, b: Control) -> bool:
	var hit := Rect2(a.position, a.size).intersection(Rect2(b.position, b.size))
	return hit.size.x > 0.5 and hit.size.y > 0.5


func _assert_inside(root: Control, child: Control, ctx: String) -> void:
	var rect := Rect2(child.position, child.size)
	assert_true(rect.position.x >= -0.5 and rect.position.y >= -0.5
		and rect.end.x <= root.size.x + 0.5 and rect.end.y <= root.size.y + 0.5,
		"%s: %s out of bounds %s vs %s" % [ctx, child.name, rect, root.size])


func _assert_visual_layout(visual: NewsHeroVisual, ctx: String) -> void:
	var items: Array = []
	for child in _direct_controls(visual):
		var control := child as Control
		if not control.visible:
			continue
		_assert_inside(visual, control, ctx)
		if control is Label or control is VectorLogo or control.has_meta(&"entity_flag"):
			items.append(control)
	for i in range(items.size()):
		for j in range(i + 1, items.size()):
			assert_false(_overlaps(items[i], items[j]),
				"%s: %s overlaps %s" % [ctx, items[i].name, items[j].name])
	var rule := visual.find_child("BottomRule", true, false) as Control
	assert_not_null(rule, "%s: missing bottom accent rule" % ctx)
	assert_gte(rule.position.x, 9.0, "%s: accent rule bleeds the rounded corner" % ctx)
	assert_lte(rule.position.x + rule.size.x, visual.size.x - 9.0 + 0.5,
		"%s: accent rule bleeds the rounded corner" % ctx)
	assert_almost_eq(rule.position.y + rule.size.y, visual.size.y, 0.01,
		"%s: accent rule is not on the bottom edge" % ctx)
	var date := visual.find_child("DateLabel", true, false) as Label
	var cat := visual.find_child("CategoryPill", true, false) as Control
	if date != null and date.visible:
		assert_true(date.get_theme_color("font_color").is_equal_approx(UiTheme.color(&"text")),
			"%s: date ink is too faint" % ctx)
	if date != null and cat != null and date.visible and cat.visible:
		assert_gte(date.position.x, cat.position.x + cat.size.x - 0.5,
			"%s: date overlaps the category pill" % ctx)
	var info := visual.find_child("InfoLabel", true, false) as Label
	if info != null and info.visible:
		assert_true(info.get_theme_color("font_color").is_equal_approx(UiTheme.color(&"text")),
			"%s: info ink is too faint" % ctx)


func _assert_card_layout(card: NewsHeroCard, ctx: String) -> void:
	var body := card.get_node("Body") as Control
	assert_not_null(body, "%s: missing body" % ctx)
	var visual := body.get_node("Visual") as NewsHeroVisual
	var headline := body.get_node("Headline") as Label
	var deck := body.get_node("Deck") as Label
	for child in [visual, headline, deck]:
		var control := child as Control
		if not control.visible:
			continue
		var rect := Rect2(control.position, control.size)
		assert_true(rect.position.x >= -0.5 and rect.position.y >= -0.5
			and rect.end.x <= card.size.x + 0.5 and rect.end.y <= card.size.y + 0.5,
			"%s: %s out of card bounds %s vs %s" % [ctx, control.name, rect, card.size])
	if headline.visible:
		assert_false(_overlaps(headline, visual), "%s: headline overlaps visual" % ctx)
		assert_false(_overlaps(headline, deck), "%s: headline overlaps deck" % ctx)
	if deck.visible:
		assert_false(_overlaps(deck, visual), "%s: deck overlaps visual" % ctx)


func _make_visual(sample: Dictionary, bucket: String) -> NewsHeroVisual:
	var article: Dictionary = sample["article"]
	var facts: Dictionary = sample["facts"]
	var copy: Dictionary = sample["copy"]
	var visual := NewsHeroVisual.new(article, facts, copy, bucket)
	add_child(visual)
	visual.size = SIZES[bucket]
	visual.layout_now()
	return visual


func _make_card(sample: Dictionary, variant: String, width: float) -> NewsHeroCard:
	var card := NewsHeroCard.new()
	_cards.append(card)
	var copy: Dictionary = (sample["copy"] as Dictionary).duplicate()
	copy["category"] = str((sample["article"] as Dictionary).get("category", ""))
	copy["date"] = str((sample["article"] as Dictionary).get("date", ""))
	copy["article_id"] = int((sample["article"] as Dictionary).get("id", 0))
	card.show_article(sample["article"], sample["facts"], copy, variant, "GBP", false, false)
	var height := NewsHeroCard.measure(width, variant, copy, false)
	card.size = Vector2(width, height)
	card.layout_now()
	return card


func _mouse(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	return ev


func test_procedural_all_kinds_all_buckets_are_deterministic_textures() -> void:
	for kind in KINDS:
		var sample := _sample(kind)
		var facts: Dictionary = sample["facts"]
		for bucket in SIZES.keys():
			var size: Vector2i = NewsProceduralTex.size_for(bucket)
			assert_eq(size, Vector2i((SIZES[bucket] as Vector2).x, (SIZES[bucket] as Vector2).y))
			var first := NewsProceduralTex.build_image(kind, facts, size, 17, sample["article"])
			var second := NewsProceduralTex.build_image(kind, facts, size, 17, sample["article"])
			assert_eq(first.get_size(), size, "%s/%s size mismatch" % [kind, bucket])
			assert_eq(first.get_data(), second.get_data(), "%s/%s is not deterministic" % [kind, bucket])
			var tex := NewsProceduralTex.bake(sample["article"], facts, bucket, kind)
			assert_not_null(tex, "%s/%s did not bake a texture" % [kind, bucket])
			assert_eq(tex.get_size(), Vector2(size), "%s/%s texture size" % [kind, bucket])


func test_shotmap_validity_gate_degrades_to_banner() -> void:
	var good := _match_full()["facts"] as Dictionary
	assert_true(NewsProceduralTex.shotmap_ok(good), "valid shot map should be accepted")
	assert_eq(NewsProceduralTex.normalize_kind("match", good), "match_shotmap")
	var summary := good.duplicate(true)
	summary["summary_only"] = true
	assert_false(NewsProceduralTex.shotmap_ok(summary), "summary matches must degrade")
	assert_eq(NewsProceduralTex.normalize_kind("match", summary), "match_banner")
	var flag_off := good.duplicate(true)
	flag_off["has_shot_map"] = false
	assert_eq(NewsProceduralTex.normalize_kind("match", flag_off), "match_banner")
	var empty := good.duplicate(true)
	empty["shots"] = []
	assert_eq(NewsProceduralTex.normalize_kind("match_shotmap", empty), "match_banner")
	var junk := good.duplicate(true)
	junk["shots"] = [{"x": "bad", "y": 0.4}, "nope", {"x": 0.5}, {"y": 0.5}, {"x": NAN, "y": 0.2}]
	assert_eq(NewsProceduralTex.valid_shots(junk).size(), 0, "malformed shots must be dropped")
	assert_eq(NewsProceduralTex.normalize_kind("match", junk), "match_banner")
	var string_flag := good.duplicate(true)
	string_flag["has_shot_map"] = "true"
	string_flag["summary_only"] = "false"
	assert_eq(NewsProceduralTex.normalize_kind("match", string_flag), "match_shotmap")
	assert_eq(NewsProceduralTex.normalize_kind("transfer", {}), "transfer_route")
	assert_eq(NewsProceduralTex.normalize_kind("manager", {}), "dugout")
	assert_eq(NewsProceduralTex.normalize_kind("match_banner", good), "match_banner")
	assert_eq(NewsProceduralTex.normalize_kind("something-new", {}), "editorial")


func test_procedural_sparse_facts_are_null_safe() -> void:
	for kind in KINDS:
		var image := NewsProceduralTex.build_image(kind, {}, NewsProceduralTex.size_for("thumb"),
			1, {})
		assert_eq(image.get_size(), Vector2i(320, 180), "%s empty facts size" % kind)
		assert_eq(image.get_data().size(), 320 * 180 * 4, "%s empty facts bytes" % kind)
		var tex := NewsProceduralTex.bake({}, {}, "thumb", kind)
		assert_not_null(tex, "%s empty facts texture" % kind)


func test_shotmap_plots_goal_target_and_off_target() -> void:
	var sample := _match_full()
	var facts: Dictionary = sample["facts"]
	var size := Vector2i(THUMB)
	var image := NewsProceduralTex.build_image("match_shotmap", facts, size, 0, {})
	var pitch := _pitch_rect(THUMB)
	var left_active: Color = WikiClubPalette.from_club(
		{"color": str(facts["away_club_color"])}).active
	var right_active: Color = WikiClubPalette.from_club(
		{"color": str(facts["home_club_color"])}).active
	var bright := UiTheme.color(&"text")
	assert_true(_near(image.get_pixel(47, 96), left_active),
		"away on-target shot should use the away club colour")
	assert_true(_near(image.get_pixel(119, 64), right_active),
		"home off-target ring should use the home club colour")
	assert_false(_near(image.get_pixel(116, 64), right_active),
		"off-target centre should stay hollow")
	assert_true(_near(image.get_pixel(150, 79), bright),
		"goal should plot a bright core")


func test_backdrop_catalog_deterministic_and_kind_mapped() -> void:
	NewsBackdropCatalog.clear_cache()
	for kind in KINDS:
		var sample := _sample(kind)
		var facts: Dictionary = sample["facts"]
		var path := NewsBackdropCatalog.path_for(kind, 11, facts)
		assert_eq(path, NewsBackdropCatalog.path_for(kind, 11, facts),
			"%s backdrop is not deterministic" % kind)
		assert_true(path.begins_with("res://assets/menu/"),
			"%s backdrop should use news stills" % kind)
		assert_true(ResourceLoader.exists(path), "%s missing %s" % [kind, path])
		assert_not_null(NewsBackdropCatalog.texture_for(kind, 11, facts),
			"%s backdrop texture did not load" % kind)
	var done := NewsBackdropCatalog.candidates("transfer_route", {"kind": "signed"})
	assert_true(done.has(NewsBackdropCatalog.CELEBRATE), "completed deals use celebrate")
	assert_true(done.has(NewsBackdropCatalog.STADIUM), "completed deals use stadium")
	var rumour := NewsBackdropCatalog.candidates("transfer_route", {"kind": "rumour"})
	assert_true(rumour.has(NewsBackdropCatalog.DUEL), "rumours use duel")
	assert_false(rumour.has(NewsBackdropCatalog.CELEBRATE), "rumours skip celebrate")
	var unknown := NewsBackdropCatalog.candidates("unknown-kind", {})
	assert_eq(unknown.size(), 3, "unknown visual kinds fall back to editorial set")


func test_visual_cache_lru_bounded_and_zero_id_bypass() -> void:
	NewsVisualCache.clear_cache()
	var facts := {"club_id": "ENG-ARS1", "club_color": "#EF0107"}
	var article := {"id": 7, "seed": 3, "visual_kind": "milestone"}
	var tex := NewsVisualCache.get_or_bake(article, facts, "thumb")
	assert_not_null(tex)
	assert_eq(NewsVisualCache.cache_size(), 1)
	assert_true(NewsVisualCache.has_key(7, 3, "milestone", "thumb"))
	var again := NewsVisualCache.get_or_bake(article, facts, "thumb")
	assert_eq(tex.get_instance_id(), again.get_instance_id(), "cache should reuse the texture")
	assert_eq(NewsVisualCache.cache_size(), 1)
	var wide := NewsVisualCache.get_or_bake(article, facts, "hero_wide")
	assert_ne(tex.get_instance_id(), wide.get_instance_id(), "buckets are cached separately")
	assert_eq(NewsVisualCache.cache_size(), 2)
	var zero := article.duplicate()
	zero["id"] = 0
	var transient := NewsVisualCache.get_or_bake(zero, facts, "thumb")
	assert_not_null(transient)
	assert_eq(NewsVisualCache.cache_size(), 2, "article_id <= 0 must bypass the cache")
	var summary := _match_summary()
	var match_article: Dictionary = summary["article"]
	NewsVisualCache.get_or_bake(match_article, summary["facts"], "thumb")
	assert_true(NewsVisualCache.has_key(int(match_article["id"]), int(match_article["seed"]),
		"match_banner", "thumb"), "degraded match must cache under match_banner")
	NewsVisualCache.clear_cache()
	for id in range(1, 61):
		var row := {"id": id, "seed": 3, "visual_kind": "milestone"}
		NewsVisualCache.get_or_bake(row, facts, "thumb")
	assert_eq(NewsVisualCache.cache_size(), NewsVisualCache.MAX_ENTRIES,
		"cache must stay bounded")
	assert_false(NewsVisualCache.has_key(1, 3, "milestone", "thumb"), "oldest entry not evicted")
	assert_true(NewsVisualCache.has_key(60, 3, "milestone", "thumb"), "newest entry missing")
	NewsVisualCache.clear_cache()
	assert_eq(NewsVisualCache.cache_size(), 0)


func test_hero_visual_layouts_all_kinds_and_buckets() -> void:
	for kind in KINDS:
		var sample := _sample(kind)
		for bucket in SIZES.keys():
			var visual := _make_visual(sample, bucket)
			var ctx := "%s/%s" % [kind, bucket]
			assert_eq(visual.kind, kind, "%s effective kind" % ctx)
			assert_not_null((visual.find_child("Art", true, false) as TextureRect).texture,
				"%s lost its procedural art" % ctx)
			assert_not_null((visual.find_child("Scrim", true, false) as TextureRect).texture,
				"%s lost its contrast scrim" % ctx)
			var backdrop := visual.find_child("Backdrop", true, false) as TextureRect
			assert_true(backdrop.visible, "%s backdrop should be present" % ctx)
			assert_not_null(backdrop.texture, "%s backdrop texture missing" % ctx)
			var wash := visual.find_child("Wash", true, false) as ColorRect
			var art := visual.find_child("Art", true, false) as TextureRect
			var scrim := visual.find_child("Scrim", true, false) as TextureRect
			assert_false(wash.visible, "%s photo backdrop should replace the wash" % ctx)
			assert_true(art.get_index() < scrim.get_index(),
				"%s procedural art must sit below the contrast scrim" % ctx)
			assert_lt(art.modulate.a, 1.0, "%s art must stay translucent over the photo" % ctx)
			_assert_visual_layout(visual, ctx)
			visual.queue_free()


func test_missing_backdrop_falls_back_to_wash_and_full_art() -> void:
	var sample := _sample("editorial")
	var visual := _make_visual(sample, "hero_wide")
	visual._apply_layering(null)
	var wash := visual.find_child("Wash", true, false) as ColorRect
	var art := visual.find_child("Art", true, false) as TextureRect
	var backdrop := visual.find_child("Backdrop", true, false) as TextureRect
	assert_true(wash.visible, "missing photo must fall back to the colour wash")
	assert_false(backdrop.visible, "missing photo must hide the backdrop")
	assert_almost_eq(art.modulate.a, 1.0, 0.001, "fallback keeps full-strength art")
	visual.queue_free()


func test_transfer_arrow_clears_procedural_chevron_track() -> void:
	var sample := _transfer()
	for bucket in SIZES.keys():
		var visual := _make_visual(sample, bucket)
		var ctx := "transfer chevron/%s" % bucket
		var arrow := visual.find_child("CenterLabel", true, false) as Label
		var h := (SIZES[bucket] as Vector2).y
		var chev_top := h * NewsProceduralTex.TRANSFER_CHEVRON.x \
			- h * NewsProceduralTex.TRANSFER_CHEVRON.y
		assert_lte(arrow.position.y + arrow.size.y, chev_top,
			"%s: arrow label overlaps the procedural chevron track" % ctx)
		visual.queue_free()


func test_transfer_overlay_fee_ask_status_pips_and_free_agent() -> void:
	var sample := _transfer()
	var facts: Dictionary = sample["facts"]
	for bucket in ["hero_wide", "hero_narrow"]:
		var visual := _make_visual(sample, bucket)
		var ctx := "transfer/%s" % bucket
		var fee := visual.find_child("InfoLabel", true, false) as Label
		var expected := MarketCurrency.format(40000000, "GBP") + " / " \
			+ MarketCurrency.format(55000000, "GBP")
		assert_eq(fee.text, expected, "%s fee/ask line" % ctx)
		var status := visual.find_child("StatusLabel", true, false) as Label
		assert_eq(status.text, "BID RAISED", "%s status pill" % ctx)
		assert_eq((visual.find_child("LeftLabel", true, false) as Label).text, "CRY")
		assert_eq((visual.find_child("RightLabel", true, false) as Label).text, "ARS")
		assert_true(visual.find_child("Flag0", true, false) != null, "%s seller flag" % ctx)
		assert_true(visual.find_child("Flag1", true, false) != null, "%s buyer flag" % ctx)
		_assert_visual_layout(visual, ctx)
		visual.queue_free()
	var thumb := _make_visual(sample, "thumb")
	assert_false((thumb.find_child("InfoLabel", true, false) as Label).visible,
		"thumb should hide verbose fee text")
	thumb.queue_free()
	var free := _transfer()
	(free["article"] as Dictionary)["kind"] = "signed"
	var free_facts: Dictionary = free["facts"]
	free_facts["from_club_id"] = ""
	for key in ["from_club_name", "from_club_abbr", "from_club_country", "from_club_color"]:
		free_facts.erase(key)
	free_facts["fee"] = 0
	free_facts["bid"] = 0
	free_facts["ask"] = 0
	free_facts["kind"] = "signed"
	free_facts["state"] = "signed"
	var free_visual := _make_visual(free, "hero_narrow")
	assert_eq((free_visual.find_child("LeftLabel", true, false) as Label).text, "FREE")
	assert_false((free_visual.find_child("InfoLabel", true, false) as Label).visible,
		"unpriced free transfer should hide the fee row")
	assert_eq((free_visual.find_child("StatusLabel", true, false) as Label).text, "SIGNED")
	_assert_visual_layout(free_visual, "free agent")
	free_visual.queue_free()


func test_match_overlay_score_tags_info_and_stats() -> void:
	var sample := _match_full()
	for bucket in ["hero_wide", "hero_narrow", "thumb"]:
		var visual := _make_visual(sample, bucket)
		var ctx := "match/%s" % bucket
		assert_eq(visual.kind, "match_shotmap", "%s full telemetry uses shotmap" % ctx)
		var score := visual.find_child("CenterLabel", true, false) as Label
		assert_eq(score.text, "2 – 1", "%s scoreline" % ctx)
		var info := visual.find_child("InfoLabel", true, false) as Label
		if bucket == "thumb":
			assert_false(info.visible, "thumb shotmap hides info")
		else:
			assert_eq(info.text, "PREMIER LEAGUE · MD 12", "%s info line" % ctx)
		var stats := visual.find_child("StatsLabel", true, false) as Label
		if bucket == "hero_wide":
			assert_true(stats.visible, "wide shotmap shows telemetry")
			assert_true(stats.text.contains("SHOTS 14 – 9"), "stats should include shots")
			assert_true(stats.text.contains("xG 1.85 – 1.12"), "stats should include xG")
		else:
			assert_false(stats.visible, "%s hides stats" % ctx)
		_assert_visual_layout(visual, ctx)
		visual.queue_free()
	var summary := _match_summary()
	var banner := _make_visual(summary, "hero_wide")
	assert_eq(banner.kind, "match_banner", "summary_only matches degrade to banner")
	var banner_stats := banner.find_child("StatsLabel", true, false) as Label
	assert_false(banner_stats.visible, "summary matches must omit telemetry")
	_assert_visual_layout(banner, "match summary")
	banner.queue_free()
	var pens := _match_summary()
	(pens["facts"] as Dictionary)["extra_time"] = 1
	(pens["facts"] as Dictionary)["pens_home"] = 4
	(pens["facts"] as Dictionary)["pens_away"] = 3
	var tag_visual := _make_visual(pens, "hero_narrow")
	assert_true((tag_visual.find_child("CenterLabel", true, false) as Label).text
		.contains("PENS 4–3"), "penalty tag missing")
	_assert_visual_layout(tag_visual, "penalties")
	tag_visual.queue_free()


func test_club_overlay_status_from_facts_and_crest_visibility() -> void:
	var medical := _sample("medical")
	for bucket in ["hero_wide", "hero_narrow", "thumb"]:
		var visual := _make_visual(medical, bucket)
		var ctx := "medical/%s" % bucket
		assert_eq((visual.find_child("LeftLabel", true, false) as Label).text, "ARS")
		assert_eq((visual.find_child("StatusLabel", true, false) as Label).text, "OUT 4 WKS")
		assert_eq((visual.find_child("InfoLabel", true, false) as Label).visible,
			bucket != "thumb", "%s info visibility" % ctx)
		if bucket != "thumb":
			assert_eq((visual.find_child("InfoLabel", true, false) as Label).text, "ARSENAL")
		var crest := visual.find_child("Crest", true, false) as Control
		assert_eq(crest.visible, bucket != "thumb", "%s crest visibility" % ctx)
		_assert_visual_layout(visual, ctx)
		visual.queue_free()
	var milestone := _make_visual(_sample("milestone"), "hero_wide")
	assert_eq((milestone.find_child("StatusLabel", true, false) as Label).text, "HAT-TRICK")
	milestone.queue_free()
	var editorial := _make_visual(_sample("editorial"), "hero_wide")
	assert_false((editorial.find_child("Crest", true, false) as Control).visible,
		"editorial without a club must not render a crest")
	assert_eq((editorial.find_child("LeftLabel", true, false) as Label).text, "PL")
	_assert_visual_layout(editorial, "editorial")
	editorial.queue_free()


func test_hero_visual_unread_new_pill_and_reuse_clears_state() -> void:
	var sample := _match_full()
	var visual := NewsHeroVisual.new(sample["article"], sample["facts"], sample["copy"],
		"hero_wide", "", true)
	visual.size = WIDE
	visual.layout_now()
	add_child(visual)
	assert_true((visual.find_child("NewPill", true, false) as Control).visible,
		"unread followed story should show the NEW pill")
	assert_eq((visual.find_child("NewLabel", true, false) as Label).text, "NEW")
	_assert_visual_layout(visual, "new pill")
	var editorial := _sample("editorial")
	visual.show_article(editorial["article"], editorial["facts"], editorial["copy"], "hero_narrow",
		"", false)
	visual.size = NARROW
	visual.layout_now()
	assert_false((visual.find_child("NewPill", true, false) as Control).visible,
		"reused plate must clear the NEW pill")
	var flag0 := visual.find_child("Flag0", true, false) as Control
	assert_true(flag0 == null or not flag0.visible, "reused plate must clear old flags")
	_assert_visual_layout(visual, "reuse")
	visual.queue_free()
	var empty := NewsHeroVisual.new({}, {}, {}, "thumb")
	empty.size = THUMB
	empty.layout_now()
	add_child(empty)
	assert_eq((empty.find_child("CategoryLabel", true, false) as Label).text, "NEWS")
	assert_eq(empty.kind, "editorial")
	_assert_visual_layout(empty, "empty visual")
	empty.queue_free()


func test_hero_card_variants_measure_buckets_and_layout() -> void:
	var sample := _transfer()
	var copy: Dictionary = sample["copy"].duplicate()
	copy["category"] = "transfers"
	copy["date"] = "2026-09-30"
	copy["article_id"] = 101
	for width in [1600.0, 960.0, 411.0, 320.0]:
		var lead_h := NewsHeroCard.measure(width, NewsHeroCard.VARIANT_LEAD, copy, false)
		var lead := _make_card(sample, "hero", width)
		assert_almost_eq(lead.size.y, lead_h, 0.01, "lead height mismatch at %s" % width)
		assert_almost_eq(lead.custom_minimum_size.y, lead_h, 0.01,
			"lead minimum height mismatch at %s" % width)
		assert_eq((lead.get_node("Body/Visual") as NewsHeroVisual).size_bucket,
			"hero_wide" if width >= 600.0 else "hero_narrow", "lead bucket at %s" % width)
		assert_false((lead.get_node("Body/Headline") as Label).text == "", "lead headline")
		assert_true((lead.get_node("Body/Headline") as Label).visible, "lead headline hidden")
		_assert_card_layout(lead, "lead/%s" % width)
		var grid_h := NewsHeroCard.measure(width, NewsHeroCard.VARIANT_GRID, copy, false)
		var grid := _make_card(sample, "card", width)
		assert_almost_eq(grid.size.y, grid_h, 0.01, "grid height mismatch at %s" % width)
		assert_eq((grid.get_node("Body/Visual") as NewsHeroVisual).size_bucket, "thumb")
		_assert_card_layout(grid, "grid/%s" % width)
		var banner_h := NewsHeroCard.measure(width, NewsHeroCard.VARIANT_BANNER, copy, false)
		var banner := _make_card(sample, "reader", width)
		assert_almost_eq(banner.size.y, banner_h, 0.01, "banner height mismatch at %s" % width)
		assert_lte(banner_h, 260.0 if width >= 600.0 else 180.0,
			"banner height cap at %s" % width)
		assert_false((banner.get_node("Body/Headline") as Label).visible,
			"reader banner should hide the headline")
		_assert_card_layout(banner, "banner/%s" % width)
	assert_gt(NewsHeroCard.measure(1600.0, NewsHeroCard.VARIANT_LEAD, copy, false),
		NewsHeroCard.measure(411.0, NewsHeroCard.VARIANT_LEAD, copy, false),
		"wide lead should be taller than phone lead")
	assert_almost_eq(NewsHeroCard.visual_height(1600.0, NewsHeroCard.VARIANT_LEAD),
		NewsHeroCard.LEAD_CAP_WIDE, 0.01)
	assert_almost_eq(NewsHeroCard.visual_height(1280.0, NewsHeroCard.VARIANT_LEAD),
		NewsHeroCard.LEAD_CAP_WIDE, 0.01)
	assert_almost_eq(NewsHeroCard.visual_height(411.0, NewsHeroCard.VARIANT_LEAD),
		411.0 * 10.0 / 16.0, 0.01)
	var long_copy := {"headline": "Arsenal close in on Palace captain after second bid ".repeat(8),
		"deck": "Talks advanced after a second bid was tabled for the midfielder. ".repeat(6)}
	var long_h := NewsHeroCard.measure(360.0, NewsHeroCard.VARIANT_GRID, long_copy, false)
	var long_card := _make_card({"article": {"id": 5, "category": "transfers"},
		"facts": {}, "copy": long_copy}, "card", 360.0)
	assert_almost_eq(long_card.size.y, long_h, 0.01, "wrapped long copy height")
	assert_true((long_card.get_node("Body/Headline") as Label).text.ends_with("…"),
		"long headline should trim with an ellipsis")
	_assert_card_layout(long_card, "long grid")


func test_transfer_currency_label_refresh() -> void:
	var codes := MarketCurrency.currencies()
	assert_gte(codes.size(), 2, "at least two currencies configured")
	var first := str(codes[0])
	var second := str(codes[1])
	for code in codes:
		if MarketCurrency.format(40000000, str(code)) != MarketCurrency.format(40000000, first):
			second = str(code)
			break
	var sample := _transfer()
	var visual := NewsHeroVisual.new()
	add_child(visual)
	visual.size = Vector2(400, 250)
	visual.show_article(sample["article"], sample["facts"], sample["copy"], "hero_narrow", first)
	var label := visual.find_child("InfoLabel", true, false) as Label
	var expected_a := MarketCurrency.format(40000000, first) + " / " \
		+ MarketCurrency.format(55000000, first)
	assert_eq(label.text, expected_a, "first currency formatting")
	visual.show_article(sample["article"], sample["facts"], sample["copy"], "hero_narrow", second)
	var expected_b := MarketCurrency.format(40000000, second) + " / " \
		+ MarketCurrency.format(55000000, second)
	assert_eq(label.text, expected_b, "currency refresh updates the fee label")
	for child in visual.get_children():
		if child is Control and child.visible:
			var rect := Rect2(child.position, child.size)
			assert_true(rect.end.x <= visual.size.x + 0.5 and rect.end.y <= visual.size.y + 0.5,
				"layout stays in bounds after currency refresh")
	visual.queue_free()


func test_hero_card_press_emits_once_only_from_pressed_state() -> void:
	var sample := _sample("medical")
	var card := _make_card(sample, "card", 360.0)
	add_child(card)
	var got: Array = []
	card.card_pressed.connect(func(id: int) -> void: got.append(id))
	card._on_gui_input(_mouse(Vector2(20, 20), false))
	assert_eq(got.size(), 0, "release without press must not emit")
	card._on_gui_input(_mouse(Vector2(20, 20), true))
	assert_eq(got.size(), 0, "press itself must not emit")
	card._on_gui_input(_mouse(Vector2(20, 20), false))
	assert_eq(got, [103], "release inside the pressed card should emit once")
	card._on_gui_input(_mouse(Vector2(20, 20), true))
	card._on_gui_input(_mouse(Vector2(9999, 9999), false))
	assert_eq(got.size(), 1, "release outside must not emit")
	var touch_down := InputEventScreenTouch.new()
	touch_down.index = 0
	touch_down.pressed = true
	touch_down.position = Vector2(15, 15)
	card._on_gui_input(touch_down)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = Vector2(15, 15)
	card._on_gui_input(drag)
	var touch_up := InputEventScreenTouch.new()
	touch_up.index = 0
	touch_up.pressed = false
	touch_up.position = Vector2(15, 15)
	card._on_gui_input(touch_up)
	assert_eq(got.size(), 2, "touch tap should emit once")
	var key := InputEventAction.new()
	key.action = &"ui_accept"
	key.pressed = true
	card._on_gui_input(key)
	assert_eq(got.size(), 3, "accept action should emit once")
	card.queue_free()


func test_hero_card_empty_copy_fallbacks() -> void:
	var card := NewsHeroCard.new()
	_cards.append(card)
	var height := NewsHeroCard.measure(340.0, NewsHeroCard.VARIANT_GRID, {}, false)
	assert_gt(height, 0.0, "empty copy should still measure")
	card.show_article({}, {}, {}, "card", "", false, false)
	card.size = Vector2(340.0, height)
	card.layout_now()
	var headline := card.get_node("Body/Headline") as Label
	var deck := card.get_node("Body/Deck") as Label
	assert_eq(headline.text, NewsHeroCard.FALLBACK_HEADLINE)
	assert_eq(deck.text, NewsHeroCard.FALLBACK_DECK)
	_assert_card_layout(card, "empty card")
	assert_eq(NewsHeroVisual.bucket_for_width(700.0), "hero_wide")
	assert_eq(NewsHeroVisual.bucket_for_width(420.0), "hero_narrow")
	assert_eq(NewsHeroVisual.bucket_for_width(200.0), "thumb")


func test_hero_card_name_zones_map_club_labels_and_the_player_copy() -> void:
	var sample := _transfer()
	var facts: Dictionary = sample["facts"]
	facts["player_id"] = "P-9"
	facts["player_name"] = "Palace Captain"
	var copy: Dictionary = sample["copy"]
	copy["headline"] = "Arsenal close in on Palace Captain"
	var card := _make_card(sample, "hero", 900.0)
	var zones: Array = card.name_zones()
	var clubs := {}
	var players: Array = []
	for raw in zones:
		var zone: Dictionary = raw as Dictionary
		var rect: Rect2 = zone["rect"] as Rect2
		assert_gt(rect.size.x, 0.0, "a name zone lost its width")
		assert_true(rect.position.x >= -0.5 and rect.position.y >= -0.5
			and rect.end.x <= card.size.x + 0.5 and rect.end.y <= card.size.y + 0.5,
			"a name zone left the card: %s vs %s" % [rect, card.size])
		if str(zone.get("kind", "")) == InterestNames.PLAYER:
			players.append(str(zone.get("id", "")))
		else:
			clubs[str(zone.get("id", ""))] = true
	assert_true(clubs.has("ENG-CRY1"), "the seller club name was not registered")
	assert_true(clubs.has("ENG-ARS1"), "the buyer club name was not registered")
	assert_eq(players, ["P-9"], "the player copy name zone was not registered")
