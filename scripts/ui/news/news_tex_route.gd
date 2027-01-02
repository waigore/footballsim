class_name NewsTexRoute
extends RefCounted


const TRANSFER_CHEVRON := Vector2(0.45, 0.055)
const MAX_PIPS := 8


static func render(img: Image, size: Vector2i, facts: Dictionary, _seed: int,
		article: Dictionary) -> void:
	var w := float(size.x)
	var h := float(size.y)
	var bg := NewsTexPalette.opaque(UiTheme.color(&"bg"))
	var seller := "from_club_" if str(facts.get("from_club_id", "")) != "" else ""
	var buyer := NewsTexPalette.buyer_prefix(facts)
	var left := NewsTexPalette.opaque(UiTheme.color(&"panel_light"))
	if seller != "":
		left = NewsTexPalette.palette(facts, seller).bar
	var right := NewsTexPalette.opaque(UiTheme.color(&"panel"))
	if buyer != "":
		right = NewsTexPalette.palette(facts, buyer).bar
	var left_fill := Color(left.r, left.g, left.b, 0.94)
	var right_fill := Color(right.r, right.g, right.b, 0.94)
	NewsPixelDraw.fill_diagonal(img, Rect2i(0, 0, size.x, size.y), left_fill, right_fill,
		0.10)
	var accent := Color(bg.r, bg.g, bg.b, 0.10)
	var stripe := maxi(int(w / 14.0), 4)
	for i in range(1, 14, 2):
		NewsPixelDraw.fill_rect(img, Rect2i(i * stripe, 0, maxi(stripe / 2, 1), size.y),
			accent)
	var gold := NewsTexPalette.opaque(UiTheme.color(&"gold"))
	var chev_y := h * TRANSFER_CHEVRON.x
	for i in range(-1, 2):
		NewsPixelDraw.stroke_chevron(img, Vector2(w * 0.5 + float(i) * h * 0.075, chev_y),
			h * TRANSFER_CHEVRON.y, maxf(h * 0.024, 2.0), gold)
	var fee := NewsTexFacts.number(facts, "fee", 0.0)
	var bid := NewsTexFacts.number(facts, "bid", 0.0)
	if bid <= 0.0:
		bid = NewsTexFacts.number(facts, "lead_bid", 0.0)
	var amount := fee if fee > 0.0 else bid
	var ask := NewsTexFacts.number(facts, "ask", 0.0)
	if amount > 0.0 or ask > 0.0:
		var scale := maxf(maxf(amount, ask), 1.0)
		var fill_frac := clampf(amount / scale, 0.0, 1.0)
		var marker := clampf(ask / scale, 0.0, 1.0) if ask > 0.0 else -1.0
		var bar_rect := Rect2i(int(w * 0.12), int(h * 0.58), int(w * 0.76),
			maxi(int(h * 0.05), 5))
		var track := NewsTexPalette.mix(UiTheme.color(&"panel_light"), bg, 0.35)
		NewsPixelDraw.bar(img, bar_rect, fill_frac, gold, track, marker,
			NewsTexPalette.opaque(UiTheme.color(&"text")))
	var stages := NewsTexFacts.stage_count(article, facts)
	var radius := maxf(minf(w, h) * 0.018, 2.0)
	NewsPixelDraw.pips(img, Vector2(w * 0.12, h * 0.74), stages, MAX_PIPS, stages,
		radius, radius * 1.6, gold, NewsTexPalette.mix(UiTheme.color(&"soft"), bg, 0.55))
