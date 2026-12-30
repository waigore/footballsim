class_name LeagueSaveDdlNews
extends RefCounted

const TABLES := [
	"CREATE TABLE IF NOT EXISTS news_article ("
	+ "id INTEGER PRIMARY KEY AUTOINCREMENT, "
	+ "season_index INTEGER NOT NULL DEFAULT 0, "
	+ "date TEXT NOT NULL DEFAULT '', "
	+ "category TEXT NOT NULL DEFAULT '', "
	+ "kind TEXT NOT NULL DEFAULT '', "
	+ "saga_key TEXT NOT NULL DEFAULT '', "
	+ "ref_kind TEXT NOT NULL DEFAULT '', "
	+ "ref_id TEXT NOT NULL DEFAULT '', "
	+ "importance INTEGER NOT NULL DEFAULT 0, "
	+ "seed INTEGER NOT NULL DEFAULT 0, "
	+ "facts_json TEXT NOT NULL DEFAULT '{}', "
	+ "visual_kind TEXT NOT NULL DEFAULT '', "
	+ "viewed INTEGER NOT NULL DEFAULT 0, "
	+ "dedupe_key TEXT NOT NULL DEFAULT '', "
	+ "UNIQUE (dedupe_key));",
	"CREATE TABLE IF NOT EXISTS news_article_entity ("
	+ "article_id INTEGER NOT NULL, "
	+ "entity_kind TEXT NOT NULL DEFAULT '', "
	+ "entity_id TEXT NOT NULL DEFAULT '', "
	+ "PRIMARY KEY (article_id, entity_kind, entity_id));",
]

const INDEXES := [
	"CREATE INDEX IF NOT EXISTS news_article_date_idx "
	+ "ON news_article (season_index, date DESC, importance DESC, id DESC);",
	"CREATE INDEX IF NOT EXISTS news_article_saga_idx "
	+ "ON news_article (saga_key, date ASC, id ASC);",
	"CREATE INDEX IF NOT EXISTS news_article_ref_idx "
	+ "ON news_article (ref_kind, ref_id);",
	"CREATE INDEX IF NOT EXISTS news_article_unviewed_idx "
	+ "ON news_article (viewed, season_index, date);",
	"CREATE INDEX IF NOT EXISTS news_article_entity_lookup_idx "
	+ "ON news_article_entity (entity_kind, entity_id, article_id);",
]
