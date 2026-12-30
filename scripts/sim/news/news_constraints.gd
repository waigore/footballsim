class_name NewsConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["store"]
const DOMAIN := "news"

const ID_STORE := "C-NHUB-01"
const ID_IMMUTABLE := "C-NHUB-02"
const ID_RETENTION := "C-NHUB-03"
const ID_FOLLOWED := "C-NHUB-04"

static var assert_on_breach := false


static func scan(scope: String, _ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if not NewsStore.available():
		return finish(DOMAIN, scope, [], assert_on_breach)
	var found: Array = []
	found.append_array(_store())
	found.append_array(_immutable())
	found.append_array(_retention())
	found.append_array(_followed())
	return finish(DOMAIN, scope, found, assert_on_breach)


static func _store() -> Array:
	var found: Array = []
	var save := LeagueSave.current
	if save == null or not save.ensure_open():
		return found
	var save_seed := int(str(save.meta.get("seed", "0")))
	var needed: Array = NewsIngestFacts.blank().keys()
	var seen := {}
	for raw in PLDatabase.rows("SELECT * FROM news_article ORDER BY id;"):
		var row: Dictionary = raw
		var id := int(row.get("id", 0))
		var dedupe := str(row.get("dedupe_key", ""))
		if dedupe == "":
			found.append(breach(ID_STORE, "article %d has an empty dedupe key" % id))
		elif seen.has(dedupe):
			found.append(breach(ID_STORE, "article %d repeats dedupe key %s" % [id, dedupe]))
		seen[dedupe] = true
		var category := str(row.get("category", ""))
		if not NewsStore.CATEGORIES.has(category):
			found.append(breach(ID_STORE, "article %d has category %s" % [id, category]))
		var visual := str(row.get("visual_kind", ""))
		if not NewsStore.VISUAL_KINDS.has(visual):
			found.append(breach(ID_STORE, "article %d has visual kind %s" % [id, visual]))
		var importance := int(row.get("importance", 0))
		if importance < 0 or importance > 100:
			found.append(breach(ID_STORE, "article %d importance %d is out of range" % [
				id, importance]))
		var expected_seed := NewsSeed.of(save_seed, int(row.get("season_index", 0)), dedupe)
		if int(row.get("seed", 0)) != expected_seed:
			found.append(breach(ID_STORE, "article %d seed does not match its key" % id))
		var parsed: Variant = JSON.parse_string(str(row.get("facts_json", "{}")))
		if not parsed is Dictionary:
			found.append(breach(ID_STORE, "article %d facts are not a JSON object" % id))
			continue
		var facts: Dictionary = parsed
		for key in needed:
			if not facts.has(str(key)):
				found.append(breach(ID_STORE, "article %d facts miss %s" % [id, str(key)]))
				break
		var expected_score := NewsScoring.score(str(row.get("kind", "")),
			int(facts.get("max_reputation", 0)), int(facts.get("player_ovr", 0)),
			int(facts.get("fee", 0)), bool(facts.get("derby", false)),
			bool(facts.get("followed", false)))
		if importance != expected_score:
			found.append(breach(ID_STORE, "article %d importance %d disagrees with %d" % [
				id, importance, expected_score]))
	return found


static func _immutable() -> Array:
	var found: Array = []
	for raw in PLDatabase.rows(
			"SELECT e.article_id, e.entity_kind, e.entity_id FROM news_article_entity e "
			+ "LEFT JOIN news_article a ON a.id = e.article_id WHERE a.id IS NULL LIMIT 1;"):
		var orphan: Dictionary = raw
		found.append(breach(ID_IMMUTABLE, "orphan entity row for article %d" % int(
			orphan.get("article_id", 0))))
	for raw in PLDatabase.rows(
			"SELECT article_id, entity_kind FROM news_article_entity WHERE "
			+ "entity_id = '' OR entity_kind NOT IN ('club', 'player', 'competition', 'manager') "
			+ "LIMIT 1;"):
		var bad: Dictionary = raw
		found.append(breach(ID_IMMUTABLE, "article %d has a bad entity row %s" % [
			int(bad.get("article_id", 0)), str(bad.get("entity_kind", ""))]))
	for raw in PLDatabase.rows("SELECT id, viewed FROM news_article WHERE viewed NOT IN (0, 1);"):
		var row: Dictionary = raw
		found.append(breach(ID_IMMUTABLE, "article %d has viewed %d" % [
			int(row.get("id", 0)), int(row.get("viewed", 0))]))
	return found


static func _retention() -> Array:
	var found: Array = []
	for raw in PLDatabase.rows(
			"SELECT season_index, COUNT(*) AS n FROM news_article GROUP BY season_index "
			+ "HAVING n > ?;", [NewsStore.SEASON_CAP]):
		var row: Dictionary = raw
		found.append(breach(ID_RETENTION, "season %d holds %d articles" % [
			int(row.get("season_index", 0)), int(row.get("n", 0))]))
	var save := LeagueSave.current
	if save != null:
		var oldest := save.season_index() - (NewsStore.KEEP_SEASONS - 1)
		for raw in PLDatabase.rows(
				"SELECT id, season_index FROM news_article WHERE season_index < ? LIMIT 1;",
				[oldest]):
			var row: Dictionary = raw
			found.append(breach(ID_RETENTION, "article %d kept season %d" % [
				int(row.get("id", 0)), int(row.get("season_index", 0))]))
	for raw in PLDatabase.rows(
			"SELECT e.article_id FROM news_article_entity e LEFT JOIN news_article a "
			+ "ON a.id = e.article_id WHERE a.id IS NULL LIMIT 1;"):
		var orphan: Dictionary = raw
		found.append(breach(ID_RETENTION, "orphan entity row for article %d" % int(
			orphan.get("article_id", 0))))
	return found


static func _followed() -> Array:
	var found: Array = []
	var save := LeagueSave.current
	if save == null or not save.ensure_open():
		return found
	var date := save.current_date()
	var masks := {}
	for raw in PLDatabase.rows(
			"SELECT li.club_id AS club_id, COALESCE(al.transfers_mask, 63) AS transfers_mask "
			+ "FROM league_interest li LEFT JOIN league_interest_alerts al "
			+ "ON al.club_id = li.club_id;"):
		var club: Dictionary = raw
		masks[str(club.get("club_id", ""))] = int(club.get("transfers_mask", 63))
	var players := {}
	for raw in PLDatabase.rows("SELECT player_id FROM player_interest;"):
		players[str((raw as Dictionary).get("player_id", ""))] = true
	var expected := {}
	for raw in PLDatabase.rows(
			"SELECT a.id AS id, a.kind AS kind, e.entity_kind AS entity_kind, "
			+ "e.entity_id AS entity_id FROM news_article a "
			+ "JOIN news_article_entity e ON e.article_id = a.id "
			+ "WHERE a.viewed = 0 AND a.date <= ?;", [date]):
		var row: Dictionary = raw
		var kind := str(row.get("kind", ""))
		var linked := str(row.get("entity_kind", ""))
		var entity_id := str(row.get("entity_id", ""))
		var keep := false
		if linked == "club" and masks.has(entity_id):
			keep = LeagueInterestAlerts.allows_kind(int(masks[entity_id]), kind)
		elif linked == "player" and players.has(entity_id):
			keep = true
		if keep:
			expected[int(row.get("id", 0))] = true
	var actual := NewsQuery.unread_followed_count(save, date)
	if actual != expected.size():
		found.append(breach(ID_FOLLOWED, "unread followed count %d differs from %d" % [
			actual, expected.size()]))
	return found
