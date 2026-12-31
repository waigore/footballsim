class_name TestTypographyProbe
extends RefCounted


static func sync(density: float) -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, density)


static func sync_layers(density: float, hud_scale: float) -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, density, hud_scale)
