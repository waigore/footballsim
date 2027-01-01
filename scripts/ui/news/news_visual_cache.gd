class_name NewsVisualCache
extends RefCounted


const MAX_ENTRIES := 48

static var _cache: Dictionary = {}
static var _order: Array = []


static func key_for(article_id: int, seed: int, kind: String, size_bucket: String) -> String:
	return "%d|%d|%s|%s" % [article_id, seed, kind, size_bucket]


static func effective_kind(article: Dictionary, facts: Dictionary) -> String:
	return NewsProceduralTex.normalize_kind(str(article.get("visual_kind", "")), facts)


static func get_or_bake(article: Dictionary, facts: Dictionary,
		size_bucket: String) -> ImageTexture:
	var kind := effective_kind(article, facts)
	var article_id := int(article.get("id", 0))
	var seed := int(article.get("seed", 0))
	if article_id <= 0:
		return NewsProceduralTex.bake(article, facts, size_bucket, kind)
	var key := key_for(article_id, seed, kind, size_bucket)
	if _cache.has(key):
		_touch(key)
		return _cache[key] as ImageTexture
	var tex := NewsProceduralTex.bake(article, facts, size_bucket, kind)
	_remember(key, tex)
	return tex


static func has_key(article_id: int, seed: int, kind: String, size_bucket: String) -> bool:
	return _cache.has(key_for(article_id, seed, kind, size_bucket))


static func has_article(article: Dictionary, facts: Dictionary, size_bucket: String) -> bool:
	var article_id := int(article.get("id", 0))
	if article_id <= 0:
		return false
	return has_key(article_id, int(article.get("seed", 0)), effective_kind(article, facts),
		size_bucket)


static func cache_size() -> int:
	return _cache.size()


static func clear_cache() -> void:
	_cache.clear()
	_order.clear()


static func _remember(key: String, tex: ImageTexture) -> void:
	_cache[key] = tex
	_order.append(key)
	while _order.size() > MAX_ENTRIES:
		var old := str(_order.pop_front())
		_cache.erase(old)


static func _touch(key: String) -> void:
	var idx := _order.find(key)
	if idx < 0:
		return
	_order.remove_at(idx)
	_order.append(key)
