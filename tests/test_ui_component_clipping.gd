extends GdToolsTest

const MARGIN := 16.0
const LONG_HOME := "Wolverhampton Wanderers"
const LONG_AWAY := "Brighton & Hove Albion"
const LONG_CLUB := "Petrocub Hîncești"
const LONG_CLUB2 := "Víkingur Reykjavík"
const LONG_MANAGER := "Maximilian-Philippe Arnold"
const LONG_PLAYER := "Jean-Pierre-Alexandre Dubois"
const LONG_HEADLINE := "Knockout tie decided on penalties after four goals"
const LONG_HOOK := "Derby day · four goals · penalties decided it"
const LONG_TEXT := "A very long commentary sentence about the winning goal and the crowd"
const LONG_RIGHT := "120+4' · PENS"
const LONG_TAG := "KNOCKOUT TIE"
const LONG_CUE := "Wolverhampton Wanderers · Tier 3 vs Tier 1"

const CONTROL_EXCEPTIONS := {
	"headline_card_club|label_border_crowded": {"count": 32, "issue": 3093},
	"sheet_row_link|label_border_crowded": {"count": 32, "issue": 3163},
	"sheet_row_link|label_box_overflows_parent": {"count": 32, "issue": 3163},
	"league_jobs_sheet|label_border_crowded": {"count": 96, "issue": 3163},
	"pulse_arc_card|font_metric_mismatch": {"count": 66, "issue": 3163},
	"interest_news_flat|clipped_text": {"count": 4, "issue": 3163},
}

const HUD_PLATE_EXCEPTIONS := {
	"hud_top_band|clipped_text": {"count": 64, "issue": 3163},
}

const HUD_LAYOUT_EXCEPTIONS := {
	"hud_layout|clipped_control": {"count": 2, "issue": 3163},
	"hud_layout|overlapping_plates": {"count": 4, "issue": 3163},
}

class HudCanvas extends Control:
	var render: Callable = Callable()
	var drawn := false

	func _draw() -> void:
		if render.is_valid():
			render.call()
		drawn = true


class CaptureCommentary extends HudCommentary:
	var lines: Array = []

	func _init(panel: Color, accent: Color, ink: Color, muted: Color) -> void:
		super(panel, accent, ink, muted)

	func _text(_c: CanvasItem, pos: Vector2, s: String, role: StringName, color: Color,
			font: Font) -> void:
		lines.append({"pos": pos, "text": s, "size": UiTypography.hud_size(role), "color": color, "font": font, "role": role})


class ScreenStub extends RefCounted:
	var touch := false
	var vp := Vector2.ZERO

	func design_vp() -> Vector2:
		return vp


func after_each() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func after_all() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_control_widgets_clip_stress_matrix() -> void:
	var found: Dictionary = {}
	for density in UiClipStress.SCALES:
		for touch in UiClipStress.MODES:
			for width in UiClipStress.WIDTHS:
				await _run_control_combo(found, density, touch, width)
	_assert_map("controls", found, CONTROL_EXCEPTIONS)


func test_hud_plates_clip_stress_matrix() -> void:
	var found: Dictionary = {}
	for density in UiClipStress.SCALES:
		for touch in UiClipStress.MODES:
			for width in UiClipStress.WIDTHS:
				await _run_hud_combo(found, density, touch, width)
	_assert_map("hud", found, HUD_PLATE_EXCEPTIONS)


func test_hud_layout_rects_fit_every_matrix_viewport() -> void:
	var found: Dictionary = {}
	for touch in UiClipStress.MODES:
		for width in UiClipStress.WIDTHS:
			var vp := UiClipStress.viewport_for(width)
			var combo := "%s-%d" % ["touch" if touch else "mouse", int(width)]
			var named := {
				"scoreboard": HudLayout.scoreboard_rect(vp),
				"commentary": HudLayout.commentary_rect(vp),
				"camera_pill": HudLayout.camera_pill_rect(vp, touch),
				"sim_chip": HudLayout.sim_chip_rect(vp, touch),
				"hud_toggle": HudLayout.hud_toggle_rect(vp, touch),
				"dugout": HudDugout.rect(vp, touch, 140.0),
			}
			var screen := "clip-hud-layout-%s" % combo
			_collect(found, "hud_layout", screen,
				UiClipStress.audit_rects(screen, named, vp))
	_assert_map("hud-layout", found, HUD_LAYOUT_EXCEPTIONS)


func test_synthetic_clipping_and_crowding_failures_fail_the_audit() -> void:
	var root := Control.new()
	add_child(root)
	UiClipStress.configure(root, Vector2(913.0, 411.0), 2.0)
	var panel := Panel.new()
	panel.name = "TinyPanel"
	panel.position = Vector2(10.0, 10.0)
	panel.size = Vector2(80.0, 20.0)
	root.add_child(panel)
	var box := StyleBoxFlat.new()
	box.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", box)
	var crowded := Label.new()
	crowded.name = "Crowded"
	crowded.text = "CLIPPED TEXT"
	crowded.add_theme_font_override("font", UiClipStress.bold_font())
	crowded.add_theme_font_size_override("font_size", 9)
	crowded.position = Vector2(0.0, -8.0)
	crowded.size = Vector2(200.0, 12.0)
	panel.add_child(crowded)
	var clipped := Panel.new()
	clipped.name = "TinyClip"
	clipped.position = Vector2(120.0, 10.0)
	clipped.size = Vector2(60.0, 16.0)
	clipped.clip_contents = true
	root.add_child(clipped)
	var over := Label.new()
	over.name = "Over"
	over.text = "OVERRUN"
	over.add_theme_font_override("font", UiClipStress.bold_font())
	over.add_theme_font_size_override("font_size", 16)
	over.clip_text = true
	clipped.add_child(over)
	over.position = Vector2(-12.0, -10.0)
	over.size = Vector2(20.0, 8.0)
	await get_tree().process_frame
	var rules: Dictionary = {}
	for raw in UiClipStress.audit("clip-synthetic-fail", root):
		rules[str((raw as Dictionary).get("rule", ""))] = true
	assert_true(rules.has("label_border_crowded"), "border crowding was not caught: %s" % str(rules))
	assert_true(rules.has("label_box_overflows_parent"),
		"box overflow was not caught: %s" % str(rules))
	assert_true(rules.has("clipped_text"), "clipped text was not caught: %s" % str(rules))
	assert_true(rules.has("font_metric_mismatch"),
		"font metric mismatch was not caught: %s" % str(rules))
	var overlap_rules: Dictionary = {}
	for raw in UiClipStress.audit_rects("clip-synthetic-overlap",
			{"left": Rect2(0.0, 0.0, 60.0, 60.0), "right": Rect2(30.0, 30.0, 60.0, 60.0)},
			Vector2(200.0, 200.0)):
		overlap_rules[str((raw as Dictionary).get("rule", ""))] = true
	assert_true(overlap_rules.has("overlapping_plates"),
		"plate overlap was not caught: %s" % str(overlap_rules))
	root.queue_free()
	var clean_root := Control.new()
	add_child(clean_root)
	UiClipStress.configure(clean_root, Vector2(1280.0, 800.0), 1.0)
	var clean_panel := Panel.new()
	clean_panel.position = Vector2(10.0, 10.0)
	clean_panel.size = Vector2(220.0, 90.0)
	clean_root.add_child(clean_panel)
	var clean_box := StyleBoxFlat.new()
	clean_box.set_border_width_all(1)
	clean_panel.add_theme_stylebox_override("panel", clean_box)
	var clean := Label.new()
	clean.name = "Clean"
	clean.text = "OK"
	clean.add_theme_font_override("font", UiClipStress.bold_font())
	clean.add_theme_font_size_override("font_size", 14)
	clean.position = Vector2(12.0, 14.0)
	clean.size = Vector2(120.0, 30.0)
	clean_panel.add_child(clean)
	await get_tree().process_frame
	var clean_findings := UiClipStress.audit("clip-synthetic-clean", clean_root)
	assert_eq(clean_findings.size(), 0, "clean fixture produced findings: %s" % str(clean_findings))
	clean_root.queue_free()
	await get_tree().process_frame


func test_synthetic_painted_text_overflow_fails_the_audit() -> void:
	var call := {"text": "OVERFLOW", "pos": Vector2(-40.0, 12.0), "size": 12,
		"font": UiClipStress.bold_font(), "color": Color.WHITE}
	var vp := Vector2(411.0, 913.0)
	var bounds := Rect2(0.0, 0.0, 120.0, 40.0)
	var rules: Dictionary = {}
	for raw in UiClipStress.audit_painted("clip-synthetic-painted", [call], bounds, vp, "hud"):
		rules[str((raw as Dictionary).get("rule", ""))] = true
	assert_true(rules.has("label_overflows_parent"),
		"painted overflow was not caught: %s" % str(rules))
	assert_true(rules.has("clipped_text"), "painted clipping was not caught: %s" % str(rules))


func _run_control_combo(found: Dictionary, density: float, touch: bool, width: float) -> void:
	var vp := UiClipStress.viewport_for(width)
	var combo := "%sx-%s-%d" % [str(density), "touch" if touch else "mouse", int(width)]
	var root := Control.new()
	add_child(root)
	UiClipStress.configure(root, vp, density)
	var entries := _mount_control_widgets(root, vp, touch)
	await get_tree().process_frame
	for raw in entries:
		var entry: Dictionary = raw
		var widget_id := str(entry["id"])
		var screen := "clip-%s-%s" % [widget_id, combo]
		var findings: Array = entry.get("findings", [])
		if entry.has("node"):
			findings = UiClipStress.audit(screen, entry["node"] as Control)
		_collect(found, widget_id, screen, findings)
	root.queue_free()


func _mount_control_widgets(root: Control, vp: Vector2, touch: bool) -> Array:
	var out: Array = []
	var width := maxf(vp.x - 2.0 * MARGIN, 160.0)
	for hub in [true, false]:
		var card := HeadlineCard.new()
		card.name = "HeadlineCardHub" if hub else "HeadlineCardClub"
		root.add_child(card)
		card.position = Vector2(MARGIN, MARGIN)
		card.size = Vector2(width, HeadlineStrip.card_height(hub, touch))
		arrange_entry(card, _entry("hc-%s" % ("hub" if hub else "club"), hub, touch), hub, touch)
		out.append({"id": "headline_card_hub" if hub else "headline_card_club", "node": card})
	var stories := {"title": "TODAY'S HEADLINES · WORST-CASE WRAP",
		"headlines": [_entry("s1", true, true), _entry("s2", false, true),
			_entry("s3", true, false)]}
	var layout := HeadlineStrip.layout(vp, stories, 0.0, touch, true, {})
	var rects := {}
	var children := {}
	var card_key := ""
	var idx := 0
	for raw in layout.get("items", []):
		var item: Dictionary = raw
		var kind := str(item.get("kind", ""))
		var rect: Rect2 = item["rect"]
		if kind == "headline_head":
			rects["headline_head_%d" % idx] = rect
		elif kind == "headline":
			card_key = "headline_card_%d" % idx
			rects[card_key] = rect
			var c := HeadlineCard.new()
			c.name = "HeadlineStripCard%d" % idx
			root.add_child(c)
			c.position = rect.position
			c.size = rect.size
			c.show_entry(item["entry"], true, Color.WHITE, Color(0.85, 0.90, 0.95), touch)
			out.append({"id": "headline_strip_card", "node": c})
		elif kind == "headline_chip":
			var chip_key := "headline_chip_%d" % idx
			rects[chip_key] = rect
			if card_key != "":
				children[chip_key] = card_key
		if kind != "":
			idx += 1
	out.append({"id": "headline_strip", "findings": UiClipStress.audit_rects(
		"clip-headline_strip_layout", rects, vp, children)})
	var plan := [_fixture("pr-up", false), _fixture("pr-res", true)]
	var lead := LeaguePlanRows.list_lead(plan)
	var trail := LeaguePlanRows.chip_trail()
	var plan_items := LeaguePlanSheet.layout(plan, {}, 24.0, vp.x - 24.0, 72.0, touch, vp)
	for raw in plan_items:
		var item: Dictionary = raw
		if str(item.get("kind", "")) != "row":
			continue
		var rect: Rect2 = item["rect"]
		var fx: Dictionary = item["fixture"]
		if bool(item.get("compact", false)):
			var compact := PlanCompactCard.new()
			compact.name = "PlanCompact"
			root.add_child(compact)
			compact.position = rect.position
			compact.size = rect.size
			compact.set_ink("home", item["home_ink"])
			compact.set_ink("away", item["away_ink"])
			compact.show_result(fx, lead, trail, float(item["base_h"]))
			out.append({"id": "plan_compact_card", "node": compact})
		else:
			var row := PlanRow.new()
			row.name = "PlanRow"
			root.add_child(row)
			row.position = rect.position
			row.size = rect.size
			row.show_fixture(fx, fx.get("events", []), false, lead, trail)
			out.append({"id": "plan_row_result", "node": row})
	var story_pill := StoryPill.new()
	story_pill.name = "StoryPill"
	root.add_child(story_pill)
	story_pill.position = Vector2(MARGIN, MARGIN)
	story_pill.show_tag(LONG_TAG)
	out.append({"id": "story_pill", "node": story_pill})
	var story_cue := StoryCue.new()
	story_cue.name = "StoryCue"
	root.add_child(story_cue)
	story_cue.position = Vector2(MARGIN, MARGIN)
	story_cue.show_fixture({"storyline_cue": LONG_CUE,
		"storyline_cue_compact": LONG_CUE}, vp.x - 2.0 * MARGIN)
	out.append({"id": "story_cue", "node": story_cue})
	var pulse := PulseArcCard.new()
	pulse.name = "PulseArcCard"
	root.add_child(pulse)
	pulse.position = Vector2(MARGIN, MARGIN)
	pulse.show_arc(_arc(), minf(vp.x - 2.0 * MARGIN, 460.0), touch)
	out.append({"id": "pulse_arc_card", "node": pulse})
	var news_w := minf(vp.x - 2.0 * MARGIN, 360.0)
	var flat := InterestNewsCard.new()
	flat.name = "InterestNewsFlat"
	root.add_child(flat)
	flat.position = Vector2(MARGIN, MARGIN)
	flat.size = Vector2(news_w, InterestNewsGeometry.flat_height(96.0))
	flat.show_event(_news_flat())
	out.append({"id": "interest_news_flat", "node": flat})
	var saga_event := _news_saga()
	var saga := InterestNewsCard.new()
	saga.name = "InterestNewsSaga"
	root.add_child(saga)
	saga.position = Vector2(MARGIN, MARGIN)
	saga.size = Vector2(news_w, InterestNewsGeometry.measure_saga(saga_event, news_w))
	saga.show_event(saga_event)
	out.append({"id": "interest_news_saga", "node": saga})
	var row_w := vp.x - 2.0 * MARGIN
	var market := SheetRow.new()
	market.name = "MarketRow"
	root.add_child(market)
	market.position = Vector2(MARGIN, MARGIN)
	MarketBoardRows.paint(market, Rect2(Vector2.ZERO, Vector2(row_w, 48.0)), "market_row",
		{"row": {"headline": LONG_HEADLINE}, "right": LONG_RIGHT, "right_tone": "gold"})
	out.append({"id": "sheet_row_market", "node": market})
	var link := SheetRow.new()
	link.name = "LinkRow"
	root.add_child(link)
	link.position = Vector2(MARGIN, MARGIN)
	var link_item := {"narrow": true, "row": {"parent_name": LONG_CLUB,
		"feeder_name": LONG_CLUB2, "kind_label": "LOAN", "terms": LONG_RIGHT}}
	MarketBoardRows.paint(link, Rect2(Vector2.ZERO, Vector2(row_w,
		LeagueNetworksSheet._link_height(true, touch))), "link_row", link_item)
	out.append({"id": "sheet_row_link", "node": link})
	var jobs := LeagueJobsSheet.new()
	var job_items := jobs.layout(vp, _jobs_view(touch))
	jobs.settle(job_items, vp)
	var board := jobs.body_board()
	root.add_child(board)
	out.append({"id": "league_jobs_sheet", "node": board})
	var confirm := ConfirmSheet.new()
	confirm.name = "ConfirmSheet"
	root.add_child(confirm)
	confirm.open("CONFIRM THE WORST-CASE DIALOG TITLE", LONG_TEXT, "CONFIRM LONG ACTION",
		"CANCEL", vp, touch)
	out.append({"id": "confirm_sheet", "node": confirm})
	var watch := LeagueWatchConfirm.new()
	watch.name = "LeagueWatchConfirm"
	root.add_child(watch)
	var stub := ScreenStub.new()
	stub.touch = touch
	stub.vp = vp
	var sides: Array = [
		{"id": "ENG-WOL1", "abbr": "WOLVES-LONG", "watch": true},
		{"id": "ENG-BHA1", "abbr": "SEAGULLS-LONG", "watch": true}]
	var watch_fixture := {"id": "gw01-A-B", "home_abbr": "PETROCUB", "away_abbr": "VÍKINGUR"}
	watch.ask(stub, watch_fixture, sides)
	watch.press("watch:club:ENG-BHA1")
	var body_text := LeagueWatchConfirmView.body("PETROCUB v VÍKINGUR", sides,
		{"ENG-BHA1": true})
	var inner := minf(LeagueWatchConfirmView.WIDE, vp.x - 2.0 * LeagueWatchConfirmView.EDGE)
	inner -= 2.0 * LeagueWatchConfirmView.EDGE
	watch._body_label.custom_minimum_size = Vector2(inner, maxf(LeagueWatchConfirmView.BODY_H,
		LeagueWatchConfirmView.text_height(body_text, LeagueWatchConfirmView.BODY_SIZE, inner)))
	out.append({"id": "league_watch_confirm", "node": watch})
	return out


func arrange_entry(card: HeadlineCard, entry: Dictionary, hub: bool, touch: bool) -> void:
	card.show_entry(entry, hub, Color.WHITE, Color(0.85, 0.90, 0.95), touch)


func _fixture(id: String, played: bool) -> Dictionary:
	var fx := {
		"id": id, "matchday": 1, "kickoff": "2026-08-15", "kickoff_time": "20:00",
		"home_club_id": "ENG-WOL1", "away_club_id": "ENG-BHA1",
		"home_name": LONG_HOME, "away_name": LONG_AWAY,
		"home_goals": 0, "away_goals": 0, "status": "pending",
		"watched": 0, "suggested": 0,
	}
	if played:
		fx["status"] = "played"
		fx["home_goals"] = 4
		fx["away_goals"] = 4
		fx["pen_home"] = 3
		fx["pen_away"] = 4
		fx["storyline_tag"] = LONG_TAG
		fx["storyline_cue"] = LONG_CUE
		fx["storyline_cue_compact"] = LONG_CUE
		fx["events"] = [
			{"minute": 90, "club_id": "ENG-WOL1", "player_name": LONG_PLAYER,
				"assist_name": "Emmanuel Ogbonna", "kind": "goal"},
			{"minute": 90, "club_id": "ENG-BHA1", "player_name": "Jean-Pierre Dubois",
				"kind": "goal"},
		]
	return fx


func _entry(id: String, played: bool, hub: bool) -> Dictionary:
	return {
		"tag": LONG_TAG if hub else "CLUB NEWS",
		"phase": "post" if played else "pre",
		"rank": 0,
		"weight": 10.0,
		"fixture": _fixture(id, played),
		"home_name": LONG_HOME,
		"away_name": LONG_AWAY,
		"competition_short": "UEFA EUROPA CONFERENCE LEAGUE",
		"hook": LONG_HOOK,
		"facts": {},
	}


func _arc() -> Dictionary:
	return {
		"family": "hot_seat",
		"badge": "HOT SEAT · PRESSURE",
		"tone": "soft",
		"earlier": 2,
		"club_id": "ENG-WOL1",
		"club_name": LONG_CLUB,
		"competition_name": "UEFA EUROPA CONFERENCE LEAGUE",
		"manager_id": "ENG-WOL1-1",
		"manager_name": LONG_MANAGER,
		"headline": LONG_HEADLINE,
		"subline": LONG_HOOK,
		"beats": [
			{"date": "2026-08-15", "text": "Board backs the manager · review after defeat"},
			{"date": "2026-08-22", "text": "Fourth straight league defeat · pressure builds"},
		],
	}


func _news_flat() -> Dictionary:
	return {
		"id": "news-1", "saga": false, "new": true, "badge": "TRANSFER",
		"date": "2026-08-15", "club_id": "ENG-WOL1", "club_name": LONG_CLUB,
		"headline": LONG_HEADLINE, "detail": "NOISE · FEE · CONTRACT · %s" % LONG_RIGHT,
		"stage": "TALKS", "door": "player:P7",
	}


func _news_saga() -> Dictionary:
	return {
		"id": "news-2", "saga": true, "new": true, "badge": "SAGA",
		"date": "2026-08-15", "player_id": "P7", "player_name": LONG_PLAYER,
		"seller_id": "ENG-WOL1", "seller_name": LONG_CLUB,
		"buyer_id": "ENG-BHA1", "buyer_name": LONG_AWAY,
		"outcome": "VERDICT · MEDICAL PASSED", "rationale": LONG_TEXT,
		"earlier": 2, "door": "player:P7",
		"stages": [
			{"date_label": "JAN 12", "text": "Opening bid rejected by the selling club"},
			{"date_label": "JAN 19", "text": "Personal terms agreed · fee still under review"},
		],
	}


func _jobs_view(touch: bool) -> Dictionary:
	var club := EntityLabel.club("ENG-WOL1", LONG_CLUB)
	return {
		"date": "2026-08-15", "touch": touch,
		"vacancies": [{"episode": "v1", "club_id": "ENG-WOL1", "club_name": LONG_CLUB,
			"days": 42, "caretaker": LONG_MANAGER}],
		"pressure": [{"episode": "p1", "club_id": "ENG-BHA1", "club_name": LONG_AWAY,
			"manager_id": "m1", "manager_name": LONG_MANAGER, "form": "LLLLL",
			"board": "PATIENT", "band_label": "HOT SEAT", "band_tone": "danger"}],
		"shortlists": [{"episode": "s1", "club_id": "ENG-WOL1", "club_name": LONG_CLUB,
			"manager_id": "m2", "manager_name": LONG_PLAYER, "fit": 88}],
		"rumours": [{"id": "r1", "kind": "vacant", "club_id": "ENG-WOL1",
			"club_name": LONG_CLUB, "manager_id": "m3", "manager_name": LONG_MANAGER,
			"headline": LONG_HEADLINE, "brief": LONG_HOOK}],
		"moves": [{"id": "mv1", "kind": "appointed", "club_id": "ENG-BHA1",
			"club_name": LONG_AWAY, "manager_id": "m4", "manager_name": LONG_PLAYER,
			"headline": LONG_HEADLINE, "brief": LONG_HOOK}],
		"contracts": [{"id": "c1", "club_id": "ENG-WOL1", "club_name": LONG_CLUB,
			"manager_id": "m5", "manager_name": LONG_MANAGER, "until": "2027-06-30"}],
		"unemployed": [{"id": "u1", "manager_id": "m6", "manager_name": LONG_PLAYER,
			"last_club": LONG_CLUB}],
		"feed": [{"id": "f1", "kind": "news", "club_id": "ENG-WOL1", "club_name": club["name"],
			"headline": LONG_HEADLINE, "brief": LONG_HOOK}],
	}


func _run_hud_combo(found: Dictionary, density: float, touch: bool,
		width: float) -> void:
	var vp := UiClipStress.viewport_for(width)
	var combo := "%sx-%s-%d" % [str(density), "touch" if touch else "mouse", int(width)]
	var root := Control.new()
	add_child(root)
	UiClipStress.configure(root, vp, density)
	var stub: UiClipStress.HudStub = UiClipStress.hud_stub_seed(21)
	var engine = stub.engine
	var model: HudMatchContext = HudMatchContext.read_scene(stub)
	var bold := UiClipStress.bold_font()
	var med := UiClipStress.medium_font()
	var top_band := HudTopBand.new()
	var sb_cap := UiClipStress.CaptureChrome.new()
	var meta_cap := UiClipStress.CaptureChrome.new()
	var flag_cap := UiClipStress.CaptureChrome.new()
	var sb_paint := HudPaint.new(sb_cap, vp)
	var meta_paint := HudPaint.new(meta_cap, vp)
	var flag_paint := HudPaint.new(flag_cap, vp)
	var gold := Color(0.95, 0.82, 0.45)
	var ink := Color(0.92, 0.94, 0.96)
	var dim := Color(0.62, 0.66, 0.7)
	var commentary := CaptureCommentary.new(Color(0.05, 0.07, 0.09, 0.86), gold, ink, dim)
	commentary.text = LONG_TEXT
	commentary.label = "GOAL"
	commentary.minute = 120
	var dugout := HudDugout.new(gold, ink, dim)
	dugout.show()
	var dug_cap := UiClipStress.CaptureChrome.new()
	var dug_paint := HudPaint.new(dug_cap, vp)
	var canvas := HudCanvas.new()
	canvas.size = vp
	root.add_child(canvas)
	canvas.render = func() -> void:
		top_band.scoreboard(sb_paint, canvas, engine, stub, bold, med)
		top_band.meta(meta_paint, canvas, engine, model, touch, Vector2(-1.0, -1.0), bold, med)
		top_band.flags(flag_paint, canvas, model, touch, bold, "")
		commentary.draw(canvas, vp, bold, med, stub)
		dugout.draw(dug_paint, canvas, vp, bold, med, engine, touch)
	canvas.queue_redraw()
	await get_tree().process_frame
	if not canvas.drawn:
		await get_tree().process_frame
	var bar := HudLayout.scoreboard_rect(vp)
	var sb_bounds := Rect2(bar.position, Vector2(bar.size.x, bar.size.y + 34.0))
	var score := "clip-hud-score-%s" % combo
	_collect(found, "hud_top_band", score,
		UiClipStress.audit_painted(score, sb_cap.texts, sb_bounds, vp, "scoreboard"))
	var meta_screen := "clip-hud-meta-%s" % combo
	_collect(found, "hud_top_band", meta_screen,
		UiClipStress.audit_painted(meta_screen, meta_cap.texts, HudTopBand.meta_rect(), vp, "meta"))
	var flag_screen := "clip-hud-flags-%s" % combo
	_collect(found, "hud_top_band", flag_screen,
		UiClipStress.audit_painted(flag_screen, flag_cap.texts, Rect2(Vector2.ZERO, vp), vp,
			"flags"))
	var comm_screen := "clip-hud-commentary-%s" % combo
	_collect(found, "hud_commentary", comm_screen,
		UiClipStress.audit_painted(comm_screen, commentary.lines,
			HudLayout.commentary_rect(vp), vp, "commentary"))
	var dug_screen := "clip-hud-dugout-%s" % combo
	_collect(found, "hud_dugout", dug_screen,
		UiClipStress.audit_painted(dug_screen, dug_cap.texts, dugout.box, vp, "dugout"))
	root.queue_free()


func _collect(found: Dictionary, widget: String, screen: String, findings: Array) -> void:
	for raw in findings:
		var f: Dictionary = raw
		var key := "%s|%s" % [widget, str(f.get("rule", ""))]
		if not found.has(key):
			found[key] = {"count": 0, "samples": []}
		var rec: Dictionary = found[key]
		rec["count"] = int(rec["count"]) + 1
		var samples: Array = rec["samples"]
		if samples.size() < 3:
			samples.append("%s %s: %s" % [screen, str(f.get("locator", "")), str(f.get("detail", ""))])


func _assert_map(section: String, found: Dictionary, allowed: Dictionary) -> void:
	var problems: Array = []
	for key in found.keys():
		var rec: Dictionary = found[key]
		var count := int(rec["count"])
		var sample := str((rec["samples"] as Array).front())
		if not allowed.has(key):
			problems.append("UNEXPECTED %s count=%d %s" % [key, count, sample])
			continue
		var exp: Dictionary = allowed[key]
		var allowed_count := int(exp.get("count", 0))
		if int(exp.get("issue", 0)) <= 0:
			problems.append("UNLINKED %s issue=%s" % [key, str(exp.get("issue", 0))])
		if count != allowed_count:
			problems.append("DRIFT %s found=%d allowed=%d" % [key, count, allowed_count])
	for key in allowed.keys():
		if not found.has(key):
			problems.append("STALE %s allowed=%d" % [key, int((allowed[key] as Dictionary).get("count", 0))])
	assert_true(problems.is_empty(), "%s clip stress findings need review:\n%s" % [
		section, "\n".join(problems)])
