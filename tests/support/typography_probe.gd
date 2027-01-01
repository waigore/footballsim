class_name TestTypographyProbe
extends RefCounted


static func sync(density: float) -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, density)


static func sync_layers(density: float, hud_scale: float) -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, density, hud_scale)


static func sync_view(points: Vector2, density: float) -> void:
	ChromeDensity.sync(ChromeDensity.scale_for(points), null, density)
