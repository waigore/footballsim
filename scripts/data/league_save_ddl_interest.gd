class_name LeagueSaveDdlInterest
extends RefCounted


const TABLES := [
	"CREATE TABLE IF NOT EXISTS player_interest (player_id TEXT PRIMARY KEY);",
	"CREATE TABLE IF NOT EXISTS player_interest_update (id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "player_id TEXT NOT NULL, player_name TEXT NOT NULL, "
	+ "last_club_name TEXT NOT NULL DEFAULT '', age INTEGER NOT NULL DEFAULT 0, "
	+ "season_label TEXT NOT NULL DEFAULT '', reason TEXT NOT NULL DEFAULT 'retired');",
	"CREATE TABLE IF NOT EXISTS player_form (player_id TEXT NOT NULL, "
	+ "fixture_id TEXT NOT NULL, kickoff TEXT NOT NULL, "
	+ "season_index INTEGER NOT NULL DEFAULT 0, rating REAL NOT NULL, "
	+ "goals INTEGER NOT NULL DEFAULT 0, assists INTEGER NOT NULL DEFAULT 0, "
	+ "yellow INTEGER NOT NULL DEFAULT 0, red INTEGER NOT NULL DEFAULT 0, "
	+ "own_goal INTEGER NOT NULL DEFAULT 0, result TEXT NOT NULL DEFAULT '', "
	+ "PRIMARY KEY (player_id, fixture_id));",
]

const INDEXES := [
	"CREATE INDEX IF NOT EXISTS player_form_recent_idx "
	+ "ON player_form (player_id, kickoff DESC, fixture_id DESC);",
]
