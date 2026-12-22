class_name FrameGrab
extends RefCounted


static func read(vp: Viewport) -> Image:
	if vp == null or not DisplayCaps.can_read_frame():
		return null
	var tex: ViewportTexture = vp.get_texture()
	if tex == null:
		return null
	return tex.get_image()


static func save_png(img: Image, path: String) -> Error:
	if img == null:
		return ERR_INVALID_PARAMETER
	var target := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	return img.save_png(target)


static func crop(img: Image, rect: Rect2, logical: Vector2) -> Image:
	if img == null or logical.x <= 0.0 or logical.y <= 0.0:
		return null
	var scale := Vector2(img.get_size()) / logical
	var pixels := Rect2i(Vector2i((rect.position * scale).floor()), Vector2i((rect.size * scale).ceil()))
	var clipped := pixels.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	if clipped.size.x <= 0 or clipped.size.y <= 0:
		return null
	return img.get_region(clipped)
