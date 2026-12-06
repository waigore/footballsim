class_name LeagueRulesTemplates
extends RefCounted


const TEMPLATES := {
	"PL": {
		"win_points": 3, "draw_points": 1, "relegation_places": 3,
		"ucl_places": 4, "uel_places": 1, "uecl_places": 1, "matchdays": 38, "clubs": 20,
		"promotion_places": 0, "promotion_playoff_places": 0, "relegation_playoff_places": 0,
		"promotion_skip_gap": 0, "playout_places": 0,
		"season_start": "2026-08-15", "season_end": "2027-05-23",
		"weekend_bias": 0.85, "midweek_matchdays": 5,
		"calendar_mode": "generated",
		"playoff_format": "",
	},
	"LL": {
		"win_points": 3, "draw_points": 1, "relegation_places": 3,
		"ucl_places": 4, "uel_places": 1, "uecl_places": 1, "matchdays": 38, "clubs": 20,
		"promotion_places": 0, "promotion_playoff_places": 0, "relegation_playoff_places": 0,
		"promotion_skip_gap": 0, "playout_places": 0,
		"season_start": "2026-08-15", "season_end": "2027-05-23",
		"weekend_bias": 0.88, "midweek_matchdays": 4,
		"calendar_mode": "generated",
		"playoff_format": "",
	},
	"LL2": {
		"win_points": 3, "draw_points": 1, "clubs": 22,
		"promotion_places": 2, "promotion_playoff_places": 4,
		"relegation_places": 4, "relegation_playoff_places": 0, "playout_places": 0,
		"promotion_skip_gap": 0,
		"ucl_places": 0, "uel_places": 0, "uecl_places": 0, "matchdays": 42,
		"season_start": "2026-08-14", "season_end": "2027-06-06",
		"weekend_bias": 0.85, "midweek_matchdays": 6,
		"calendar_mode": "generated",
		"playoff_format": "segunda_four_two_leg",
	},
	"BL": {
		"win_points": 3, "draw_points": 1, "clubs": 18,
		"relegation_places": 2, "relegation_playoff_places": 1,
		"promotion_skip_gap": 0, "playout_places": 0,
		"ucl_places": 4, "uel_places": 1, "uecl_places": 1, "matchdays": 34,
		"season_start": "2026-08-28", "season_end": "2027-05-22",
		"weekend_bias": 0.88, "midweek_matchdays": 4,
		"calendar_mode": "generated",
		"playoff_format": "",
	},
	"BL2": {
		"win_points": 3, "draw_points": 1, "clubs": 18,
		"promotion_places": 2, "promotion_playoff_places": 1,
		"relegation_places": 2, "relegation_playoff_places": 1,
		"promotion_skip_gap": 0, "playout_places": 0,
		"ucl_places": 0, "uel_places": 0, "uecl_places": 0, "matchdays": 34,
		"season_start": "2026-08-07", "season_end": "2027-05-23",
		"weekend_bias": 0.88, "midweek_matchdays": 4,
		"calendar_mode": "generated",
		"playoff_format": "",
	},
	"SA": {
		"win_points": 3, "draw_points": 1, "clubs": 20,
		"relegation_places": 3, "relegation_playoff_places": 0, "playout_places": 0,
		"ucl_places": 4, "uel_places": 1, "uecl_places": 1, "matchdays": 38,
		"promotion_places": 0, "promotion_playoff_places": 0, "promotion_skip_gap": 0,
		"season_start": "2026-08-22", "season_end": "2027-05-23",
		"weekend_bias": 0.88, "midweek_matchdays": 5,
		"calendar_mode": "generated",
		"playoff_format": "",
	},
	"SB": {
		"win_points": 3, "draw_points": 1, "clubs": 20,
		"promotion_places": 2, "promotion_playoff_places": 6, "promotion_skip_gap": 14,
		"relegation_places": 3, "relegation_playoff_places": 0, "playout_places": 2,
		"ucl_places": 0, "uel_places": 0, "uecl_places": 0, "matchdays": 38,
		"season_start": "2026-08-22", "season_end": "2027-05-09",
		"weekend_bias": 0.85, "midweek_matchdays": 6,
		"calendar_mode": "generated",
		"playoff_format": "serie_b_six",
	},
	"CH": {
		"win_points": 3, "draw_points": 1, "clubs": 24, "matchdays": 46,
		"promotion_places": 2, "promotion_playoff_places": 6,
		"relegation_places": 3, "relegation_playoff_places": 0,
		"promotion_skip_gap": 0, "playout_places": 0,
		"ucl_places": 0, "uel_places": 0, "uecl_places": 0,
		"season_start": "2026-08-07", "season_end": "2027-05-10",
		"weekend_bias": 0.85, "midweek_matchdays": 8,
		"calendar_mode": "generated",
		"playoff_format": "six_two_leg",
	},
	"L1": {
		"win_points": 3, "draw_points": 1, "clubs": 24, "matchdays": 46,
		"promotion_places": 2, "promotion_playoff_places": 4,
		"relegation_places": 4, "relegation_playoff_places": 0,
		"promotion_skip_gap": 0, "playout_places": 0,
		"ucl_places": 0, "uel_places": 0, "uecl_places": 0,
		"season_start": "2026-08-07", "season_end": "2027-05-10",
		"weekend_bias": 0.85, "midweek_matchdays": 8,
		"calendar_mode": "generated",
		"playoff_format": "four_two_leg",
	},
	"L2": {
		"win_points": 3, "draw_points": 1, "clubs": 24, "matchdays": 46,
		"promotion_places": 3, "promotion_playoff_places": 4,
		"relegation_places": 2, "relegation_playoff_places": 0,
		"promotion_skip_gap": 0, "playout_places": 0,
		"ucl_places": 0, "uel_places": 0, "uecl_places": 0,
		"season_start": "2026-08-07", "season_end": "2027-05-10",
		"weekend_bias": 0.85, "midweek_matchdays": 8,
		"calendar_mode": "generated",
		"playoff_format": "four_two_leg",
	},
	"NL": {
		"win_points": 3, "draw_points": 1, "clubs": 24, "matchdays": 46,
		"promotion_places": 1, "promotion_playoff_places": 6,
		"relegation_places": 4, "relegation_playoff_places": 0,
		"promotion_skip_gap": 0, "playout_places": 0,
		"ucl_places": 0, "uel_places": 0, "uecl_places": 0,
		"season_start": "2026-08-08", "season_end": "2027-05-02",
		"weekend_bias": 0.85, "midweek_matchdays": 8,
		"calendar_mode": "generated",
		"playoff_format": "six_one_leg",
	},
	"ER": {
		"win_points": 3, "draw_points": 1, "clubs": 18, "matchdays": 34,
		"relegation_places": 2, "relegation_playoff_places": 1,
		"promotion_places": 0, "promotion_playoff_places": 0,
		"promotion_skip_gap": 0, "playout_places": 0,
		"ucl_places": 3, "uel_places": 1, "uecl_places": 0,
		"europe_playoff_places": 4, "floor_places": 0, "period_rounds": "",
		"season_start": "2026-08-08", "season_end": "2027-05-16",
		"weekend_bias": 0.88, "midweek_matchdays": 5,
		"calendar_mode": "generated",
		"playoff_format": "",
	},
	"ED": {
		"win_points": 3, "draw_points": 1, "clubs": 20, "matchdays": 38,
		"promotion_places": 2, "promotion_playoff_places": 6,
		"relegation_places": 0, "relegation_playoff_places": 0,
		"promotion_skip_gap": 0, "playout_places": 0,
		"ucl_places": 0, "uel_places": 0, "uecl_places": 0,
		"europe_playoff_places": 0, "floor_places": 2,
		"period_rounds": "1-9,10-19,20-28,29-38",
		"season_start": "2026-08-07", "season_end": "2027-05-23",
		"weekend_bias": 0.85, "midweek_matchdays": 6,
		"calendar_mode": "generated",
		"playoff_format": "dutch_nacompetitie",
	},
	"FL": {
		"win_points": 3, "draw_points": 1, "clubs": 18, "matchdays": 34,
		"relegation_places": 2, "relegation_playoff_places": 1,
		"promotion_places": 0, "promotion_playoff_places": 0,
		"promotion_skip_gap": 0, "playout_places": 0,
		"ucl_places": 4, "uel_places": 1, "uecl_places": 1,
		"europe_playoff_places": 0, "floor_places": 0, "period_rounds": "",
		"season_start": "2026-08-15", "season_end": "2027-05-23",
		"weekend_bias": 0.9, "midweek_matchdays": 0,
		"calendar_mode": "generated",
		"playoff_format": "",
	},
	"FL2": {
		"win_points": 3, "draw_points": 1, "clubs": 18, "matchdays": 34,
		"relegation_places": 0, "relegation_playoff_places": 0,
		"promotion_places": 2, "promotion_playoff_places": 3,
		"promotion_skip_gap": 0, "playout_places": 0,
		"ucl_places": 0, "uel_places": 0, "uecl_places": 0,
		"europe_playoff_places": 0, "floor_places": 2, "period_rounds": "",
		"season_start": "2026-08-08", "season_end": "2027-05-17",
		"weekend_bias": 0.85, "midweek_matchdays": 6,
		"calendar_mode": "generated",
		"playoff_format": "french_ligue2_ladder",
	},
	"BSA": {
		"win_points": 3, "draw_points": 1, "clubs": 20, "matchdays": 38,
		"relegation_places": 4, "wins_before_gd": true,
		"promotion_places": 0, "promotion_playoff_places": 0,
		"relegation_playoff_places": 0, "promotion_skip_gap": 0, "playout_places": 0,
		"ucl_places": 0, "uel_places": 0, "uecl_places": 0,
		"season_start": "2026-01-28", "season_end": "2026-12-06",
		"weekend_bias": 0.85, "midweek_matchdays": 6,
		"calendar_mode": "generated",
		"playoff_format": "",
	},
	"BSB": {
		"win_points": 3, "draw_points": 1, "clubs": 20, "matchdays": 38,
		"promotion_places": 4, "relegation_places": 4, "wins_before_gd": true,
		"promotion_playoff_places": 0, "relegation_playoff_places": 0,
		"promotion_skip_gap": 0, "playout_places": 0,
		"ucl_places": 0, "uel_places": 0, "uecl_places": 0,
		"season_start": "2026-01-28", "season_end": "2026-12-06",
		"weekend_bias": 0.85, "midweek_matchdays": 6,
		"calendar_mode": "generated",
		"playoff_format": "",
	},
	"APD": {
		"win_points": 3, "draw_points": 1, "clubs": 30, "matchdays": 16,
		"relegation_places": 2, "playoff_format": "argentina_apd",
		"zones": 2, "zone_size": 15, "annual_matchdays": 32, "promedio_years": 3,
		"promotion_places": 0, "promotion_playoff_places": 0,
		"relegation_playoff_places": 0, "promotion_skip_gap": 0, "playout_places": 0,
		"ucl_places": 0, "uel_places": 0, "uecl_places": 0,
		"season_start": "2026-01-25", "season_end": "2026-12-13",
		"weekend_bias": 0.85, "midweek_matchdays": 6,
		"calendar_mode": "generated",
	},
	"APN": {
		"win_points": 3, "draw_points": 1, "clubs": 36, "matchdays": 34,
		"promotion_places": 2, "relegation_places": 4, "playoff_format": "argentina_apn",
		"zones": 2, "zone_size": 18,
		"promotion_playoff_places": 0, "relegation_playoff_places": 0,
		"promotion_skip_gap": 0, "playout_places": 0,
		"ucl_places": 0, "uel_places": 0, "uecl_places": 0,
		"season_start": "2026-01-25", "season_end": "2026-11-22",
		"weekend_bias": 0.85, "midweek_matchdays": 6,
		"calendar_mode": "generated",
	},
}


const DEFAULTS := TEMPLATES["PL"]

const CALENDAR_MODES := ["real", "generated"]


static func defaults(calendar_mode: String = "generated", _advance_mode: String = "",
		competition_id: String = "PL") -> Dictionary:
	var out: Dictionary = template(competition_id).duplicate(true)
	out["calendar_mode"] = calendar_mode if CALENDAR_MODES.has(calendar_mode) else "generated"
	return out


static func template(competition_id: String) -> Dictionary:
	var row: Dictionary = TEMPLATES.get(competition_id, DEFAULTS)
	return row.duplicate(true)


static func template_from(competition_id: String, stored: Dictionary) -> Dictionary:
	var out := template(competition_id)
	for key in stored.keys():
		out[key] = stored[key]
	return out
