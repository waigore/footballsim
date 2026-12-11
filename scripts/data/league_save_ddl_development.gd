class_name LeagueSaveDdlDevelopment
extends RefCounted


const TABLES := [
	"CREATE TABLE IF NOT EXISTS club_academy (club_id TEXT PRIMARY KEY, "
	+ "facilities INTEGER NOT NULL DEFAULT 3, coaching INTEGER NOT NULL DEFAULT 3, "
	+ "mentoring INTEGER NOT NULL DEFAULT 3);",
	"CREATE TABLE IF NOT EXISTS player_development (player_id TEXT PRIMARY KEY, "
	+ "potential INTEGER NOT NULL, peak_age REAL NOT NULL, curve_seed INTEGER NOT NULL, "
	+ "dob_fallback TEXT NOT NULL DEFAULT '', base_ovr INTEGER NOT NULL, "
	+ "sub_exact TEXT NOT NULL DEFAULT '{}', sub_ceiling TEXT NOT NULL DEFAULT '{}', "
	+ "sub_floor TEXT NOT NULL DEFAULT '{}', last_tick_month TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS player_development_history (player_id TEXT NOT NULL, "
	+ "month_key TEXT NOT NULL, age_years REAL NOT NULL, ovr INTEGER NOT NULL, "
	+ "PRIMARY KEY (player_id, month_key));",
]

const INDEXES := [
	"CREATE INDEX IF NOT EXISTS player_development_history_month_idx "
	+ "ON player_development_history (month_key);",
]

const ROSTER_INDEX := ("CREATE INDEX IF NOT EXISTS player_club_roster_idx "
	+ "ON player (club_id, roster);")
