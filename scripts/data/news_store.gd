class_name NewsStore
extends RefCounted


const SEASON_CAP := 240
const KEEP_SEASONS := 5
const CATEGORIES := ["transfers", "competitions", "managers", "players"]
const VISUAL_KINDS := ["transfer", "match", "manager", "medical", "trophy", "milestone"]
const ENTITY_KINDS := ["club", "player", "competition", "manager"]
const CLUB_KEYS := ["club_id", "other_club_id", "from_club_id", "to_club_id",
	"home_club_id", "away_club_id"]


static func available() -> bool:
	return PLDatabase.table_exists("news_article")


static func ingest(payload: Dictionary, save: LeagueSave = null) -> int:
	var owner := save if save != null else LeagueSave.current
	if owner == null or not available():
		return 0
	if PLDatabase.get_db() == null or PLDatabase.current_path() != owner.path:
		return 0
	var dedupe := str(payload.get("dedupe", ""))
	if dedupe == "":
		return 0
	if _seen(dedupe):
		return 0
	var season := int(payload.get("season_index", owner.season_index()))
	var facts: Dictionary = payload.get("facts", {})
	var kind := str(payload.get("kind", ""))
	var save_seed := int(str(owner.meta.get("seed", "0")))
	var importance := NewsScoring.score(kind, int(facts.get("max_reputation", 0)),
		int(facts.get("player_ovr", 0)), int(facts.get("fee", 0)),
		bool(facts.get("derby", false)), bool(facts.get("followed", false)))
	var sql := "INSERT OR IGNORE INTO news_article (season_index, date, category, kind, "
	sql += "saga_key, ref_kind, ref_id, importance, seed, facts_json, visual_kind, viewed, "
	sql += "dedupe_key) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?);"
	var ok := PLDatabase.execute(sql, [season, str(payload.get("date", "")),
		str(payload.get("category", "")), kind, str(payload.get("saga_key", "")),
		str(payload.get("ref_kind", "")), str(payload.get("ref_id", "")), importance,
		NewsSeed.of(save_seed, season, dedupe), JSON.stringify(facts, "", true),
		str(payload.get("visual_kind", "")), dedupe])
	if not ok:
		return 0
	var row := PLDatabase.row("SELECT id FROM news_article WHERE dedupe_key = ?;", [dedupe])
	var id := int(row.get("id", 0))
	if id <= 0:
		return 0
	var entities := _entity_rows(id, facts)
	if not entities.is_empty():
		var groups := PackedStringArray()
		var binds: Array = []
		for entry in entities:
			groups.append("(?, ?, ?)")
			binds.append_array(entry)
		PLDatabase.execute(
			"INSERT OR IGNORE INTO news_article_entity (article_id, entity_kind, entity_id) "
			+ "VALUES " + ", ".join(groups) + ";", binds)
	prune(season, id)
	return id


static func prune(season_index: int, keep_id: int = 0) -> int:
	if not available():
		return 0
	var oldest := season_index - (KEEP_SEASONS - 1)
	PLDatabase.execute("DELETE FROM news_article WHERE season_index < ?;", [oldest])
	var total := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM news_article WHERE season_index = ?;",
		[season_index]).get("n", 0))
	var removed := 0
	if total > SEASON_CAP:
		removed = _trim(season_index, keep_id)
	PLDatabase.execute(
		"DELETE FROM news_article_entity WHERE article_id NOT IN "
		+ "(SELECT id FROM news_article);")
	return removed


static func _seen(dedupe: String) -> bool:
	return not PLDatabase.row(
		"SELECT id FROM news_article WHERE dedupe_key = ? LIMIT 1;", [dedupe]).is_empty()


static func _entity_rows(article_id: int, facts: Dictionary) -> Array:
	var seen := {}
	var rows: Array = []
	for key in CLUB_KEYS:
		_add(rows, seen, article_id, "club", str(facts.get(key, "")))
	_add(rows, seen, article_id, "player", str(facts.get("player_id", "")))
	_add(rows, seen, article_id, "competition", str(facts.get("competition_id", "")))
	_add(rows, seen, article_id, "manager", str(facts.get("manager_id", "")))
	var scorers: Variant = facts.get("scorers", [])
	if scorers is Array:
		for raw in scorers:
			if raw is Dictionary:
				var scorer: Dictionary = raw
				_add(rows, seen, article_id, "player", str(scorer.get("player_id", "")))
				_add(rows, seen, article_id, "club", str(scorer.get("club_id", "")))
	return rows


static func _add(rows: Array, seen: Dictionary, article_id: int, kind: String,
		entity_id: String) -> void:
	if entity_id == "":
		return
	var key := "%s|%s" % [kind, entity_id]
	if seen.has(key):
		return
	seen[key] = true
	rows.append([article_id, kind, entity_id])


static func _trim(season_index: int, keep_id: int) -> int:
	var rows := PLDatabase.rows(
		"SELECT id, saga_key FROM news_article WHERE season_index = ? "
		+ "ORDER BY importance DESC, date DESC, id DESC;", [season_index])
	var keep_saga := ""
	for row in rows:
		if int(row.get("id", 0)) == keep_id:
			keep_saga = str(row.get("saga_key", ""))
			break
	var keep := {}
	for i in range(rows.size()):
		var id := int(rows[i].get("id", 0))
		if i < SEASON_CAP or id == keep_id:
			keep[id] = true
	if keep_saga != "":
		for row in rows:
			if str(row.get("saga_key", "")) == keep_saga:
				keep[int(row.get("id", 0))] = true
	var bindings: Array = []
	for row in rows:
		var id := int(row.get("id", 0))
		if not keep.has(id):
			bindings.append([id])
	if bindings.is_empty():
		return 0
	PLDatabase.update_many("DELETE FROM news_article WHERE id = ?;", bindings)
	return bindings.size()
