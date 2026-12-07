class_name LeagueSaveDdlJobs
extends RefCounted

const TABLES := [
	"CREATE TABLE IF NOT EXISTS manager (manager_id TEXT PRIMARY KEY, name TEXT NOT NULL, "
	+ "association TEXT NOT NULL DEFAULT '', date_of_birth TEXT NOT NULL DEFAULT '', "
	+ "reputation INTEGER NOT NULL DEFAULT 0, status TEXT NOT NULL DEFAULT 'employed', "
	+ "reactive REAL NOT NULL DEFAULT 0.5, stubborn REAL NOT NULL DEFAULT 0.5, "
	+ "risk REAL NOT NULL DEFAULT 0.5, patience REAL NOT NULL DEFAULT 0.52, "
	+ "sub_style REAL NOT NULL DEFAULT 0.5, levers TEXT NOT NULL DEFAULT '[]', "
	+ "mentality TEXT NOT NULL DEFAULT 'balanced', "
	+ "formation TEXT NOT NULL DEFAULT '4-2-3-1', "
	+ "preferred_formation TEXT NOT NULL DEFAULT '', "
	+ "second_formation TEXT NOT NULL DEFAULT '', "
	+ "formation_source TEXT NOT NULL DEFAULT '', trait TEXT NOT NULL DEFAULT '', "
	+ "generated INTEGER NOT NULL DEFAULT 0, updated_on TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS club_seat (club_id TEXT PRIMARY KEY, "
	+ "state TEXT NOT NULL DEFAULT 'seated', manager_id TEXT NOT NULL DEFAULT '', "
	+ "caretaker_id TEXT NOT NULL DEFAULT '', vacant_since TEXT NOT NULL DEFAULT '', "
	+ "appointed_on TEXT NOT NULL DEFAULT '', board_patience REAL NOT NULL DEFAULT 0.5, "
	+ "desperation INTEGER NOT NULL DEFAULT 0, cooldown_until TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS manager_contract (id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "manager_id TEXT NOT NULL, club_id TEXT NOT NULL, "
	+ "role TEXT NOT NULL DEFAULT 'permanent', wage INTEGER NOT NULL DEFAULT 0, "
	+ "started_on TEXT NOT NULL DEFAULT '', expires_on TEXT NOT NULL DEFAULT '', "
	+ "status TEXT NOT NULL DEFAULT 'active', "
	+ "UNIQUE(manager_id, club_id, started_on));",
	"CREATE TABLE IF NOT EXISTS manager_spell (id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "manager_id TEXT NOT NULL, club_id TEXT NOT NULL, "
	+ "role TEXT NOT NULL DEFAULT 'permanent', started_on TEXT NOT NULL DEFAULT '', "
	+ "ended_on TEXT NOT NULL DEFAULT '', exit_reason TEXT NOT NULL DEFAULT '', "
	+ "games INTEGER NOT NULL DEFAULT 0, won INTEGER NOT NULL DEFAULT 0, "
	+ "drawn INTEGER NOT NULL DEFAULT 0, lost INTEGER NOT NULL DEFAULT 0, "
	+ "gf INTEGER NOT NULL DEFAULT 0, ga INTEGER NOT NULL DEFAULT 0, "
	+ "points INTEGER NOT NULL DEFAULT 0, trophies INTEGER NOT NULL DEFAULT 0, "
	+ "UNIQUE(manager_id, club_id, started_on));",
	"CREATE TABLE IF NOT EXISTS manager_career (manager_id TEXT PRIMARY KEY, "
	+ "seasons INTEGER NOT NULL DEFAULT 0, games INTEGER NOT NULL DEFAULT 0, "
	+ "won INTEGER NOT NULL DEFAULT 0, drawn INTEGER NOT NULL DEFAULT 0, "
	+ "lost INTEGER NOT NULL DEFAULT 0, gf INTEGER NOT NULL DEFAULT 0, "
	+ "ga INTEGER NOT NULL DEFAULT 0, points INTEGER NOT NULL DEFAULT 0, "
	+ "trophies INTEGER NOT NULL DEFAULT 0, trophy_json TEXT NOT NULL DEFAULT '{}', "
	+ "updated_on TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS job_news (id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "season_index INTEGER NOT NULL DEFAULT 0, date TEXT NOT NULL DEFAULT '', "
	+ "kind TEXT NOT NULL, club_id TEXT NOT NULL DEFAULT '', "
	+ "manager_id TEXT NOT NULL DEFAULT '', from_club_id TEXT NOT NULL DEFAULT '', "
	+ "detail TEXT NOT NULL DEFAULT '', dedupe_key TEXT NOT NULL DEFAULT '', "
	+ "UNIQUE (dedupe_key));",
	"CREATE TABLE IF NOT EXISTS job_search (club_id TEXT PRIMARY KEY, "
	+ "started_on TEXT NOT NULL DEFAULT '', desperation INTEGER NOT NULL DEFAULT 0, "
	+ "state TEXT NOT NULL DEFAULT 'searching', updated_on TEXT NOT NULL DEFAULT '');",
	"CREATE TABLE IF NOT EXISTS job_shortlist (club_id TEXT NOT NULL, "
	+ "manager_id TEXT NOT NULL, rank INTEGER NOT NULL DEFAULT 0, "
	+ "fit REAL NOT NULL DEFAULT 0, state TEXT NOT NULL DEFAULT 'listed', "
	+ "updated_on TEXT NOT NULL DEFAULT '', PRIMARY KEY (club_id, manager_id));",
	"CREATE TABLE IF NOT EXISTS job_episode (id TEXT PRIMARY KEY, "
	+ "club_id TEXT NOT NULL DEFAULT '', manager_id TEXT NOT NULL DEFAULT '', "
	+ "kind TEXT NOT NULL, state TEXT NOT NULL DEFAULT '', "
	+ "reason TEXT NOT NULL DEFAULT '', date TEXT NOT NULL DEFAULT '', "
	+ "terms TEXT NOT NULL DEFAULT '{}', timeline TEXT NOT NULL DEFAULT '[]');",
	"CREATE TABLE IF NOT EXISTS job_block (club_id TEXT NOT NULL, "
	+ "manager_id TEXT NOT NULL, date TEXT NOT NULL DEFAULT '', "
	+ "PRIMARY KEY (club_id, manager_id));",
	"CREATE TABLE IF NOT EXISTS job_fixture_stat (fixture_id TEXT NOT NULL, "
	+ "club_id TEXT NOT NULL, manager_id TEXT NOT NULL, "
	+ "season_index INTEGER NOT NULL DEFAULT 0, date TEXT NOT NULL DEFAULT '', "
	+ "result TEXT NOT NULL DEFAULT '', gf INTEGER NOT NULL DEFAULT 0, "
	+ "ga INTEGER NOT NULL DEFAULT 0, points INTEGER NOT NULL DEFAULT 0, "
	+ "PRIMARY KEY (fixture_id, club_id, season_index));",
	"CREATE TABLE IF NOT EXISTS job_trophy (id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "manager_id TEXT NOT NULL, club_id TEXT NOT NULL, competition_id TEXT NOT NULL, "
	+ "season_index INTEGER NOT NULL DEFAULT 0, date TEXT NOT NULL DEFAULT '', "
	+ "UNIQUE(manager_id, competition_id, season_index));",
]

const INDEXES := [
	"CREATE INDEX IF NOT EXISTS manager_status_idx ON manager (status, reputation);",
	"CREATE INDEX IF NOT EXISTS club_seat_state_idx ON club_seat (state);",
	"CREATE INDEX IF NOT EXISTS manager_contract_club_idx ON manager_contract (club_id, status);",
	"CREATE INDEX IF NOT EXISTS manager_spell_manager_idx ON manager_spell (manager_id, started_on);",
	"CREATE INDEX IF NOT EXISTS job_news_season_idx ON job_news (season_index, id);",
	"CREATE INDEX IF NOT EXISTS job_trophy_manager_idx ON job_trophy (manager_id, season_index);",
	"CREATE INDEX IF NOT EXISTS job_fixture_stat_manager_idx "
	+ "ON job_fixture_stat (manager_id, season_index);",
]
