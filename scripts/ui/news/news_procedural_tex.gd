class_name NewsProceduralTex
extends RefCounted


const SIZES := {
	"hero_wide": Vector2i(512, 288),
	"hero_narrow": Vector2i(400, 250),
	"thumb": Vector2i(320, 180),
}
const KINDS := ["transfer_route", "match_shotmap", "match_banner", "dugout", "medical",
	"trophy", "milestone", "editorial"]
const TRANSFER_CHEVRON := NewsTexRoute.TRANSFER_CHEVRON
const CLUB_PREFIXES := NewsTexPalette.CLUB_PREFIXES


static func size_for(bucket: String) -> Vector2i:
	return SIZES.get(bucket, SIZES["thumb"]) as Vector2i


static func normalize_kind(visual_kind: String, facts: Dictionary) -> String:
	return NewsTexFacts.normalize_kind(visual_kind, facts)


static func shotmap_ok(facts: Dictionary) -> bool:
	return NewsTexFacts.shotmap_ok(facts)


static func valid_shots(facts: Dictionary) -> Array:
	return NewsTexFacts.valid_shots(facts)


static func number(facts: Dictionary, key: String, fallback: float = 0.0) -> float:
	return NewsTexFacts.number(facts, key, fallback)


static func truthy(value: Variant) -> bool:
	return NewsTexFacts.truthy(value)


static func bake(article: Dictionary, facts: Dictionary, size_bucket: String,
		kind: String = "") -> ImageTexture:
	var resolved := kind
	if resolved == "":
		resolved = normalize_kind(str(article.get("visual_kind", "")), facts)
	var img := build_image(resolved, facts, size_for(size_bucket),
		int(article.get("seed", 0)), article)
	return ImageTexture.create_from_image(img)


static func build_image(kind: String, facts: Dictionary, size: Vector2i, seed: int,
		article: Dictionary = {}) -> Image:
	var w := maxi(size.x, 1)
	var h := maxi(size.y, 1)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(NewsTexPalette.opaque(UiTheme.color(&"bg")))
	var px := Vector2i(w, h)
	match kind:
		"transfer_route":
			NewsTexRoute.render(img, px, facts, seed, article)
		"match_shotmap":
			NewsTexMatch.draw_shotmap(img, px, facts)
		"match_banner":
			NewsTexMatch.draw_banner(img, px, facts)
		"dugout", "medical", "trophy", "milestone":
			NewsTexMotif.render(img, px, facts, kind)
		_:
			NewsTexMotif.render(img, px, facts, "editorial")
	return img
