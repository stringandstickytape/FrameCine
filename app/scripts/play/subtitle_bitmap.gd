extends RefCounted

## Pack the occupied part of the original frame once per bitmap change.
## A second track can update text independently, without uploading the signs again.
const MAX_EDGE := 4096
const MAX_PIXELS := 4194304
var _parts: Array = []


func showing() -> bool:
	return not _parts.is_empty()


func update(material: ShaderMaterial, events: Array) -> void:
	var parts: Array = []
	var bounds := Rect2()
	var resolution := Vector2.ZERO
	for e: Dictionary in events:
		if not e.get("bitmap", false):
			continue
		var canvas := Vector2(e.get("canvas_size", Vector2i.ZERO))
		if canvas.x <= 0 or canvas.y <= 0:
			continue
		for entry: Dictionary in e.get("images", []):
			var img: Image = entry.get("image")
			var rect := Rect2(entry.get("rect", Rect2i()))
			if img == null or img.is_empty() or not rect.has_area():
				continue
			var uv := Rect2(rect.position / canvas, rect.size / canvas)
			var clipped := uv.intersection(Rect2(0, 0, 1, 1))
			if not clipped.has_area():
				continue
			parts.append([img, uv])
			bounds = bounds.merge(clipped) if bounds.has_area() else clipped
			resolution = resolution.max(canvas)
	if parts == _parts:
		return
	_parts = parts
	if parts.is_empty():
		material.set_shader_parameter("subtitle_rect", Vector4.ZERO)
		material.set_shader_parameter("subtitle_tex", null)
		return
	var size := bounds.size * resolution
	var scale := minf(1.0, minf(MAX_EDGE / maxf(size.x, size.y), sqrt(MAX_PIXELS / (size.x * size.y))))
	var dims := Vector2i((size * scale).round()).max(Vector2i.ONE)
	var layer := Image.create_empty(dims.x, dims.y, false, Image.FORMAT_RGBA8)
	layer.fill(Color.TRANSPARENT)
	for part: Array in parts:
		var img: Image = part[0]
		var uv: Rect2 = part[1]
		# Clip against the source first, so even a rectangle extending far
		# beyond the canvas cannot request a huge temporary resize.
		var clipped := uv.intersection(bounds)
		var src := _pixels(clipped, uv, img.get_size())
		var dst := _pixels(clipped, bounds, dims)
		if src != Rect2i(Vector2i.ZERO, img.get_size()) or img.get_size() != dst.size or img.get_format() != Image.FORMAT_RGBA8:
			img = img.get_region(src)
			img.convert(Image.FORMAT_RGBA8)
			if img.get_size() != dst.size:
				img.resize(dst.size.x, dst.size.y, Image.INTERPOLATE_BILINEAR)
		layer.blend_rect(img, Rect2i(Vector2i.ZERO, dst.size), dst.position)
	material.set_shader_parameter("subtitle_tex", ImageTexture.create_from_image(layer))
	material.set_shader_parameter("subtitle_rect", Vector4(bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y))


static func _pixels(r: Rect2, box: Rect2, size: Vector2i) -> Rect2i:
	var k := Vector2(size) / box.size
	var start := Vector2i(((r.position - box.position) * k).round()).clamp(Vector2i.ZERO, size - Vector2i.ONE)
	var end := Vector2i(((r.end - box.position) * k).round()).clamp(start + Vector2i.ONE, size)
	return Rect2i(start, end - start)
