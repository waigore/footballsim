class_name BottomBandFixtures
extends RefCounted


const REGISTRY := "res://data/bottom_band_surfaces.json"
const SAFE_BOTTOM := 24.0
const TOP_VIEWPORTS := [
	Vector2(1280.0, 720.0),
	Vector2(1920.0, 1080.0),
	Vector2(844.0, 390.0),
	Vector2(1097.0, 507.0),
]

static var _cache_dir := ""
static var _club_dir := ""
static var _comp_dir := ""


class FakeSearchScreen:
	extends Control
	var vp := Vector2.ZERO
	var mouse := Vector2(-1000.0, -1000.0)
	var body = null
	var season = null
	var touch := false

	func design_vp() -> Vector2:
		return vp

	func search_fold() -> float:
		return 0.0


class FakePicker:
	var league_filter := ""
	var ids := ["ENG-MUN1", "ENG-MCI1"]

	func home_id() -> String:
		return "ENG-MUN1"

	func clubs_line(count: int, competition_name: String) -> String:
		return "%d CLUBS · %s" % [count, competition_name.to_upper()]

	func header_line() -> String:
		return "1384 CLUBS · 64 COMPETITIONS"


class FakeWikiOverlayBody:
	var scroll := 0.0

	func rows() -> Array:
		var out: Array = []
		for i in range(6):
			out.append({"k": "section", "text": "SECTION %d" % (i + 1),
				"rect": Rect2(0.0, float(i) * 160.0, 600.0, 24.0)})
		return out


class FakeWikiOverlayScreen:
	var vp := Vector2.ZERO
	var touch := false
	var page_data := {}
	var body := FakeWikiOverlayBody.new()

	func design_vp() -> Vector2:
		return vp


class FakeRadarScreen:
	extends Control
	var vp := Vector2.ZERO
	var touch := false
	var page_data := {}
	var search = null
	var interest = null
	var jump = null
	var picker = null

	func design_vp() -> Vector2:
		return vp


static func setup() -> void:
	_cache_dir = TestScratch.dir("cache_test_bottom_band")
	_club_dir = TestScratch.dir("clubs_test_bottom_band")
	_comp_dir = TestScratch.dir("comps_test_bottom_band")
	PLDatabase.cache_dir = _cache_dir
	CustomClubStore.dir = _club_dir
	CustomCompetitionStore.dir = _comp_dir
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


static func teardown() -> void:
	clear_safe_area()
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	CustomCompetitionStore.dir = CustomCompetitionStore.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


static func simulate_safe_area() -> void:
	DisplayCaps.simulate_safe_margins(Vector4(0.0, 0.0, 0.0, SAFE_BOTTOM))


static func clear_safe_area() -> void:
	DisplayCaps.clear_simulated_safe_margins()


static func registry() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(REGISTRY)) as Dictionary


static func band_rect(vp: Vector2) -> Rect2:
	return ChromeRhythm.bottom_band_rect(vp, DisplayCaps.safe_bottom(vp))


static func usable_bottom(vp: Vector2) -> float:
	return ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))


static func status_bar_rect(vp: Vector2, font: Font) -> Rect2:
	return StatusBarLayout.bar_rect(vp, DisplayCaps.safe_bottom(vp), font)


static func band_height() -> float:
	return ChromeRhythm.BOTTOM_BAND_H


static func band_reserve(vp: Vector2) -> float:
	return ChromeRhythm.band_reserve(vp)


static func scroll_extent(raw: float, view: float, reserve: float) -> float:
	return ChromeRhythm.scroll_extent(raw, view, reserve)


static func _rect(id: String, r: Rect2) -> Dictionary:
	return {"id": id, "rect": r}


static func _node_text(node: Control) -> String:
	if node is Label:
		return (node as Label).text
	if node is Button:
		return (node as Button).text
	if node is LineEdit:
		return (node as LineEdit).text
	if node is TextEdit:
		return (node as TextEdit).text
	return ""


static func _effective_rect(node: Control) -> Rect2:
	var r: Rect2 = node.get_global_rect()
	var parent: Node = node.get_parent()
	while parent != null and parent is Control:
		var pc := parent as Control
		if pc.clip_contents:
			r = r.intersection(pc.get_global_rect())
		parent = parent.get_parent()
	return r


static func _rel_name(node: Node, root: Node) -> String:
	var parts: Array = []
	var cur: Node = node
	while cur != null and cur != root:
		var raw := str(cur.name)
		if raw.begins_with("@"):
			raw = "%s[%d]" % [cur.get_class(), cur.get_index()]
		parts.append(raw)
		cur = cur.get_parent()
	parts.reverse()
	return "/".join(PackedStringArray(parts))


static func _collect_one(node: Node, root: Node, skip: Array, out: Array) -> void:
	for s in skip:
		if node == s:
			return
	if node is Control:
		var ctrl := node as Control
		if not ctrl.is_visible_in_tree():
			return
		var text := _node_text(ctrl)
		if ctrl.mouse_filter != Control.MOUSE_FILTER_IGNORE or text.strip_edges() != "":
			var r := _effective_rect(ctrl)
			if r.size.x > 0.5 and r.size.y > 0.5:
				out.append(_rect(_rel_name(ctrl, root), r))
	for child in node.get_children():
		_collect_one(child, root, skip, out)


static func control_rects(root: Control, skip: Array = []) -> Array:
	var out: Array = []
	for child in root.get_children():
		_collect_one(child, root, skip, out)
	return out


static func surface_rects(sid: String, vp: Vector2, touch: bool) -> Array:
	match sid:
		"match_hud_controls":
			return [_rect("controls", HudControlsPage.rect(vp, touch))]
		"match_hud_layout":
			return _hud_layout_rects(vp, touch)
		"match_hud_roster":
			return _hud_roster_rects(vp)
		"match_hud_stats":
			return _hud_stats_rects(vp)
		"league_body":
			return _league_body_rects(vp)
		"league_table_mode_bar":
			return _league_table_mode_rects(vp, touch)
		"league_table_legend":
			return _league_table_legend_rects(vp)
		"league_podium":
			return _league_podium_rects(vp, touch)
		"league_drawer_metrics":
			return _league_drawer_metric_rects(vp)
		"league_drawer_view":
			return _league_drawer_view_rects(vp, touch)
		"league_detail_sheet":
			return _league_detail_rects(vp, touch)
		"main_menu_layout":
			return _main_menu_layout_rects(vp)
		"main_menu_screen":
			return _main_menu_screen_rects(vp, touch)
		"wiki_header":
			return _wiki_rects(vp, touch)
		"wiki_squad_picker":
			return _wiki_squad_picker_rects(vp, touch)
		"wiki_jump":
			return _wiki_jump_rects(vp, touch)
		"wiki_radar_picker":
			return _wiki_radar_picker_rects(vp, touch)
		"status_bar":
			return _status_bar_rects(vp)
		"league_status_bar":
			return _league_status_rects(vp)
		"custom_club_editor":
			return _custom_editor_rects(vp, touch)
		"custom_clubs_list":
			return _custom_list_rects(vp, touch)
		"pre_match":
			return _pre_match_rects(vp, touch)
		"settings":
			return _settings_rects(vp, touch)
		"interest_menu":
			return _interest_menu_rects(vp)
		"date_overlay":
			return _date_overlay_rects(vp)
		"date_tooltip":
			return _date_tooltip_rects(vp)
		"fixture_picker_doors":
			return _picker_rects(vp, touch)
		"league_wizard_nations_list":
			return _league_wizard_nations_rects(vp, touch)
		"pinned_strip":
			return _pinned_strip_rects(vp)
		"search_frame":
			return _search_rects(vp, touch)
		"cup_draw_board":
			return _cup_draw_rects(vp)
		"league_detail_sheet":
			return _league_detail_rects(vp, touch)
		"nation_picker_overlay":
			return _nation_picker_rects(vp, touch)
	return []


static func _league_detail_rects(vp: Vector2, touch: bool) -> Array:
	var nation := {"country": "England", "name": "ENGLAND",
		"labels": ["FAST", "FULL"], "ids": ["", "full"], "chosen": 0,
		"badge": "FAST", "kind": "fast", "locked": false, "lock_reason": "",
		"has_pending": false, "next_season_label": "", "pending_note": ""}
	var view := {"touch": touch, "pending_count": 0, "pending_summary": "", "error": "",
		"floor_open": "England",
		"regions": [{"id": "europe", "label": "Europe", "expanded": true,
			"nations": [nation]}]}
	var sheet := LeagueDetailSheet.new()
	var root := _scratch_root(sheet.board)
	var items := sheet.layout(vp, view)
	var out: Array = []
	for raw in items:
		var item: Dictionary = raw
		var id := str(item.get("id", ""))
		var kind := str(item.get("kind", ""))
		if bool(item.get("pinned", false)) or bool(item.get("overlay", false)) \
				or kind == "floor":
			out.append(_rect(id if id != "" else kind, item["rect"] as Rect2))
	_scratch_drop(root, sheet.board)
	return out


static func _nation_picker_rects(vp: Vector2, touch: bool) -> Array:
	var anchor := Rect2(minf(24.0, vp.x * 0.1), maxf(160.0, vp.y * 0.55),
		minf(320.0, vp.x - 48.0), 44.0)
	var placement := NationPickerModel.place(anchor, vp, NationPickerModel.fold(vp, touch),
		169, touch)
	return [_rect("overlay", placement["rect"] as Rect2),
		_rect("search_band", placement["band"] as Rect2),
		_rect("list", placement["list"] as Rect2)]


static func _hud_layout_rects(vp: Vector2, touch: bool) -> Array:
	var out: Array = []
	out.append(_rect("commentary", HudLayout.commentary_rect(vp)))
	out.append(_rect("hud_toggle", HudLayout.hud_toggle_rect(vp, touch)))
	out.append(_rect("camera_pill", HudLayout.camera_pill_rect(vp, touch)))
	out.append(_rect("sim_chip", HudLayout.sim_chip_rect(vp, touch)))
	var intro: Dictionary = HudBannersBand.intro_layout(vp, touch, 1.0, "", false, 0.0,
		false, "play")
	out.append(_rect("intro", Rect2(24.0, float(intro["y"]),
		minf(690.0, vp.x - 48.0), float(intro["h"]))))
	return out


static func _hud_roster_rects(vp: Vector2) -> Array:
	var out: Array = []
	var baselines: Array = HudRosterBand.status_baselines(vp)
	for i in range(baselines.size()):
		out.append(_rect("status_%d" % i, Rect2(vp.x - 24.0 - 220.0,
			float(baselines[i]) - 12.0, 220.0, 14.0)))
	return out


static func _hud_stats_rects(vp: Vector2) -> Array:
	var out: Array = [_rect("stats", HudStatsPage.rect(vp)),
		_rect("momentum", HudStatsPage.momentum_rect(vp))]
	for r in HudStatsPage.stepper_rects(vp):
		out.append(_rect("stepper", r))
	return out


static func _league_body_rects(vp: Vector2) -> Array:
	var out: Array = []
	var body := LeagueBody.new()
	body.cue = true
	var root := _scratch_root(body)
	var items := [{"id": "", "rect": Rect2(24.0, LeagueBody.TOP,
		maxf(vp.x - 48.0, 1.0), vp.y + 40.0)}]
	body.set_sheet(items, vp, true, LeagueChrome.BAR_H)
	out.append(_rect("fixed_bar_body", Rect2(body.position, body.size)))
	body.set_sheet(items, vp, true, 0.0)
	body.layout_cue()
	var metrics: Dictionary = body.scroll_metrics
	var axis: Dictionary = (metrics["axes"] as Dictionary)["v"]
	out.append(_rect("more_below_cue",
		Rect2(body.position + body._cue.position, body._cue.size)))
	_scratch_drop(root, body)
	return out


static func league_body_probe(vp: Vector2) -> Dictionary:
	var body := LeagueBody.new()
	body.cue = true
	var root := _scratch_root(body)
	var items := [{"id": "", "rect": Rect2(24.0, LeagueBody.TOP,
		maxf(vp.x - 48.0, 1.0), vp.y + 40.0)}]
	body.set_sheet(items, vp, true, LeagueChrome.BAR_H)
	var fixed_bar_end: float = body.position.y + body.size.y + LeagueChrome.BAR_H
	body.set_sheet(items, vp, true, 0.0)
	body.layout_cue()
	var axis: Dictionary = (body.scroll_metrics["axes"] as Dictionary)["v"]
	var out := {
		"reserve": float(axis.get("reserve", 0.0)),
		"trailing": float(axis.get("extent", 0.0)) - float(axis.get("raw", 0.0)),
		"cue_end": body.position.y + body._cue.position.y + body._cue.size.y,
		"fixed_bar_end": fixed_bar_end,
	}
	_scratch_drop(root, body)
	return out


static func custom_list_probe(vp: Vector2, touch: bool) -> Dictionary:
	var rows: Array = []
	for i in range(24):
		var club := CustomClubDefaults.build("Club %d" % i,
			CustomClubStature.DEFAULT_STATURE, CustomClubDefaults.NATION, i)
		club["id"] = "probe_club_%d" % i
		rows.append({"id": str(club["id"]), "name": str((club["identity"] as Dictionary)["name"]),
			"detail": "England  ·  50 OVR  ·  20 players", "club": club})
	var screen := CustomClubsScreen.new()
	var root := _scratch_root(screen)
	screen.open(rows, [], touch, vp)
	screen.scroll_by(1.0e7)
	var last_bottom := 0.0
	for child in screen._body.get_children():
		var ctrl := child as Control
		last_bottom = maxf(last_bottom, float(ctrl.get_meta("rest_y", 0.0)) + ctrl.size.y)
	var out := {
		"trailing": screen.content_height - screen._content_h,
		"last_bottom": screen._body.position.y + last_bottom - screen.scroll,
		"usable": usable_bottom(vp),
	}
	_scratch_drop(root, screen)
	return out


static func _league_table_mode_rects(vp: Vector2, touch: bool) -> Array:
	var out: Array = []
	for reading in [LeagueTableLayout.COMPACT, LeagueTableLayout.FULL,
			LeagueTableLayout.FORM]:
		for item in LeagueTableLayout.mode_bar(reading, vp, touch):
			out.append(_rect(str(item["id"]), item["rect"]))
	return out


static func _league_table_legend_rects(vp: Vector2) -> Array:
	var out: Array = []
	for touch in [false, true]:
		var legend := LeagueTableChrome.legend_rect(vp, touch, true)
		out.append(_rect("zone_legend_%s" % str(touch), Rect2(legend.position,
			Vector2(maxf(legend.size.x, 1.0), maxf(legend.size.y, 12.0)))))
	return out


static func _league_podium_rects(vp: Vector2, touch: bool) -> Array:
	var sheet := LeaguePodiumSheet.new()
	var out: Array = []
	for item in sheet.layout(vp, {"summary": {}, "continental": [],
			"player_interests": [], "touch": touch}):
		if str(item.get("kind", "")) == "button":
			out.append(_rect(str(item["id"]), item["rect"]))
	sheet.body.free()
	return out


static func _league_drawer_metric_rects(vp: Vector2) -> Array:
	var panel := LeaguePanel.new()
	panel.cups = true
	panel.europe_on = true
	panel.conmebol_on = true
	panel.afc_on = true
	var out: Array = []
	var list := panel.items()
	for i in range(list.size()):
		out.append(_rect(str(list[i]["id"]), panel.item_rect(vp, i)))
	return out


static func _league_drawer_view_rects(vp: Vector2, touch: bool) -> Array:
	var panel := LeaguePanel.new()
	panel.cups = true
	panel.europe_on = true
	panel.conmebol_on = true
	panel.afc_on = true
	panel.active = "hub"
	panel.touch = touch
	panel.slide = 1.0
	panel.target = 1.0
	var view := LeaguePanelView.new()
	var root := _scratch_root(view)
	view.sync(vp, panel, "hub")
	var out := control_rects(view)
	_scratch_drop(root, view)
	return out


static func _league_detail_rects(vp: Vector2, touch: bool) -> Array:
	var sheet := LeagueDetailSheet.new()
	var view := {
		"touch": touch, "pending_count": 0, "error": "", "pending_summary": "",
		"floor_open": "england",
		"regions": [{
			"id": "europe", "label": "EUROPE", "full": 1, "playable": 1,
			"pending": 0, "expanded": true, "next_season_label": "",
			"nations": [{
				"country": "england", "name": "ENGLAND",
				"labels": ["LEAGUE ONE", "LEAGUE TWO", "NATIONAL"],
				"ids": ["ENG-3", "ENG-4", ""], "chosen": 1, "badge": "FULL",
				"kind": "full", "locked": false, "lock_reason": "",
				"has_pending": false, "pending_note": "",
			}],
		}],
	}
	var out: Array = []
	for raw in sheet.layout(vp, view):
		var item: Dictionary = raw
		if bool(item.get("pinned", false)) or bool(item.get("overlay", false)):
			out.append(_rect(str(item.get("id", "")), item["rect"] as Rect2))
	sheet.board.free()
	return out


static func _main_menu_layout_rects(vp: Vector2) -> Array:
	var built := MenuLayout.layout(vp, false, false, UiTheme.bold())
	var out: Array = []
	for door in built["doors"] as Array:
		out.append(_rect(str(door["id"]), door["rect"]))
	return out


static func _main_menu_screen_rects(vp: Vector2, touch: bool) -> Array:
	var sheet := MenuScreen.new()
	var root := _scratch_root(sheet)
	sheet.show_menu(false, 0.7, touch, vp, false)
	var out := control_rects(sheet)
	_scratch_drop(root, sheet)
	return out


static func _status_bar_rects(vp: Vector2) -> Array:
	var margins := DisplayCaps.safe_area_margins(vp)
	var out: Dictionary = StatusBarLayout.layout(UiTheme.medium(), vp, margins, false, true,
		"My Save", "2026-27", "2026-07-12", "HOLD A CLUB NAME TO FOLLOW IT",
		"HOLD A NAME TO FOLLOW")
	var rects: Array = [_rect("bar", out["rect"] as Rect2)]
	var zone: Rect2 = out["date_rect"] as Rect2
	if zone.size.x > 0.0:
		rects.append(_rect("date_hint", zone))
	return rects


static func _league_status_rects(vp: Vector2) -> Array:
	var safe: float = DisplayCaps.safe_bottom(vp)
	var out: Array = [_rect("status_bar",
		StatusBarLayout.bar_rect(vp, safe, UiTheme.medium()))]
	for item in LeagueTableLayout.mode_bar(LeagueTableLayout.FULL, vp, false, true):
		out.append(_rect("mode:" + str(item["id"]), item["rect"] as Rect2))
	return out


static func _wiki_rects(vp: Vector2, touch: bool) -> Array:
	var sv := SubViewport.new()
	sv.size = Vector2i(int(vp.x), int(vp.y))
	var root := _scratch_root(sv)
	var wiki := WikiScreen.new()
	wiki.set_anchors_preset(Control.PRESET_FULL_RECT)
	sv.add_child(wiki)
	wiki.size = vp
	wiki.ui_scale = 1.0
	wiki.touch = touch
	wiki.open("league", "")
	WikiHeaderPaint.paint(wiki)
	var out := control_rects(wiki.chrome)
	var br := WikiHeader.body_rect(vp, HudLayout.is_compact(vp), touch,
		not wiki.strip.chips.is_empty())
	out.append(_rect("body_rect", br))
	for zone in wiki.hints.zones:
		out.append(_rect("date_hint", zone["rect"] as Rect2))
	_scratch_drop(root, sv)
	return out


static func _wiki_squad_picker_rects(vp: Vector2, touch: bool) -> Array:
	var screen := FakeWikiOverlayScreen.new()
	screen.vp = vp
	screen.touch = touch
	var picker := WikiSquadPicker.new()
	picker.open(screen, WikiSquadColumns.default_state())
	var built: Dictionary = picker.layout(vp)
	var out: Array = [_rect("panel", built["panel"] as Rect2),
		_rect("close", built["close"] as Rect2)]
	for raw in built["presets"]:
		var preset: Dictionary = raw
		out.append(_rect("preset:" + str(preset["name"]), preset["rect"] as Rect2))
	for raw in built["items"]:
		var item: Dictionary = raw
		out.append(_rect(str(item.get("kind", "")) + ":" + str(item.get("id", "")),
			item["rect"] as Rect2))
	picker.close()
	return out


static func _wiki_jump_rects(vp: Vector2, touch: bool) -> Array:
	var screen := FakeWikiOverlayScreen.new()
	screen.vp = vp
	screen.touch = touch
	var jump := WikiJump.new()
	jump.open(screen)
	var built: Dictionary = jump.layout(vp)
	var out: Array = [_rect("panel", built["panel"] as Rect2),
		_rect("list", built["list"] as Rect2)]
	for raw in built["items"]:
		var item: Dictionary = raw
		out.append(_rect("item:%d" % int(item.get("index", 0)),
			item["rect"] as Rect2))
	jump.close()
	return out


static func _wiki_radar_picker_rects(vp: Vector2, touch: bool) -> Array:
	var screen := FakeRadarScreen.new()
	screen.vp = vp
	screen.touch = touch
	var root := _scratch_root(screen)
	var picker := WikiRadarPicker.new()
	picker.open(screen, "")
	var built: Dictionary = picker.layout(vp)
	var out: Array = [_rect("panel", built["panel"] as Rect2),
		_rect("close", built["close"] as Rect2),
		_rect("field", built["field"] as Rect2),
		_rect("list", built["list"] as Rect2)]
	picker.close()
	_scratch_drop(root, screen)
	return out


static func _custom_editor_rects(vp: Vector2, touch: bool) -> Array:
	var out: Array = []
	var club := CustomClubDefaults.build("Band Club",
		CustomClubStature.DEFAULT_STATURE, CustomClubDefaults.NATION, 3)
	club["id"] = "band_club"
	var wizard := CustomClubWizard.new()
	var root := _scratch_root(wizard)
	wizard.open(CustomClubDraft.new(club, true), touch, vp)
	out.append_array(control_rects(wizard))
	for entry in wizard.all_doors():
		out.append(_rect("club_door:" + str(entry["id"]),
			(entry["node"] as Control).get_global_rect()))
	_scratch_drop(root, wizard)
	var comp := CustomCompetitionDefaults.blank("league", 5)
	comp["id"] = "band_comp"
	var cw := CustomCompetitionWizard.new()
	var croot := _scratch_root(cw)
	cw.open(CustomCompetitionDraft.new(comp, true, {}), touch, vp)
	out.append_array(control_rects(cw))
	_scratch_drop(croot, cw)
	return out


static func _custom_list_rects(vp: Vector2, touch: bool) -> Array:
	var out: Array = []
	var rows: Array = []
	for i in range(8):
		var club := CustomClubDefaults.build("Club %d" % i,
			CustomClubStature.DEFAULT_STATURE, CustomClubDefaults.NATION, i)
		club["id"] = "band_club_%d" % i
		rows.append({"id": str(club["id"]), "name": str((club["identity"] as Dictionary)["name"]),
			"detail": "England  ·  50 OVR  ·  20 players", "club": club})
	var screen := CustomClubsScreen.new()
	var root := _scratch_root(screen)
	screen.open(rows, [], touch, vp)
	out.append_array(control_rects(screen, [screen._body]))
	_scratch_drop(root, screen)
	var comps: Array = []
	for i in range(8):
		comps.append({"id": "c%d" % i, "name": "League %d" % i,
			"detail": "England  ·  8 clubs", "accent": "#1f7a4c",
			"code": "L%d" % i, "club": {}})
	var cscreen := CustomCompetitionsScreen.new()
	var croot := _scratch_root(cscreen)
	cscreen.open(comps, [], touch, vp)
	out.append_array(control_rects(cscreen, [cscreen._body]))
	_scratch_drop(croot, cscreen)
	return out


static func _pre_match_rects(vp: Vector2, touch: bool) -> Array:
	var screen := PreMatchScreen.new()
	var root := _scratch_root(screen)
	screen.ui_scale = 1.0
	screen.size = vp
	screen.touch = touch
	screen.setup(PreMatchModel.build("ENG-MUN1", "ENG-MCI1", {}, null))
	screen.layout(vp)
	var out := control_rects(screen)
	for item in screen.buttons:
		out.append(_rect("door:" + str(item["id"]), item["rect"]))
	var geo: Dictionary = screen.screen._geo
	for key in ["home_pitch", "away_pitch", "home_out", "away_out", "home_quote",
			"away_quote", "subplots", "news"]:
		var r: Rect2 = geo.get(key, Rect2())
		if r.size.x > 0.0 and r.size.y > 0.0:
			out.append(_rect("region:" + key, r))
	_scratch_drop(root, screen)
	return out


static func _settings_rects(vp: Vector2, touch: bool) -> Array:
	var screen := SettingsScreen.new()
	var root := _scratch_root(screen)
	screen.open(0.7, true, "highlights", "GBP", touch, vp)
	var out := control_rects(screen)
	out.append(_rect("card", screen.rect_for("card")))
	_scratch_drop(root, screen)
	return out


static func _interest_menu_rects(vp: Vector2) -> Array:
	var menu := InterestMenu.new()
	menu.show("ENG-MUN1", "Manchester United", "MUN", false,
		Vector2(vp.x * 0.5, vp.y - 4.0))
	return [_rect("menu", menu.rect(vp)), _rect("door", menu.door_rect(vp)),
		_rect("close", menu.close_rect(vp))]


static func _date_overlay_rects(vp: Vector2) -> Array:
	var over := DateOverlay.new()
	var root := _scratch_root(over)
	var zone := {"text": "15 August 2026", "date": "2026-08-15",
		"rect": Rect2(40.0, vp.y - 90.0, 60.0, 12.0)}
	over.show_text(zone, vp)
	var panel := over.tooltip.get_node("Panel") as Panel
	var out: Array = [_rect("bubble", Rect2(panel.position, panel.size))]
	_scratch_drop(root, over)
	return out


static func _date_tooltip_rects(vp: Vector2) -> Array:
	var tip := DateTooltip.new()
	var root := _scratch_root(tip)
	tip.show_zone({"date": "2026-08-15",
		"rect": Rect2(40.0, vp.y - 90.0, 60.0, 12.0)}, vp)
	var out: Array = [_rect("bubble", Rect2(tip._panel.position, tip._panel.size))]
	_scratch_drop(root, tip)
	return out


static func _picker_rects(vp: Vector2, touch: bool) -> Array:
	var picker := FakePicker.new()
	var plan := LeagueChromePicker.picker_plan(vp, touch, picker.header_line(), true, true)
	var out: Array = []
	var count: Rect2 = (plan["count"] as Dictionary)["rect"]
	out.append(_rect("count", count))
	var cards: Array = plan["cards"]
	for i in range(cards.size()):
		out.append(_rect("card:%d" % i, cards[i] as Rect2))
	for spec in plan["arrow_specs"]:
		out.append(_rect(str(spec["id"]), spec["rect"] as Rect2))
	for spec in plan["winner_specs"]:
		out.append(_rect("win:" + str(spec["id"]), spec["rect"] as Rect2))
	for spec in plan["door_specs"]:
		out.append(_rect(str(spec["id"]), spec["rect"] as Rect2))
	if bool(plan["bar_shown"]):
		out.append(_rect("bar", StatusBarLayout.bar_rect(vp, DisplayCaps.safe_bottom(vp),
			UiTheme.medium())))
	return out


static func _league_wizard_nations_rects(vp: Vector2, touch: bool) -> Array:
	var anchor := Rect2(40.0, vp.y * 0.5, 120.0, 30.0)
	var options := [{"id": "off", "label": "NOT IN THIS SAVE"},
		{"id": "tier1", "label": "TIER ONE"}]
	var items := [{"kind": "floor", "id": "wfloor:England", "rect": anchor,
		"options": options, "chosen": "off"}]
	var view := {"floor_open": "England"}
	var opened := LeagueWizardNations.open_list(items, view, touch, vp)
	return [_rect("popup", opened["rect"] as Rect2)]


static func _pinned_strip_rects(vp: Vector2) -> Array:
	var strip := PinnedStrip.new()
	var root := _scratch_root(strip)
	strip.settle([
		{"bar": 30.0, "view": Rect2(0.0, vp.y - 60.0, vp.x, 30.0),
			"rect": Rect2(0.0, vp.y - 60.0, vp.x, 30.0)},
		{"id": "back", "kind": "button", "label": "BACK",
			"rect": Rect2(24.0, 12.0, 96.0, 32.0)},
	], vp)
	var out: Array = [_rect("ground", Rect2(strip._ground.position,
		strip._ground.size))]
	for door in strip._doors:
		if (door as Control).visible:
			out.append(_rect(str((door as Control).name),
				Rect2((door as Control).position, (door as Control).size)))
	_scratch_drop(root, strip)
	return out


static func _search_rects(vp: Vector2, touch: bool) -> Array:
	var screen := FakeSearchScreen.new()
	screen.vp = vp
	screen.touch = touch
	var frame := SearchFrame.new(screen, null, null)
	var fold: float = frame.fold()
	var field: Rect2 = SearchBand.field_rect(vp, touch, 0.0, true)
	var overlay := SearchOverlay.new()
	var root := _scratch_root(overlay)
	var state := EntitySearchState.new()
	state.query = "man"
	state.expanded = true
	state.open = true
	state.rows = []
	overlay.settle(state, vp, touch, field, fold, Rect2())
	var out: Array = [_rect("list", overlay.list_rect())]
	for entry in overlay.doors():
		out.append(_rect(str(entry["id"]), entry["rect"]))
	_scratch_drop(root, overlay)
	return out


static func _cup_draw_rects(vp: Vector2) -> Array:
	var board := CupDrawBoard.new()
	var root := _scratch_root(board)
	board.settle([], vp, "THE DRAW IS SETTLED  ·  BACK RETURNS TO THE CUP")
	var out: Array = []
	if board._settled.visible:
		out.append(_rect("settled", board._settled.get_global_rect()))
	_scratch_drop(root, board)
	return out


static func _scratch_root(node: Node) -> Node:
	var host := Control.new()
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Engine.get_main_loop().root.add_child(host)
	host.add_child(node)
	return host


static func _scratch_drop(host: Node, node: Node) -> void:
	if node.get_parent() == host:
		host.remove_child(node)
	if host.get_parent() != null:
		host.get_parent().remove_child(host)
	host.free()
