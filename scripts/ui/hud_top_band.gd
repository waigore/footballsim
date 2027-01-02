class_name HudTopBand
extends RefCounted


const SCOREBOARD_FLAG_H := 20.0
const SCOREBOARD_FLAG_GAP := 6.0
const SCOREBOARD_FLAG_MIN_H := 12.0
const SCOREBOARD_ABBR_ROLE := &"headline"
const SCOREBOARD_SCORE_ROLE := &"hero"
const SCOREBOARD_CLOCK_ROLE := &"subhead"
const SCOREBOARD_HALF_ROLE := &"caption"

var _country_memo := {}


func scoreboard(p: HudPaint, c: CanvasItem, engine, game, f_bold: Font, f_med: Font) -> void:
	var bar := HudLayout.scoreboard_rect(p.vp)
	var x := bar.position.x
	var y := bar.position.y
	var w := bar.size.x
	var h := bar.size.y
	var cxm: float = x + w * 0.5
	var parts := HudLayout.scoreboard_stack()
	var body: float = float(parts["clock"]) + float(parts["score"]) + float(parts["half"]) + 2.0
	var top: float = (h - body) * 0.5
	var clock_y: float = y + top + HudLayout.px(&"subhead")
	var score_y: float = y + top + float(parts["clock"]) + 1.0 + HudLayout.px(&"hero")
	var half_y: float = y + top + float(parts["clock"]) + 1.0 + float(parts["score"]) + 1.0 \
		+ HudLayout.px(&"caption")
	var abbr_y: float = y + top + HudLayout.px(&"headline")
	var club_y: float = abbr_y + HudLayout.descent(&"headline") + 2.0 + HudLayout.px(&"label")
	p.panel(c, Color(0, 0, 0, 0.30), Rect2(x + 4, y + 6, w, h), 14, Color(0, 0, 0, 0))
	p.panel(c, UiChrome.C_PANEL, bar, 14, Color(1, 1, 1, 0.10))

	c.draw_rect(Rect2(x + 2, y + 2, 5, h - 4), engine.teams[0]["data"]["color"])
	c.draw_rect(Rect2(x + w - 7, y + 2, 5, h - 4), engine.teams[1]["data"]["color"])

	_badge(p, c, engine, Rect2(x + 22, y + 19, 48, 48), 0, f_bold)

	p.text(c, Vector2(x + 82, abbr_y), engine.teams[0]["data"]["abbr"], SCOREBOARD_ABBR_ROLE,
		LeagueInterestMark.ink(p.followed, str(engine.teams[0]["id"])), f_bold)
	p.text(c, Vector2(x + 82, club_y), engine.teams[0]["data"]["name"].to_upper(), &"label", UiChrome.C_DIM, f_med)

	p.add_button("team_0", Rect2(x + 14, y + 14, 190, 58), "HOME CLUB", "CLUB")

	_badge(p, c, engine, Rect2(x + w - 70, y + 19, 48, 48), 1, f_bold)
	p.text_r(c, x + w - 82, abbr_y, engine.teams[1]["data"]["abbr"], SCOREBOARD_ABBR_ROLE,
		LeagueInterestMark.ink(p.followed, str(engine.teams[1]["id"])), f_bold)
	p.text_r(c, x + w - 82, club_y, engine.teams[1]["data"]["name"].to_upper(), &"label", UiChrome.C_DIM, f_med)
	p.add_button("team_1", Rect2(x + w - 204, y + 14, 190, 58), "AWAY CLUB", "CLUB")

	p.text_c(c, cxm, score_y, "%d  –  %d" % [engine.score[0], engine.score[1]], SCOREBOARD_SCORE_ROLE, UiChrome.C_TEXT, f_bold)

	p.text_c(c, cxm, clock_y, engine.display_clock(), SCOREBOARD_CLOCK_ROLE, UiChrome.C_GOLD, f_bold)
	var half_txt := "1ST HALF"
	match engine.half:
		2:
			half_txt = "2ND HALF"
		3:
			half_txt = "EXTRA TIME"
		4:
			half_txt = "EXTRA TIME 2"
	if engine.phase == "half_time":
		half_txt = "HALF TIME"
	elif engine.phase == "full_time":
		half_txt = "FULL TIME"
		if bool(engine.abandoned):
			half_txt = "ABANDONED"
	elif engine.phase == "et_break":
		half_txt = "EXTRA TIME"
	elif engine.phase == "shootout":
		half_txt = "PENALTIES"
	p.text_c(c, cxm, half_y, half_txt, SCOREBOARD_HALF_ROLE, UiChrome.C_DIM, f_med)
	for slot in scoreboard_flags(engine, bar, half_txt, f_bold, f_med):
		var tex: Texture2D = slot["tex"]
		var flag_rect: Rect2 = slot["rect"]
		c.draw_texture_rect(tex, flag_rect, false)
	_possession(p, c, engine, Rect2(x + 18, y + h + 8, w - 36, 5), y + h, f_bold)


func scoreboard_flags(engine: MatchEngine, bar: Rect2, half_txt: String, f_bold: Font,
		f_med: Font) -> Array:
	var cxm := bar.position.x + bar.size.x * 0.5
	var abbr0 := str(engine.teams[0]["data"]["abbr"])
	var abbr1 := str(engine.teams[1]["data"]["abbr"])
	var home_inner := bar.position.x + 82.0 + _text_width(abbr0, f_bold, SCOREBOARD_ABBR_ROLE)
	var away_inner := bar.position.x + bar.size.x - 82.0 - _text_width(abbr1, f_bold,
		SCOREBOARD_ABBR_ROLE)
	var score_half := _score_half(engine, half_txt, f_bold, f_med)
	var home_room := cxm - score_half - home_inner
	var away_room := away_inner - cxm - score_half
	var flag_h := minf(SCOREBOARD_FLAG_H, (minf(home_room, away_room)
		- 2.0 * SCOREBOARD_FLAG_GAP) * 0.75)
	if flag_h < SCOREBOARD_FLAG_MIN_H:
		return []
	var box := EntityLabel.flag_box(flag_h)
	var top := bar.position.y + 33.0 - box.y * 0.5
	var out: Array = []
	var home := EntityLabel.flag(_club_country(engine, 0))
	if home != null:
		out.append({"t": 0, "tex": home,
			"rect": Rect2(home_inner + SCOREBOARD_FLAG_GAP, top, box.x, box.y)})
	var away := EntityLabel.flag(_club_country(engine, 1))
	if away != null:
		out.append({"t": 1, "tex": away,
			"rect": Rect2(away_inner - SCOREBOARD_FLAG_GAP - box.x, top, box.x, box.y)})
	return out


func _score_half(engine: MatchEngine, half_txt: String, f_bold: Font, f_med: Font) -> float:
	var score_txt := "%d  –  %d" % [engine.score[0], engine.score[1]]
	return maxf(
		_text_width(score_txt, f_bold, SCOREBOARD_SCORE_ROLE) * 0.5,
		maxf(_text_width(engine.display_clock(), f_bold, SCOREBOARD_CLOCK_ROLE) * 0.5,
			_text_width(half_txt, f_med, SCOREBOARD_HALF_ROLE) * 0.5))


func _club_country(engine: MatchEngine, t: int) -> String:
	var data: Dictionary = engine.teams[t].get("data", {})
	var country := str(data.get("country", ""))
	if country != "":
		return country
	var club_id := str(engine.teams[t].get("id", ""))
	if club_id == "":
		return ""
	if _country_memo.has(club_id):
		return str(_country_memo[club_id])
	var found := EntityLabel.club_country(club_id)
	_country_memo[club_id] = found
	return found


static func _text_width(s: String, font: Font, size: Variant) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiTypography.resolve(size, &"hud")).x


func _possession(p: HudPaint, c: CanvasItem, engine, bar_r: Rect2, panel_bottom: float, f_bold: Font) -> void:
	var pos: Vector2 = engine.possession_pct()
	pos.y = 100.0 - pos.x
	c.draw_rect(bar_r, Color(1, 1, 1, 0.08))
	var split: float = bar_r.size.x * pos.x / 100.0
	c.draw_rect(Rect2(bar_r.position, Vector2(split, bar_r.size.y)), engine.kit_color(0))
	c.draw_rect(Rect2(bar_r.position + Vector2(split, 0), Vector2(bar_r.size.x - split, bar_r.size.y)), engine.kit_color(1))
	var pct_a := int(round(pos.x))
	var pct_y: float = panel_bottom + maxf(26.0,
		HudLayout.px(&"label") + HudLayout.descent(&"label") + 6.0)
	p.text(c, Vector2(bar_r.position.x, pct_y), "%d%%" % pct_a, &"label", UiChrome.C_DIM, f_bold)
	p.text_r(c, bar_r.position.x + bar_r.size.x, pct_y, "%d%%" % (100 - pct_a), &"label", UiChrome.C_DIM, f_bold)


func flags(p: HudPaint, c: CanvasItem, model: HudMatchContext, touch: bool, f_bold: Font, phase: String = "") -> void:
	if chip_shown(model.mode, model.fast, model.paused, model.match_time, phase):
		var chip := HudLayout.sim_chip_rect(p.vp, touch)
		var pulse := 0.55 + 0.25 * sin(Time.get_ticks_msec() * 0.006)
		var chip_px: float = HudLayout.px(&"label")
		p.panel(c, Color(0.03, 0.05, 0.06, 0.82), chip, 6, Color(1, 1, 1, 0.10))
		p.text_c(c, p.vp.x * 0.5, chip.position.y + chip.size.y * 0.5 + chip_px * 0.36, sim_chip_label(model.mode), &"label", Color(0.62, 0.82, 0.86, pulse), f_bold)
	if model.replay_banner > 0.0:
		var ry: float = HudLayout.scoreboard_rect(p.vp).end.y + 34
		var rw := 126.0
		var rh: float = maxf(24.0, HudLayout.px(&"meta") + 6.0)
		var rxp := p.vp.x * 0.5 - rw * 0.5
		p.panel(c, Color(0.12, 0.09, 0.03, 0.95), Rect2(rxp, ry, rw, rh), 6, Color(0.96, 0.78, 0.30, 0.35))
		p.text_c(c, p.vp.x * 0.5, ry + rh * 0.5 + HudLayout.px(&"meta") * 0.36, "◀  REPLAY", &"meta", UiChrome.C_GOLD, f_bold)


static func sim_chip_label(mode: String) -> String:
	return "SIMULATING  ·  NEXT GOAL" if mode == "goals" else "SIMULATING  ·  NEXT CHANCE"


static func chip_shown(mode: String, fast: bool, paused: bool, match_time: float, phase: String) -> bool:
	if phase == "full_time" or paused or match_time <= 9.0:
		return false
	return mode != "full" and fast

func _badge(p: HudPaint, c: CanvasItem, engine, r: Rect2, t: int, f_bold: Font) -> void:
	var d: Dictionary = engine.teams[t]["data"]
	var face: Color = d["color"].lightened(0.10)
	p.panel(c, face, r, 10, Color(1, 1, 1, 0.14))
	var code: String = d["abbr"]
	var code_px: float = HudLayout.px(&"subhead")
	var w: float = f_bold.get_string_size(code, HORIZONTAL_ALIGNMENT_LEFT, -1, int(code_px)).x
	var col: Color = Kits.ink(face)
	p.text(c, Vector2(r.position.x + r.size.x * 0.5 - w * 0.5,
		r.position.y + r.size.y * 0.5 + code_px * 0.36), code, &"subhead", col, f_bold)


const META_W := 286.0
const META_H := 96.0
const META_MARGIN := 24.0
const META_BRAND_ROLE := &"body"
const META_VENUE_ROLE := &"body"


static func _meta_metrics() -> Dictionary:
	var brand_base: float = 4.0 + HudLayout.px(&"body")
	var venue_base: float = brand_base + HudLayout.descent(&"body") + 2.0 + HudLayout.px(&"body")
	var attr_base: float = venue_base + HudLayout.descent(&"body") + 2.0 + HudLayout.px(&"caption")
	var ref_base: float = attr_base + HudLayout.descent(&"caption") + 2.0 + HudLayout.px(&"caption")
	var btn_y: float = ref_base + HudLayout.descent(&"caption") + 4.0
	var btn_h: float = maxf(20.0, HudLayout.px(&"label") + HudLayout.descent(&"label") + 6.0)
	var h: float = maxf(META_H, ceilf(btn_y + btn_h + 4.0))
	return {"brand": brand_base, "venue": venue_base, "attr": attr_base, "ref": ref_base,
		"btn_y": btn_y, "btn_h": btn_h, "h": h}


static func meta_rect() -> Rect2:
	return Rect2(META_MARGIN, META_MARGIN, META_W, float(_meta_metrics()["h"]))


func meta(p: HudPaint, c: CanvasItem, engine: MatchEngine, model: HudMatchContext, touch: bool, mouse: Vector2, f_bold: Font, f_med: Font) -> void:
	if touch or p.compact():
		return
	var card := meta_rect()
	var m := _meta_metrics()
	var x: float = card.position.x
	var y: float = card.position.y
	p.panel(c, UiChrome.C_PANEL, card, 10, Color(1, 1, 1, 0.07))
	c.draw_rect(Rect2(x + 1, y + 12, 3, 30), UiChrome.C_GOLD)
	var home: Dictionary = engine.teams[0]["data"]
	var venue: String = engine.venue().to_upper()
	var city: String = engine.venue_city().to_upper()
	p.wordmark(c, Vector2(x + 14, y + float(m["brand"])), META_BRAND_ROLE, f_bold)
	p.text(c, Vector2(x + 14, y + float(m["venue"])), "%s  ·  %s" % [venue, city], META_VENUE_ROLE, UiChrome.C_TEXT, f_bold)
	p.text(c, Vector2(x + 14, y + float(m["attr"])), "%s  ·  ATT. %s" % [billing_line(model.billing, engine), thousands(int(home.get("capacity", 0)))], &"caption", UiChrome.C_DIM, f_med)
	p.text(c, Vector2(x + 14, y + float(m["ref"])), "REFEREE", &"caption", UiChrome.C_DIM, f_bold)
	var ref_px: int = UiTypography.hud_size(&"caption")
	var ref_w: float = f_bold.get_string_size("REFEREE", HORIZONTAL_ALIGNMENT_LEFT, -1, ref_px).x
	p.text(c, Vector2(x + 14.0 + ref_w + 8.0, y + float(m["ref"])), engine.referee_name, &"caption", UiChrome.C_TEXT, f_bold)
	var btn := Rect2(x + 12, y + float(m["btn_y"]), 262, float(m["btn_h"]))
	var dead: bool = model.billing is MatchBilling \
		and not (model.billing as MatchBilling).friendly
	var hovered := not dead and btn.has_point(mouse)
	var fill: Color = UiChrome.C_PANEL_LIGHT if hovered else Color(0.05, 0.07, 0.09, 0.92)
	if dead:
		fill = Color(0.03, 0.045, 0.055, 0.72)
	p.panel(c, fill, btn, 5, Color(1, 1, 1, 0.12 if hovered else 0.05))
	var ink: Color = UiChrome.C_TEXT if hovered else Color(0.85, 0.90, 0.92)
	if dead:
		ink = Color(UiChrome.C_DIM.r, UiChrome.C_DIM.g, UiChrome.C_DIM.b, 0.55)
	var cap_y: float = btn.position.y + btn.size.y * 0.5 + HudLayout.px(&"label") * 0.36
	p.text(c, Vector2(btn.position.x + 10.0, cap_y), "CHANGE TEAMS", &"label", ink, f_bold)
	if not dead:
		p.text_r(c, btn.end.x - 10.0, cap_y, "T", &"caption", UiChrome.C_DIM, f_med)
		p.add_button("teams", btn, "CHANGE TEAMS", "T")


static func billing_name(binding: Variant, engine: MatchEngine) -> String:
	if binding is MatchBilling:
		return (binding as MatchBilling).chrome_name()
	var home: Dictionary = engine.teams[0]["data"]
	return str(home.get("competition_short", MatchBilling.FRIENDLY))


static func billing_line(binding: Variant, engine: MatchEngine) -> String:
	if not (binding is MatchBilling):
		return billing_name(binding, engine)
	var round := (binding as MatchBilling).round_label()
	var name := (binding as MatchBilling).chrome_name()
	return name if round == "" else "%s  ·  %s" % [name, round]

static func thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return out
